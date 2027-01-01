// Package notifications is the module: in-app notifications under users/{uid}/notifications, FCM
// device registration under users/{uid}/devices (+ the deviceTokens reverse index), the Pub/Sub fan-out handler
// that turns events from other modules into rows and pushes, and the module's Eraser and exporter.
//
// Other modules never import this package's internals: producers (graph FollowEvents, posts PostEvents, later
// replies/likes/reposts/quotes) call Emitter.Emit through small adapters in apiserver. The module itself depends on
// identity (Directory), graph (Reader) and the platform packages only.
package notifications

import (
	"context"
	"errors"
	"slices"
	"strings"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/publicid"
)

// FlagName is the wire name RPCs, producers and the handler check (FEATURE_NOTIFICATIONS).
const FlagName = "notifications"

// Limits.
const (
	// MaxDevicesPerUser is the cap on users/{uid}/devices; a further registration evicts the least recently updated.
	MaxDevicesPerUser = 5
	// MaxRecipientsPerEvent is the most recipients one event carries (one post carries at most 10 mentions).
	MaxRecipientsPerEvent = 10
	// MaxRecipientsPerEmit is the most recipients one Emit accepts: the emitter splits them into events of
	// MaxRecipientsPerEvent. It covers the largest producer (a 64-member group's sync nudge) with room to spare.
	MaxRecipientsPerEmit = 7 * MaxRecipientsPerEvent
	// TTL is how long a notification lives (the Firestore TTL policy on expireAt).
	TTL = 90 * 24 * time.Hour
	// DefaultPageSize and MaxPageSize are the query-limit rule.
	DefaultPageSize = 20
	MaxPageSize     = 50
	// SettleWindow is how far since_token trails the newest returned row, so a row committed by another instance a
	// moment later is still returned by the next refresh (the client dedupes by id).
	SettleWindow = 5 * time.Second
	// RefreshTokenTTL is how long a persisted since/gap token is accepted (same as the timelines).
	RefreshTokenTTL = 30 * 24 * time.Hour
	// MaxActorIDs bounds Notification.ActorIDs on a collapsed like row (the last N distinct actors):
	// a viral post must not grow one document toward Firestore's 1 MiB or its 1 write/s sustained limit.
	MaxActorIDs = 50
	// MaxShownActors is the most actors List hydrates onto one row (Notification.actors, the avatar stack).
	MaxShownActors = 3
	// MaxPageProfileLookup bounds the ids of each of List's Directory lookups (the caller, for seen_at, the displayed
	// actors, for their account status, then the faces): identity's batched GetProfiles takes at most 50 ids per call.
	// One call per page, two only when a page has more than 49 distinct displayed actors.
	MaxPageProfileLookup = 50
	// MaxFCMTokenBytes bounds a registration token (real ones are ~160-200 bytes).
	MaxFCMTokenBytes = 4096
)

// Type is a notification kind. The string values are the wire format of Event and the Firestore `type` field.
type Type string

