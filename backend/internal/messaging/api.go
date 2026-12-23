// Package messaging is the direct-message module: 1:1 text conversations, pull plus push, no realtime
// transport, plaintext or end-to-end encrypted (MLS). It owns conversations/{convId}, conversations/{convId}/messages/{msgId},
// conversations/{convId}/commits/{gen_epoch}, users/{uid}/dmInbox/{convId}, users/{uid}/dmRequests/{convId} and
// users/{uid}/dmWelcomes/{welcomeId}. Other modules reach it through the interfaces in
// this file only.
//
// Layout: the flag gate (FEATURE_MESSAGING, D6) and the Connect handlers of every MessagingService RPC (server.go); SendMessage
// (service_send.go, repo_firestore.go) and the lifecycle (eraser.go, export.go), ListConversations
// (service_list.go), ListMessages and MarkConversationRead (service_messages.go), AcceptMessageRequest and
// DeleteConversation (service_accept_delete.go, repo_accept_delete.go); end-to-end encryption (MLS): mls_init in the send,
// CommitConversation (service_mls.go) and the sync RPCs ListConversationCommits, ListEpochMessages, ListWelcomes,
// AckWelcomes and ListMessageTombstones (service_sync.go), on the commit, welcome and message documents of repo_mls.go.
package messaging