const (
	TypeFollow  Type = "follow"
	TypeMention Type = "mention"
	TypeReply   Type = "reply"
	TypeLike    Type = "like"
	TypeRepost  Type = "repost"
	TypeQuote   Type = "quote"
	// TypeFollowRequest goes to a protected account when someone asks to follow it; TypeFollowAccepted goes to the
	// requester when the request is approved. Neither carries a post or needs the protected set.
	TypeFollowRequest  Type = "follow_request"
	TypeFollowAccepted Type = "follow_accepted"
	// TypeMessage is the push-only direct-message type: one generic FCM push
	// to the recipient, no users/{uid}/notifications row, no badge move, never listed. It names a conversation, not a post.
	TypeMessage Type = "message"
	// TypeMessageSync is a silent data-only FCM nudge emitted on CommitConversation / Welcome creation so other devices
	// catch up and process Welcomes immediately. No visible banner, no row, no badge move.
	TypeMessageSync Type = "message_sync"
	// TypeMessageRead is a silent data-only FCM nudge emitted on MarkConversationRead (when read receipts are on) so the
	// peer's open thread refreshes "Seen" live. No visible banner, no row, no badge move.
	TypeMessageRead Type = "message_read"
	// TypeGroupMessage is the push-only group chat type: one generic visible push ("You have a new group message") to
	// each other member, no row, no badge move. It carries the group id in ConversationID (the client tells the two
	// apart by type); the app syncs the group and decrypts locally.
	TypeGroupMessage Type = "group_message"
	// TypeGroupSync is the silent nudge of a group commit or welcome (as TypeMessageSync), to every member and the
	// actor's own other devices.
	TypeGroupSync Type = "group_sync"
	// TypeBadgeSync is a silent nudge to the caller's own devices after MarkNotificationsSeen (P1-6), so a badge or a
	// posted notification cleared on one device clears on the others. Actor and only recipient are the caller; it
	// names nothing (no row, no conversation, no post) and needs only `notifications` on. iOS sets aps.badge to 0.
	TypeBadgeSync Type = "badge_sync"
	// TypeBeaconRequest goes to a beacon's organiser when someone asks to join; TypeBeaconAccepted to the requester when
	// the organiser accepts; TypeBeaconCancelled to each accepted participant when the organiser cancels;
	// TypeBeaconUpdated to each accepted participant when the organiser changes the start, duration or cost (F28, one
	// row per edit). Each names a beacon (Event.BeaconID), never a post, writes a row and pushes; the recipient needs only
	// `notifications` on (docs/beacons-plan.md PR 5).
	TypeBeaconRequest   Type = "beacon_request"
	TypeBeaconAccepted  Type = "beacon_accepted"
	TypeBeaconCancelled Type = "beacon_cancelled"
	TypeBeaconUpdated   Type = "beacon_updated"
	// TypeCommunityBanned and TypeCommunityUnbanned go to the member a moderator (or the owner) banned or unbanned;
	// TypeCommunityModeratorAdded and TypeCommunityModeratorRemoved to the member the owner appointed or removed as a
	// moderator; TypeCommunityRemoved to the member a moderator removed without a ban; TypeCommunityOwner to the moderator
	// the owner handed the community to. Each names a community (Event.CommunityID), never a post, writes one row per change and pushes; the
	// recipient needs only `notifications` on. No preference group governs them (a change to your own standing in a
	// community is always worth knowing); the join and post-decision types below are the communities group.
	TypeCommunityBanned           Type = "community_banned"
	TypeCommunityUnbanned         Type = "community_unbanned"
	TypeCommunityModeratorAdded   Type = "community_moderator_added"
	TypeCommunityModeratorRemoved Type = "community_moderator_removed"
	TypeCommunityRemoved          Type = "community_removed"
	TypeCommunityOwner            Type = "community_owner"
	// TypeCommunityJoinRequest goes to the owner and each moderator of a PRIVATE community when someone asks to join it: one
	// row per community per hour (the hour is in the row id), so a burst of requests is one row and one push; the actor is
	// the first requester of the hour. TypeCommunityJoinApproved goes to the requester an owner or moderator approved, one row
	// per approval. Both name a community and follow the rules of the types above.
	TypeCommunityJoinRequest  Type = "community_join_request"
	TypeCommunityJoinApproved Type = "community_join_approved"
	// TypeCommunityPostApproved and TypeCommunityPostDeclined go to the author of a post an owner or moderator approved or
	// declined under the community's post approval: one row per decision. They name the community (the post is the
	// author's own and stays on their profile) and follow the rules of the types above.
	TypeCommunityPostApproved Type = "community_post_approved"
	TypeCommunityPostDeclined Type = "community_post_declined"
	// TypeStoryImpact tells an account that its Full Story notes reached a fixed milestone of people helped
	// (Event.Milestone). Nobody did it: ActorID is the recipient itself, and neither the row nor the push names an actor.
	// One row per milestone ever (at most five an account), normal priority.
	TypeStoryImpact Type = "story_impact"
	// TypeStoryContextOnPost tells a post's author that readers' Full Story context is now shown under the post, and
	// TypeStoryNotePublished and TypeStoryNoteDeclined tell a note's author that it is shown there, or that people did not
	// find it helpful. Raters decided it together, so like TypeStoryImpact they name nobody. Each names the post; a note's
	// two are keyed by the note (Event.NoteID). One row per post, and per note and outcome, ever; normal priority.
	TypeStoryContextOnPost Type = "story_context"
	TypeStoryNotePublished Type = "story_note_published"
	TypeStoryNoteDeclined  Type = "story_note_declined"
)