import (
	"context"
	"io"
	"time"

	"cloud.google.com/go/firestore"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// FlagName is the wire name of FEATURE_MESSAGING, the `feature` metadata of FEATURE_DISABLED and the
// string in GetMe.enabled_features.
const FlagName = "messaging"

// RepliesFlagName is the wire name of FEATURE_DM_REPLIES: whether the app offers a reply in an encrypted one-to-one chat.
// No RPC checks it: what a message replies to is inside its ciphertext, so the server cannot see it.
const RepliesFlagName = "dm_replies"

// PushPreviewFlagName is the wire name of FEATURE_ANDROID_PUSH_PREVIEW: the app shows a message's text in its Android
// notification when the person asked for it. No server path reads it: the pushes are the same either way.
const PushPreviewFlagName = "android_push_preview"

// ChatVoiceFlagName is the wire name of FEATURE_CHAT_VOICE: the app offers voice messages in encrypted chats. No server
// path reads it: a recording is uploaded as any other encrypted file (chat_media).
const ChatVoiceFlagName = "chat_voice"

// ForwardFlagName is the wire name of FEATURE_MESSAGE_FORWARD: the app offers forwarding between encrypted chats. No
// server path reads it: a forwarded message is a new one, and that it was forwarded is inside its ciphertext.
const ForwardFlagName = "message_forward"

// PinFlagName is the wire name of FEATURE_MESSAGE_PIN: the app offers pinning messages in encrypted chats. No server
// path reads it: a pin is an encrypted control message.
const PinFlagName = "message_pin"

// TimerChoicesFlagName is the wire name of FEATURE_TIMER_CHOICES: the app offers more disappearing-message timers in
// encrypted chats. No server path reads it: those timers are set inside the encryption (SetMessageTimer keeps its four).
const TimerChoicesFlagName = "timer_choices"

// E2EERequiredFlag is the wire name of FEATURE_E2EE_REQUIRED (P6 §1.1): effective for the sender or the recipient, every
// plaintext SendMessage is refused with ENCRYPTION_REQUIRED, into a conversation that is not encrypted yet included
// (service_send.go). The composition root couples it to messaging only, never to e2ee_dm, so it fails closed: with
// e2ee_dm off for a required user nothing can be exchanged, and plaintext never reopens (apiserver.coupleE2EE). It is
// read through FlagChecker.Enabled: no new method on the seam.
const E2EERequiredFlag = "e2ee_required"

// E2EEClaimFlag is the wire name of FEATURE_E2EE_CLAIM (P6 §4.7, owner Q-8): the switch that says the public claim "We
// cannot read your messages." is live, so the app may show the headline. No RPC reads it; it exists only in
// GetMe.enabled_features. The composition root couples it to e2ee_required and device_sign_out (apiserver.coupleE2EE),
// so it is never effective where encryption is not required or a removed device does not sign the others out. Switching
// E2EE_REQUIRED or DEVICE_SIGN_OUT off withdraws it on the server at once (P6 §7.2 c); a client sees the withdrawal at
// its next GetMe, so the headline it shows can lag until then.
const E2EEClaimFlag = "claim_live"

// FlagChecker is the seam to pkg/platform/flags.Registry (*flags.Registry satisfies it): Enabled answers "is the flag on
// for this caller", GloballyOff "is it the kill switch" (off for everyone; a rollout the caller is outside of is not).
type FlagChecker interface {
	Enabled(uid, name string) bool
	GloballyOff(name string) bool
}

// ClientFloor is the consumer-side seam to the app version floor (plan 6 section 3.1): BelowFloor reports whether the
// request's app build (the x-dz-client header the apiserver stamped into ctx) is older than its platform's floor.
// Implemented by pkg/platform/clientinfo.Floors; 0 reads. Not a security control (a client can send any header): it
// only spares honest old builds an RPC they cannot use.
type ClientFloor interface {
	BelowFloor(ctx context.Context) bool
}

// Service is the Connect handler's dependency. Each method takes the caller's uid from the token (never
// from the request), checks the flag before any Firestore access (FEATURE_DISABLED feature=messaging, nothing read) and then
// applies the rules. The request and response are the wire messages: there is no domain model before then needs one.
//
// Flag class per method (D6): Send and Accept need the flag on for the caller; ListConversations, ListMessages, MarkRead
// and Delete only need it not globally off, so a caller dropped from an allowlist can still read and clean up.
//
// Worst-case Firestore reads and writes per method are in the RPC doc comments of proto/dzeroth/messaging/v1 and on the
// implementing methods.
type Service interface {
	Send(ctx context.Context, uid string, req *messagingv1.SendMessageRequest) (*messagingv1.SendMessageResponse, error)
	ListConversations(ctx context.Context, uid string, req *messagingv1.ListConversationsRequest) (*messagingv1.ListConversationsResponse, error)
	ListMessages(ctx context.Context, uid string, req *messagingv1.ListMessagesRequest) (*messagingv1.ListMessagesResponse, error)
	MarkRead(ctx context.Context, uid string, req *messagingv1.MarkConversationReadRequest) (*messagingv1.MarkConversationReadResponse, error)
	Accept(ctx context.Context, uid string, req *messagingv1.AcceptMessageRequestRequest) (*messagingv1.AcceptMessageRequestResponse, error)
	Delete(ctx context.Context, uid string, req *messagingv1.DeleteConversationRequest) (*messagingv1.DeleteConversationResponse, error)
	// ListSuggestions answers ListMessageSuggestions (F30): messaging and dm_suggestions on for the caller; nothing stored.
	ListSuggestions(ctx context.Context, uid string, req *messagingv1.ListMessageSuggestionsRequest) (*messagingv1.ListMessageSuggestionsResponse, error)
	// Commit answers CommitConversation (a commit or a reset of an encrypted conversation): messaging on for the caller
	// (perCaller, as Send), verified email; see service_mls.go and the RPC comment for the order of answers.
	Commit(ctx context.Context, uid string, req *messagingv1.CommitConversationRequest) (*messagingv1.CommitConversationResponse, error)
	// The five MLS sync RPCs (service_sync.go): "messaging" only not globally off (a caller dropped from the allowlist
	// keeps catching up). ListMessageTombstones and ListEpochMessages with order = CREATED_AT also need e2ee_dm not
	// globally off (never per caller).
	ListCommits(ctx context.Context, uid string, req *messagingv1.ListConversationCommitsRequest) (*messagingv1.ListConversationCommitsResponse, error)
	ListEpochMessages(ctx context.Context, uid string, req *messagingv1.ListEpochMessagesRequest) (*messagingv1.ListEpochMessagesResponse, error)
	ListWelcomes(ctx context.Context, uid string, req *messagingv1.ListWelcomesRequest) (*messagingv1.ListWelcomesResponse, error)
	AckWelcomes(ctx context.Context, uid string, req *messagingv1.AckWelcomesRequest) (*messagingv1.AckWelcomesResponse, error)
	ListMessageTombstones(ctx context.Context, uid string, req *messagingv1.ListMessageTombstonesRequest) (*messagingv1.ListMessageTombstonesResponse, error)
	// CheckPostShare answers CheckPostShare (service_share_check.go): "messaging" and "dm_share_check" on for the caller,
	// verified email, then SendMessage's shared_post_id gate and check (the same functions); writes nothing.
	CheckPostShare(ctx context.Context, uid string, req *messagingv1.CheckPostShareRequest) (*messagingv1.CheckPostShareResponse, error)
	// TombstoneOwnMessage purges ciphertext and tombstones a message previously sent by the caller ("Delete for Everyone").
	TombstoneOwnMessage(ctx context.Context, uid string, req *messagingv1.TombstoneOwnMessageRequest) (*messagingv1.TombstoneOwnMessageResponse, error)
	// CreateRealtimeTicket mints a short-lived HMAC-signed ticket for authenticating /ws/messaging.
	CreateRealtimeTicket(ctx context.Context, uid string, req *messagingv1.CreateRealtimeTicketRequest) (*messagingv1.CreateRealtimeTicketResponse, error)
	// EditMessage edits a plaintext message the caller sent, within EditWindow (service_message_controls.go): "messaging"
	// on for the caller, a verified email.
	EditMessage(ctx context.Context, uid string, req *messagingv1.EditMessageRequest) (*messagingv1.EditMessageResponse, error)
	// SetMessageTimer sets a plaintext conversation's disappearing-messages timer: the gates of EditMessage.
	SetMessageTimer(ctx context.Context, uid string, req *messagingv1.SetMessageTimerRequest) (*messagingv1.SetMessageTimerResponse, error)
	// The group chat RPCs (groups_service.go, groups_read.go; the proto's "Group chats" section): "messaging" and
	// "groups", per caller for create, rename, add and send, not globally off for the rest.
	CreateGroup(ctx context.Context, uid string, req *messagingv1.CreateGroupRequest) (*messagingv1.CreateGroupResponse, error)
	GetGroup(ctx context.Context, uid string, req *messagingv1.GetGroupRequest) (*messagingv1.GetGroupResponse, error)
	ListGroups(ctx context.Context, uid string, req *messagingv1.ListGroupsRequest) (*messagingv1.ListGroupsResponse, error)
	RenameGroup(ctx context.Context, uid string, req *messagingv1.RenameGroupRequest) (*messagingv1.RenameGroupResponse, error)
	AddGroupMembers(ctx context.Context, uid string, req *messagingv1.AddGroupMembersRequest) (*messagingv1.AddGroupMembersResponse, error)
	RemoveGroupMember(ctx context.Context, uid string, req *messagingv1.RemoveGroupMemberRequest) (*messagingv1.RemoveGroupMemberResponse, error)
	SetGroupAdmin(ctx context.Context, uid string, req *messagingv1.SetGroupAdminRequest) (*messagingv1.SetGroupAdminResponse, error)
	SendGroupMessage(ctx context.Context, uid string, req *messagingv1.SendGroupMessageRequest) (*messagingv1.SendGroupMessageResponse, error)
	ListGroupMessages(ctx context.Context, uid string, req *messagingv1.ListGroupMessagesRequest) (*messagingv1.ListGroupMessagesResponse, error)
	MarkGroupRead(ctx context.Context, uid string, req *messagingv1.MarkGroupReadRequest) (*messagingv1.MarkGroupReadResponse, error)
	EditGroupMessage(ctx context.Context, uid string, req *messagingv1.EditGroupMessageRequest) (*messagingv1.EditGroupMessageResponse, error)
	UnsendGroupMessage(ctx context.Context, uid string, req *messagingv1.UnsendGroupMessageRequest) (*messagingv1.UnsendGroupMessageResponse, error)
	// The encryption sync of groups (groups_sync.go).
	CommitGroup(ctx context.Context, uid string, req *messagingv1.CommitGroupRequest) (*messagingv1.CommitGroupResponse, error)
	ListGroupCommits(ctx context.Context, uid string, req *messagingv1.ListGroupCommitsRequest) (*messagingv1.ListGroupCommitsResponse, error)
	ListGroupWelcomes(ctx context.Context, uid string, req *messagingv1.ListGroupWelcomesRequest) (*messagingv1.ListGroupWelcomesResponse, error)
	AckGroupWelcomes(ctx context.Context, uid string, req *messagingv1.AckGroupWelcomesRequest) (*messagingv1.AckGroupWelcomesResponse, error)
	RejoinGroup(ctx context.Context, uid string, req *messagingv1.RejoinGroupRequest) (*messagingv1.RejoinGroupResponse, error)
	ResetGroupEncryption(ctx context.Context, uid string, req *messagingv1.ResetGroupEncryptionRequest) (*messagingv1.ResetGroupEncryptionResponse, error)
	UpdateGroupSettings(ctx context.Context, uid string, req *messagingv1.UpdateGroupSettingsRequest) (*messagingv1.UpdateGroupSettingsResponse, error)
	// UpdateChatSettings pins, archives or mutes one of the caller's chats (chat_settings.go): also "inbox_organize" on.
	UpdateChatSettings(ctx context.Context, uid string, req *messagingv1.UpdateChatSettingsRequest) (*messagingv1.UpdateChatSettingsResponse, error)
	PutBackup(ctx context.Context, uid string, req *messagingv1.PutBackupRequest) (*messagingv1.PutBackupResponse, error)
	ListBackups(ctx context.Context, uid string, req *messagingv1.ListBackupsRequest) (*messagingv1.ListBackupsResponse, error)
	CreateArchiveUpload(ctx context.Context, uid string, req *messagingv1.CreateArchiveUploadRequest) (*messagingv1.CreateArchiveUploadResponse, error)
	OfferArchive(ctx context.Context, uid string, req *messagingv1.OfferArchiveRequest) (*messagingv1.OfferArchiveResponse, error)
	ListArchives(ctx context.Context, uid string, req *messagingv1.ListArchivesRequest) (*messagingv1.ListArchivesResponse, error)
	GetArchiveDownload(ctx context.Context, uid string, req *messagingv1.GetArchiveDownloadRequest) (*messagingv1.GetArchiveDownloadResponse, error)
	DeleteArchive(ctx context.Context, uid string, req *messagingv1.DeleteArchiveRequest) (*messagingv1.DeleteArchiveResponse, error)
	CreateChatMediaUpload(ctx context.Context, uid string, req *messagingv1.CreateChatMediaUploadRequest) (*messagingv1.CreateChatMediaUploadResponse, error)
	GetChatMediaDownload(ctx context.Context, uid string, req *messagingv1.GetChatMediaDownloadRequest) (*messagingv1.GetChatMediaDownloadResponse, error)
}

// Permission is the messaging send rules as a yes/no question for another module (the key directory,
// internal/keys, through an apiserver adapter): may callerUID message targetUID? It is a separate interface, not part of
// Service, and the composition root type-asserts the service to it like MessageReporter (report.go, which also holds
// ReportCommitment and VerifyReportPayload, the one check of a reporter's payload against the sender's commitment). CanMessage writes nothing.
// Every refusal is ErrCannotMessage itself (never a wire error); ErrSelf is the caller asking about themselves; any
// other error is a failure to decide (a read failed), never a refusal. See permission.go for the rules and reads.
type Permission interface {
	CanMessage(ctx context.Context, callerUID, targetUID string) error
	// SharesEncryptedConversation reports whether the two users are the participants of an ACCEPTED conversation whose
	// encryption is MLS. One cache-first conversation read (up to 60 s stale); writes nothing. No conversation, a
	// plaintext one, a conversation still in the request state (for both participants), an invalid or equal uid, or a
	// conversation whose other participant is not targetUID => false, nil.
	// A failed read is an error built by permissionFailure (uids and conversation id hashed), never false.
	SharesEncryptedConversation(ctx context.Context, callerUID, targetUID string) (bool, error)
}

// Eraser is messaging's step in the account-deletion cascade (the `messaging` step between follow_requests and identity).
// PurgeUser is resumable: call again with the returned opaque checkpoint (JSON of
// Checkpoint) until done is true, like identity.StepEraser. NewEraser builds it.
type Eraser interface {
	PurgeUser(ctx context.Context, uid string, checkpoint []byte) (next []byte, done bool, err error)
}

// Exporter writes the `messages` section of the account export as one JSON value. NewExporter
// builds it.
type Exporter interface {
	ExportUser(ctx context.Context, uid string, w io.Writer) error
}

// PagedExporter is an Exporter that can stop between conversations, so an account export too large for one delivery
// resumes inside the messages section (audit P1-4). Calling ExportUserPage from the zero cursor until done writes exactly
// what ExportUser writes. NewExporter's exporter implements it.
type PagedExporter interface {
	Exporter
	ExportUserPage(ctx context.Context, uid string, cur ExportCursor, w io.Writer) (next ExportCursor, done bool, err error)
}

var _ PagedExporter = (*exporter)(nil)

// Social is the seam to graph.Reader (*graph.service satisfies it): the 60 s cached social context, of the CALLER for
// the caller-side block, mute and follow rules of a send and of a peer for a REQUESTS row when the
// caller is past the blockedBy cap. The recipient of a send is TxSocial.
type Social interface {
	Snapshot(ctx context.Context, uid string) (graph.Snapshot, error)
}

// Profiles is the part of identity.Directory a send needs: the cache-first batched profile lookup (non-ACTIVE users are
// absent from the result) and the eviction that makes the next lookup a fresh read (the purge-race check, D8).
type Profiles interface {
	GetProfiles(ctx context.Context, uids []string) (map[string]identity.Profile, error)
	Forget(uids ...string)
}

// MessageEvent describes one delivered message for the push seam (D9). ConversationID is the
// opaque 32-hex id the push carries as its only data; it is never a uid.
type MessageEvent struct {
	ActorUID       string
	RecipientUID   string
	ConversationID string
	// MessageID is the delivered message's id (one-to-one sends only): the push names it so the device's
	// notification shows that message's own text, or a generic line, never an older one's.
	MessageID string
	At        time.Time
	// Group: ConversationID is a group chat's id (the push type differs, so the app routes it to the group).
	Group bool
	// RecipientUIDs, when set (a group send), is every recipient of the one message: one event, so the push is one emit
	// split by the emitter into chunks, not one synchronous publish per member (audit P1). RecipientUID is then unused.
	RecipientUIDs []string
}

// SyncEvent describes an MLS commit or welcome for the silent push seam. RecipientUIDs holds the peer (and the actor
// so the actor's other devices catch up too).
type SyncEvent struct {
	ActorUID       string
	RecipientUIDs  []string
	ConversationID string
	At             time.Time
	// Group: as MessageEvent.Group.
	Group bool
}

// Events is messaging's outbound seam (the "Events" rule): called after the commit of a send whose recipient side is
// accepted and not silent, never for a request, a muted sender or a replay, plus silent nudges on MLS commits/welcomes
// and read receipts. The composition root adapts it to notifications.Emitter. Best effort: it never fails the call.
type Events interface {
	MessageSent(ctx context.Context, e MessageEvent)
	ConversationSynced(ctx context.Context, e SyncEvent)
	ConversationRead(ctx context.Context, e MessageEvent)
}

// BadgeCache is the seam to the unread-conversation badge cache: Forget evicts the cached
// unread_conversation_count of these users on this instance. identity.MessageBadgeCache implements it; the Service skips
// the call while Deps.Badge is nil.
type BadgeCache interface {
	Forget(uids ...string)
}

// UnreadCounter is the storage half of UnreadBadge (*FirestoreRepo and every Repo implement it).
type UnreadCounter interface {
	CountUnreadConversations(ctx context.Context, uid string) (int64, error)
}

// UnreadBadge implements identity.MessageBadge without importing identity: the method has exactly the
// interface's shape, so apiserver passes it to identity.WithMessageBadge. It is the count() of dmInbox entries with
// unreadCount > 0, Limit 100. It does not check the flag: identity calls it only for a caller with messaging on.
type UnreadBadge struct{ counter UnreadCounter }

// NewUnreadBadge builds the badge on the repo.
func NewUnreadBadge(c UnreadCounter) *UnreadBadge { return &UnreadBadge{counter: c} }

// UnreadConversations returns the unread conversation count, at most 100; it never writes.
func (b *UnreadBadge) UnreadConversations(ctx context.Context, uid string) (int64, error) {
	return b.counter.CountUnreadConversations(ctx, uid)
}

// Devices is the seam to the key directory (keys.DeviceDirectory, adapted by the composition root; messaging does not
// call the keys service): the ACTIVE encryption device ids of a user, at most 5, from one bounded query, without any
// permission or e2ee_dm check (messaging applies its own rules first). It is read for the welcome-device check only:
// before the send transaction of an mls_init, and during the CommitConversation transaction (after its conversation read
// names the peer; not a transactional read). A read failure is an error, never "no devices". Device ids are never logged.
// DeviceIDs is every REGISTERED device id of a user, active or not (at most 5, one bounded query): the ownership check of
// ListWelcomes and AckWelcomes device_id.
type Devices interface {
	ActiveDeviceIDs(ctx context.Context, uid string) ([]string, error)
	DeviceIDs(ctx context.Context, uid string) ([]string, error)
}

// TxSocial is the seam to graph.TxReader (*graph.FirestoreRepo satisfies it): the recipient's graph/{uid} read INSIDE
// the send transaction, uncached, so a Block, Mute or Unfollow by the recipient that committed on any instance decides
// the send, and a concurrent one conflicts with it. messaging never builds a graph path. It asks only whom the recipient
// follows, mutes and blocks, so graph.OwnSideTxReader is enough.
type TxSocial interface {
	SnapshotInTx(ctx context.Context, tx *firestore.Transaction, uid string) (graph.Snapshot, error)
}