// MessagingFlagName is the wire name of FEATURE_MESSAGING (messaging.FlagName). notifications cannot import messaging,
// so the push-only message type checks the recipient's flag by this literal; a test pins it to the messaging constant
// through the apiserver wiring.
const MessagingFlagName = "messaging"

// allTypes is every known type: the one list Valid reads and the wire-id guard test walks, so a new type cannot skip
// the decision of how its row id goes on the wire.
var allTypes = []Type{
	TypeFollow, TypeMention, TypeReply, TypeLike, TypeRepost, TypeQuote, TypeFollowRequest, TypeFollowAccepted,
	TypeMessage, TypeMessageSync, TypeMessageRead, TypeGroupMessage, TypeGroupSync, TypeBadgeSync,
	TypeBeaconRequest, TypeBeaconAccepted, TypeBeaconCancelled, TypeBeaconUpdated,
	TypeCommunityBanned, TypeCommunityUnbanned, TypeCommunityModeratorAdded, TypeCommunityModeratorRemoved,
	TypeCommunityRemoved, TypeCommunityOwner, TypeCommunityJoinRequest, TypeCommunityJoinApproved,
	TypeCommunityPostApproved, TypeCommunityPostDeclined, TypeStoryImpact,
	TypeStoryContextOnPost, TypeStoryNotePublished, TypeStoryNoteDeclined,
}

// Valid reports whether t is a known type.
func (t Type) Valid() bool { return slices.Contains(allTypes, t) }

// directSocial reports whether t is a high-intent direct social notification
// (replies, mentions, quotes, follow requests/accepts, plan updates) that gets
// its own higher push budget, high-priority delivery, and per-subject collapse
// so engagement bursts (likes/reposts/follows) can never starve conversations.
func (t Type) directSocial() bool {
	switch t {
	case TypeReply, TypeMention, TypeQuote, TypeFollowRequest, TypeFollowAccepted,
		TypeBeaconRequest, TypeBeaconAccepted, TypeBeaconCancelled, TypeBeaconUpdated,
		TypeCommunityBanned, TypeCommunityUnbanned, TypeCommunityModeratorAdded, TypeCommunityModeratorRemoved,
		TypeCommunityRemoved, TypeCommunityOwner, TypeCommunityJoinRequest, TypeCommunityJoinApproved,
		TypeCommunityPostApproved, TypeCommunityPostDeclined:
		return true
	}
	return false
}

// ActorKeyedID reports whether the stored row id of type t ends in the actor's uid as its last "_" segment
// (follow_<uid>, follow_request_<uid>, follow_accepted_<uid>, repost_<postId>_<uid>, beacon_request_<beaconId>_<uid>).
// A uid never contains "_", so that segment is exactly the uid.
func (t Type) ActorKeyedID() bool {
	switch t {
	case TypeFollow, TypeFollowRequest, TypeFollowAccepted, TypeRepost, TypeBeaconRequest:
		return true
	}
	return false
}

// TombstonePublicID is the wire id of an account that has no public id (not minted yet, or erased): the edge's
// publicid.Tombstone, so the push, the export and every listed row use the one "account unavailable" id.
const TombstonePublicID = publicid.Tombstone

// NotificationIDActorSpan is where the actor's uid sits in a stored row id of type t, storedID[start:end], and so where
// WireNotificationID writes the public id: everything after the last "_" (the whole id when it has none; end is always
// len(storedID)). ok=false for a type whose id names no actor. It is the edge's rule (publicid.Rule answers a span), and
// WireNotificationID is defined by it, so the push and the listed row get the same wire id.
func NotificationIDActorSpan(storedID string, t Type) (start, end int, ok bool) {
	if !t.ActorKeyedID() {
		return 0, 0, false
	}
	return strings.LastIndexByte(storedID, '_') + 1, len(storedID), true
}

// NotificationIDActor returns the actor uid a stored row id of type t ends in (ok=false for a type whose id names no
// actor, or an id with no "_" or an empty last segment). The edge uses it to collect the uids to resolve for a page.
func NotificationIDActor(storedID string, t Type) (string, bool) {
	start, end, ok := NotificationIDActorSpan(storedID, t)
	if !ok || start == 0 || start == end {
		return "", false
	}
	return storedID[start:end], true
}

// WireNotificationID is the form of a stored row id sent to a caller or device with FEATURE_PUBLIC_IDS on: for the
// actor-keyed types (ActorKeyedID) the last "_" segment, the actor's uid, is replaced by actorPublicID, or by
// TombstonePublicID when that is empty or not a well-formed public id. The swap is unconditional (it never compares the
// segment with a uid), so a wire id can never carry a uid; an id with no "_" at all is replaced whole. Every other type
// is returned unchanged. Stored ids, dedupe and cursors keep the stored form; the result is stable for one actor and,
// because a public id is unique, unique per row. Pure: no read, no flag.
func WireNotificationID(storedID string, t Type, actorPublicID string) string {
	start, end, ok := NotificationIDActorSpan(storedID, t)
	if !ok {
		return storedID
	}
	if !identity.ValidPublicID(actorPublicID) {
		actorPublicID = TombstonePublicID
	}
	return storedID[:start] + actorPublicID + storedID[end:]
}

// needsPost reports whether events of type t must name a post.
func (t Type) needsPost() bool {
	return !t.needsBeacon() && !t.needsCommunity() && !t.pushOnly() && t != TypeStoryImpact && t != TypeFollow && t != TypeFollowRequest && t != TypeFollowAccepted
}

// needsBeacon reports whether events of type t must name a beacon (and never a post).
func (t Type) needsBeacon() bool {
	return t == TypeBeaconRequest || t == TypeBeaconAccepted || t == TypeBeaconCancelled || t == TypeBeaconUpdated
}

// needsCommunity reports whether events of type t must name a community (and never a post).
func (t Type) needsCommunity() bool {
	return t == TypeCommunityBanned || t == TypeCommunityUnbanned || t == TypeCommunityModeratorAdded ||
		t == TypeCommunityModeratorRemoved || t == TypeCommunityRemoved || t == TypeCommunityOwner ||
		t == TypeCommunityJoinRequest || t == TypeCommunityJoinApproved || t == TypeCommunityPostApproved ||
		t == TypeCommunityPostDeclined
}

// actorless reports whether type t is something nobody did: the event names its one recipient as the actor, and the row
// and the push name no one.
func (t Type) actorless() bool {
	return t == TypeStoryImpact || t == TypeStoryContextOnPost || t.needsNote()
}

// needsNote reports whether events of type t are about one Full Story note, which their row is keyed by.
func (t Type) needsNote() bool { return t == TypeStoryNotePublished || t == TypeStoryNoteDeclined }

// pushOnly reports whether events of type t produce a push and no users/{uid}/notifications row.
func (t Type) pushOnly() bool {
	return t == TypeMessage || t == TypeMessageSync || t == TypeMessageRead || t == TypeGroupMessage || t == TypeGroupSync ||
		t == TypeBadgeSync
}

// messaging reports whether t is a push-only messaging type: it names a conversation and needs `messaging` on.
// TypeBadgeSync is push-only but not messaging.
func (t Type) messaging() bool { return t.pushOnly() && t != TypeBadgeSync }

// PushOnly reports whether events of type t produce a push and no row (the messaging types). Producers outside this
// package use it to keep such events out of the durable notification retry: a late message push is noise.
func (t Type) PushOnly() bool { return t.pushOnly() }

// silentPush reports whether events of type t are data-only nudges with no visible OS notification banner.
func (t Type) silentPush() bool {
	return t == TypeMessageSync || t == TypeMessageRead || t == TypeGroupSync || t == TypeBadgeSync
}

// allowsSelfRecipient reports whether events of type t may target the actor's own other devices (e.g., an MLS
// commit/welcome adding one of the caller's own devices).
func (t Type) allowsSelfRecipient() bool {
	return t == TypeMessageSync || t == TypeGroupSync || t == TypeBadgeSync || t.actorless()
}

// postBearing reports whether a row of type t exposes a post of the actor to the recipient, so an actor the recipient
// may not see must not produce it. Like is excluded by design (the actor liked the recipient's own
// post); follow, follow_request and follow_accepted name no post.
func (t Type) postBearing() bool {
	switch t {
	case TypeMention, TypeReply, TypeQuote, TypeRepost:
		return true
	}
	return false
}

// Platform is a device platform.
type Platform string

const (
	PlatformIOS     Platform = "ios"
	PlatformAndroid Platform = "android"
	PlatformWeb     Platform = "web"
)

// Event is what a producer reports: Actor did Type to each recipient (about PostID, except follows).
type Event struct {
	Type         Type
	ActorID      string
	RecipientIDs []string
	// PostID is the subject post: the mentioning/replying/quoting post, or the liked/reposted post.
	PostID string
	// ConversationID is the 32-hex direct-message conversation (TypeMessage only; additive, wire v stays 1).
	ConversationID string
	// MessageID is the 32-hex message a TypeMessage event delivers (additive, wire v stays 1; empty for every other
	// type). The push carries it so the device shows that message's text or a generic line.
	MessageID string
	// BeaconID is the 19-digit beacon (the beacon types only; additive, wire v stays 1).
	BeaconID string
	// CommunityID is the 19-digit community (the community types only; additive, wire v stays 1).
	CommunityID string
	// Milestone is the people-helped total reached (TypeStoryImpact only; additive, wire v stays 1).
	Milestone int64
	// NoteID is the 19-digit Full Story note (TypeStoryNotePublished and TypeStoryNoteDeclined only; additive, wire v stays
	// 1). It is in the row's id and nowhere else.
	NoteID string
	// PreviousStartAt and StartAt say that a TypeBeaconUpdated moved the plan's start, and from when to when; both zero
	// for a change of duration or cost and for every other type (additive, wire v stays 1). Never in a push.
	PreviousStartAt, StartAt time.Time
	// ActorGone (TypeBeaconCancelled only; additive, wire v stays 1): the actor's account is being deleted. The row is
	// written without naming them, so it outlives the account; ActorID only decides blocks and mutes.
	ActorGone bool
	// At is when the action committed (informational: createdAt is the handler's commit time).
	At time.Time
}

// Emitter is the one seam other slices call after their commit. Emit is best effort: it never fails
// the caller's operation, and it must not be called inside a transaction. A returned error is
// informational (already logged); callers ignore it.
type Emitter interface {
	Emit(ctx context.Context, e Event) error
}

// Actor is the denormalized actor snapshot stored on a notification row.
type Actor struct {
	UserID      string
	Handle      string
	DisplayName string
	AvatarURL   string
	Verified    bool
}

// Notification is one users/{uid}/notifications/{id} row.
type Notification struct {
	ID   string
	Type Type
	// Actor is the most recent actor; ActorIDs are the last MaxActorIDs distinct actors folded into the row (>= 1, but
	// none on a row whose actor was already gone: Actor is then goneHost, without an id; and none on an actorless row).
	Actor    Actor
	ActorIDs []string
	// ActorCount is every distinct actor folded in (>= len(ActorIDs); 0 on rows written before the field).
	ActorCount int
	PostID     string
	// BeaconID is the subject beacon of a beacon-type row (empty otherwise).
	BeaconID string
	// CommunityID is the subject community of a community-type row (empty otherwise).
	CommunityID string
	// Milestone is the people-helped total of a TypeStoryImpact row (0 otherwise).
	Milestone int64
	// PreviousStartAt and StartAt are the plan's start before and after the edit of a TypeBeaconUpdated row that moved it
	// (both zero otherwise, and on rows written before the fields).
	PreviousStartAt, StartAt time.Time
	CreatedAt                time.Time
	// Actors is read-time only (never stored): up to MaxShownActors visible actors of the row, newest first, hydrated
	// live by List from the identity Directory. Empty on a row with no ActorIDs (a failed lookup fails the page).
	Actors []LiveActor
}

// LiveActor is one live actor of a listed row (Notification.actors): the identity profile as of read time, at most
// as stale as the Directory cache. Unlike the frozen Actor it carries the is_private lock badge (display only).
type LiveActor struct {
	UserID      string
	Handle      string
	DisplayName string
	AvatarURL   string
	Verified    bool
	IsPrivate   bool
}

// Device is one users/{uid}/devices/{deviceId} row.
type Device struct {
	ID        string
	Token     string
	Platform  Platform
	CreatedAt time.Time
	UpdatedAt time.Time
	// SignedInAt is the auth_time (whole seconds) of the sign-in that registered it; zero = not known.
	SignedInAt time.Time
}

// Push is the FCM payload: no post text, no handle.
type Push struct {
	Type           Type
	NotificationID string
	PostID         string
	ActorID        string
	// ConversationID is the only identifier a TypeMessage push carries (no actor, no post, no text), with MessageID.
	ConversationID string
	// MessageID is the delivered message (TypeMessage only; 32 hex, random, says nothing about the content). Empty for
	// every other type, and on an event whose id is not 32 hex.
	MessageID string
	// BeaconID replaces PostID on a beacon-type push (ids only, no title or venue).
	BeaconID string
	// CommunityID replaces PostID on a community-type push (ids only, no name).
	CommunityID string
	// PublicIDs is FEATURE_PUBLIC_IDS for the recipient. When set, the FCM payload carries ActorPublicID as actorId
	// (omitted when it is empty) and WireNotificationID as notificationId; ActorID and NotificationID stay the stored
	// values (the row and its log pseudonym) and never reach the device. When false the payload is today's, and
	// ActorPublicID is ignored.
	PublicIDs bool
	// ActorPublicID is the actor's public id from the profile the delivery already loaded ("" = none).
	ActorPublicID string
	// Platform is the target device's platform (set per device by Fanout.push). Used by FCMSender to tailor
	// TypeMessage delivery: Android gets a high-priority data-only wake for local decryption, while iOS gets
	// mutable-content: 1, which a notification service extension needs (the app has none yet).
	Platform Platform
	// Badge is the recipient's unread count for aps.badge on a visible iOS push (P1-6), set per device by Fanout.push
	// when FanoutDeps.Badge is wired; nil leaves the app's badge as it is. Never sent to Android or the web.
	Badge *int64
}

// BadgeCounter is the unread count Fanout puts on visible iOS pushes (*UnreadBadge implements it).
type BadgeCounter interface {
	UnreadNotifications(ctx context.Context, uid string, since time.Time) (int64, error)
}

// ErrTokenUnregistered is returned by PushSender.Send when FCM says the token is no longer valid: the device is
// pruned.
var ErrTokenUnregistered = errors.New("notifications: fcm token unregistered")

// PushSender sends one push to one FCM token.
type PushSender interface {
	Send(ctx context.Context, token string, p Push) error
}

// ErrTokenInvalid is returned by TokenValidator.Validate when FCM definitively rejects the registration token
// (INVALID_ARGUMENT, UNREGISTERED or SENDER_ID_MISMATCH): it is not a real token of this project.
var ErrTokenInvalid = errors.New("notifications: fcm token invalid")

// TokenValidator checks a registration token with FCM before it is stored (N-5). nil error = accept. An error that
// is not ErrTokenInvalid means "could not tell" (FCM unconfigured, quota, network, permission): the caller fails
// open, because the FCM IAM role may not be applied yet and a push outage must not block device registration.
type TokenValidator interface {
	Validate(ctx context.Context, token string) error
}

// Publisher publishes one Pub/Sub message (pkg/platform/pubsubpublish.Publisher).
type Publisher interface {
	Publish(ctx context.Context, data []byte) error
}

// FlagChecker is the seam to pkg/platform/flags.Registry.
type FlagChecker interface {
	Enabled(uid, name string) bool
}

// FreshSessionCuts answers the account's session cut (users/{uid}.sessionsValidAfter) from an UNCACHED read: zero for none
// or for a uid without a profile. RegisterDevice reads it so a session from before a cut cannot register push inside the
// other instances' 60 s profile-cache window (lane D PR 5 fix round 1); the composition root fills it.
type FreshSessionCuts interface {
	FreshSessionsValidAfter(ctx context.Context, uid string) (time.Time, error)
}

// SeenStore writes users/{uid}.notificationsSeenAt (identity.FirestoreRepo).
type SeenStore interface {
	MarkNotificationsSeen(ctx context.Context, uid string, at time.Time) error
}

// Directory is the identity seam (identity.Directory).
type Directory = identity.Directory

// Social is the graph seam (graph.Reader): the recipient's cached social context for suppression.
type Social = graph.Reader

// BlockLookup is the batched blocked-by seam (graph.BlockLookup): List consults it only when the caller's blockedBy
// overflowed, to establish whether the actors on the page have blocked the caller.
type BlockLookup = graph.BlockLookup

// UnreadBadgeCap is the most unseen rows the GetMe badge counts (the client shows "99+" at the cap).
const UnreadBadgeCap = 100

// UnreadBadgeWindow is how many of the newest unseen rows the badge reads one by one to drop hidden actors when the
// caller blocks or mutes anyone (P1-7: was UnreadBadgeCap, up to 100 billed reads per GetMe miss). Rows past the
// window are counted by one aggregation. It must not exceed graph.MaxBlockLookup (a test pins this).
const UnreadBadgeWindow = 25

// UnreadStore is the storage half of UnreadBadge (*FirestoreRepo implements it). Both reads are on the caller's own
// users/{uid}/notifications with createdAt > since and Limit limit.
type UnreadStore interface {
	// CountUnread is a count() aggregation of the unseen rows.
	CountUnread(ctx context.Context, uid string, since time.Time, limit int) (int64, error)
	// UnreadActors returns the displayed actor id of each unseen row, newest first (a projection on actor.userId).
	UnreadActors(ctx context.Context, uid string, since time.Time, limit int) ([]string, error)
}

// UnreadBadge implements identity.NotificationBadge without identity importing this package: the method has
// exactly the interface's shape, so apiserver passes it to identity.WithNotificationBadge. It counts the unseen rows
// ListNotifications would show by the block and mute rule (see UnreadNotifications), at most UnreadBadgeCap; it does
// not apply List's actor-status rule (see unreadVisible).
type UnreadBadge struct {
	store  UnreadStore
	social Social
	blocks BlockLookup
}

// NewUnreadBadge builds the badge. social is the caller's cached graph snapshot (required); blocks is asked only
// when the caller's blockedBy overflowed (nil then fails the count, as it fails List).
func NewUnreadBadge(store UnreadStore, social Social, blocks BlockLookup) *UnreadBadge {
	return &UnreadBadge{store: store, social: social, blocks: blocks}
}

// UnreadNotifications returns how many rows newer than since the caller would see in ListNotifications (block and
// mute rule only), capped at UnreadBadgeCap. It never writes. See unreadVisible for the reads.
func (b *UnreadBadge) UnreadNotifications(ctx context.Context, uid string, since time.Time) (int64, error) {
	return b.unreadVisible(ctx, uid, since)
}

// Checkpoint resumes Eraser.PurgeUser across calls. The zero value starts from the beginning.
type Checkpoint struct {
	// Step: 0 devices, 1 the user's own notifications, 2 notifications other users hold about this user.
	Step int
	// Deleted counts documents processed so far: deleted, or (purge step 2) repointed/unfolded in place.
	Deleted int
}

// Eraser is the delete-cascade building block; PurgeUser is resumable.
type Eraser interface {
	PurgeUser(ctx context.Context, uid string, cp Checkpoint) (next Checkpoint, done bool, err error)
}

// ActorSweeper is the opsctl seam over purge step 2 (N-4): remove the rows other users hold about an actor.
// Implemented by FirestoreRepo.SweepActorRows (sweep.go).
type ActorSweeper interface {
	SweepActorRows(ctx context.Context, uid string, cp Checkpoint) (next Checkpoint, done bool, err error)
}

// AudienceChecker is the consumer-side audience seam: may viewer see author's posts, given whether
// viewer follows author (read from the viewer's graph snapshot, which the fan-out already holds, so a check costs 0
// reads). apiserver adapts it from posts.Audience.CanSee, so the one rule stays in one place and this package never
// reads the protected set itself. A non-nil error means the set is unavailable (the loader failed closed): the
// caller must not treat it as "visible".
type AudienceChecker interface {
	CanSee(ctx context.Context, viewerUID, authorUID string, following bool) (bool, error)
}

// AudienceFunc adapts a function to AudienceChecker.
type AudienceFunc func(ctx context.Context, viewerUID, authorUID string, following bool) (bool, error)

// CanSee implements AudienceChecker.
func (f AudienceFunc) CanSee(ctx context.Context, viewerUID, authorUID string, following bool) (bool, error) {
	return f(ctx, viewerUID, authorUID, following)
}
