package messaging

import (
	"context"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
)

// Repo is the storage seam of messaging.Service: the three collections behind one interface, so a group
// fan-out or a listener-backed store changes no caller (seam). FirestoreRepo is the implementation.
type Repo interface {
	// GetConversation reads conversations/{id}. found is false for a missing document.
	GetConversation(ctx context.Context, id string) (conv ConvDoc, found bool, err error)
	// GetConversations reads conversations/{id} for every id with one GetAll (at most MaxPageSize ids); a missing document
	// is absent from the result.
	GetConversations(ctx context.Context, ids []string) (map[string]ConvDoc, error)
	// Send runs the SendMessage transaction.
	Send(ctx context.Context, p SendParams) (SendResult, error)
	// ListEntries reads one page of the caller's entries in a folder.
	ListEntries(ctx context.Context, uid string, folder string, q ListQuery) ([]EntryRow, error)
	// CountRequests is count() on the caller's dmRequests, capped at requestCountCap.
	CountRequests(ctx context.Context, uid string) (int64, error)
	// CountUnreadConversations is count() on the caller's dmInbox where unreadCount > 0, Limit unreadConversationsCap.
	CountUnreadConversations(ctx context.Context, uid string) (int64, error)
	// ListPinned, CountPinned and CountArchived read the caller's dmInbox by pinnedAt or archivedAt, bounded by
	// MaxPinnedChats and maxArchivedCount (chat_settings.go).
	ListPinned(ctx context.Context, uid string) ([]EntryRow, error)
	CountPinned(ctx context.Context, uid string) (int64, error)
	CountArchived(ctx context.Context, uid string) (int64, error)
	// UpdateChatSettings changes the caller's own settings of a conversation in their inbox, and answers their entry as it
	// is afterwards; ErrNotFound without one, errPinnedLimit for a pin past the limit.
	UpdateChatSettings(ctx context.Context, uid, convID string, c ChatSettingsChange, at time.Time) (EntryDoc, error)
	// ListMessages reads one page of a conversation's messages.
	ListMessages(ctx context.Context, convID string, q MessageQuery) ([]MessageRow, error)
	// MarkRead sets unreadCount = 0 and lastReadAt on the caller's own entry, in dmInbox else dmRequests, with an Exists
	// precondition, with no read; found is false (and nothing is written) when neither entry exists. receipt also sets
	// readReceiptAt (F3: the caller's read-receipts setting is on); false leaves any earlier readReceiptAt as it was.
	MarkRead(ctx context.Context, uid, convID string, at time.Time, receipt bool) (found bool, err error)
	// GetEntry reads the caller's own entry in one folder (entryInbox or entryRequests, from entryFolder). found is false for a missing entry (delete-for-me, or never created).
	GetEntry(ctx context.Context, uid, convID, folder string) (entry EntryDoc, found bool, err error)
	// GetMessage reads one stored message (report a message); found is false for a missing document.
	GetMessage(ctx context.Context, convID, msgID string) (msg MsgDoc, found bool, err error)
	// Accept runs the AcceptMessageRequest transaction: it reads the conversation and the caller's dmRequests entry, writes two docs and deletes
	// the request entry; an already accepted conversation reads once and writes nothing.
	Accept(ctx context.Context, p AcceptParams) (AcceptResult, error)
	// Delete runs the DeleteConversation transaction: it reads the conversation and the caller's entry, writes
	// clearedAt and clearedKey and deletes the entry; a retry with the same key, or any other repeat of a delete that
	// already happened, writes nothing.
	Delete(ctx context.Context, p DeleteParams) (DeleteResult, error)
	// Commit runs the CommitConversation transaction (a commit or a reset): it reads the conversation, the recipient's
	// graph, the commit record of the target pair and the earlier welcome of each addressed device, then moves the pair,
	// creates the record and stores the welcomes; a recognised retry writes nothing.
	Commit(ctx context.Context, p CommitParams) (CommitResult, error)
	// ListCommits reads, in ONE read-only transaction, the conversation (participant check: ErrNotFound for a missing
	// conversation or a non-participant, before any other read) and, for an MLS conversation, one page of its commit
	// records after q.AfterID in document-id order. A NONE conversation answers no rows and no query.
	ListCommits(ctx context.Context, q CommitsQuery) (CommitsPage, error)
	// ListEpochMessages reads one page of conversations/{id}/messages where mlsKey == key, in document-id order, after
	// afterID ("" = from the start), at most limit rows.
	ListEpochMessages(ctx context.Context, convID, key, afterID string, limit int) ([]MessageRow, error)
	// ListEpochMessagesByTime reads one page of conversations/{id}/messages where mlsKey == key, by createdAt then
	// document id (both ascending), after the position "after" (zero = from the start; an empty DocID = at that time,
	// inclusive), at most limit rows. Without the composite index (Firestore FAILED_PRECONDITION) it answers an error
	// wrapping ErrOrderIndex.
	ListEpochMessagesByTime(ctx context.Context, convID, key string, after cursor.Cursor, limit int) ([]MessageRow, error)
	// ListTombstones reads the messages of conversations/{id}/messages whose state is REMOVED or DELETED_ACCOUNT, by
	// document id after afterID ("" = from the start), state only, at most limit rows; more is true when more may exist.
	ListTombstones(ctx context.Context, convID, afterID string, limit int) (rows []TombstoneRow, more bool, err error)
	// ListWelcomes reads one page of users/{uid}/dmWelcomes where deviceId == deviceID, in document-id order, at most limit.
	ListWelcomes(ctx context.Context, uid, deviceID string, limit int) ([]WelcomeRow, error)
	// AckWelcomes deletes users/{uid}/dmWelcomes/{id} for each id (a missing document is a no-op), in one batch.
	AckWelcomes(ctx context.Context, uid string, ids []string) error
	// TombstoneOwnMessage purges ciphertext and marks a message REMOVED if and only if msg.SenderID == p.UID.
	TombstoneOwnMessage(ctx context.Context, p TombstoneOwnParams) (TombstoneOwnResult, error)
	// EditMessage runs the EditMessage transaction (repo_message_controls.go): reads the conversation, the message and, for
	// a change, the participants' entries; writes the message, the conversation's rev and the previews that show it.
	EditMessage(ctx context.Context, p EditParams) (EditResult, error)
	// SetMessageTimer runs the SetMessageTimer transaction: reads the conversation and writes its timer on a change.
	SetMessageTimer(ctx context.Context, p TimerParams) (TimerResult, error)
}

// TombstoneOwnParams are the inputs to Repo.TombstoneOwnMessage.
type TombstoneOwnParams struct {
	UID    string
	ConvID string
	MsgID  string
	Now    time.Time
}

// TombstoneOwnResult is the outcome of Repo.TombstoneOwnMessage.
type TombstoneOwnResult struct {
	Conv    ConvDoc
	Already bool
}

// CommitsQuery is one ListConversationCommits page: the caller (participant check), the conversation, the exclusive lower
// bound as a commit document id ("" = from the start) and the page size.
type CommitsQuery struct {
	UID, ConvID, AfterID string
	Limit                int
}

// CommitsPage is the snapshot ListCommits read: the conversation (its current pair) and the scanned records, in document-id
// order, before any filtering (len(Rows) == Limit is a full page).
type CommitsPage struct {
	Conv ConvDoc
	Rows []CommitRow
}

// CommitRow is one stored commit record with its document id.
type CommitRow struct {
	ID string
	CommitDoc
}

// WelcomeRow is one stored welcome with its document id.
type WelcomeRow struct {
	ID string
	WelcomeDoc
}

// CommitParams is everything the commit transaction needs; the service has already checked the flag, the verified email,
// the key, the conversation id and the pair's form (step 1 of the proto's order).
type CommitParams struct {
	UID, ConvID string
	// Gen and Epoch are the pair the commit is built on; for a Reset, Gen is the generation being replaced and Epoch is
	// ignored.
	Gen, Epoch int64
	Reset      bool
	// Commit is the record's bytes; Welcome and DeviceIDs the welcome stored per device (both empty: no welcome).
	Commit, Welcome []byte
	DeviceIDs       []string
	// FieldErr is the service's verdict on the remaining fields (commit size, the welcome and its device ids, a reset
	// without a welcome), computed before the transaction and ANSWERED only after retry recognition (step 4). nil passes.
	FieldErr error
	Now      time.Time
	// RecipientGraphInTx reads the peer's graph/{uid} through the transaction (a block by the peer refuses). Required.
	RecipientGraphInTx func(ctx context.Context, tx *firestore.Transaction, peer string) (graph.Snapshot, error)
	// CallerBlocks answers "does the caller block peer" from the caller's cached graph snapshot (as a send). Required.
	CallerBlocks func(ctx context.Context, peer string) (bool, error)
	// WelcomeTargets is the welcome-device check against the key directory (not transactional): the owner of each of
	// DeviceIDs among the ACTIVE devices of the caller and peer, errWelcomeDevices when one is neither's (or, for a reset,
	// none is the peer's). Called only when DeviceIDs is not empty, after retry recognition and FieldErr. Required then.
	WelcomeTargets func(ctx context.Context, peer string) ([]welcomeTarget, error)
}

// CommitResult is the outcome of Commit.
type CommitResult struct {
	// Retry: the record this request would create already exists from the same user with identical bytes; nothing was
	// written and Conv is the conversation as read (its pair may be later than the one this commit produced).
	Retry bool
	// Conv is the conversation after the call, from the transaction's own read (the cache is updated from it).
	Conv ConvDoc
}

// AcceptParams is everything the accept transaction needs; the service has already validated the id and the caller's flag.
type AcceptParams struct {
	UID, ConvID string
	Now         time.Time
	// PeerAllowed reports whether the other participant has messaging on (the per-recipient half of the flag gate). It is
	// pure (flags are env vars, no read) and runs inside the transaction once the peer is known, only when something
	// would be written. nil allows.
	PeerAllowed func(peerUID string) bool
}

// AcceptResult is the outcome of Accept.
type AcceptResult struct {
	// Already: the conversation was ACCEPTED before this call; nothing was written.
	Already bool
	// Conv is the conversation after the call, from the transaction's own read (the cache is updated from it).
	Conv ConvDoc
}

// DeleteParams is everything the delete transaction needs.
type DeleteParams struct {
	UID, ConvID string
	Now         time.Time
	// KeyDigest is keyDigest(uid, "DeleteConversation", idempotency_key). It is stored as clearedKey.{uid} with clearedAt, and
	// a delete whose digest equals the stored one is a replay (nothing written, whatever happened since).
	KeyDigest string
}

// DeleteResult is the outcome of Delete.
type DeleteResult struct {
	// Replay: nothing was written, because the request's key digest equals the stored clearedKey (a retry of the last delete),
	// or the entry was gone and the conversation already cleared for the caller.
	Replay bool
	// Folder is the folder the caller's entry lives in (entryInbox or entryRequests); EntryDeleted says one was deleted.
	Folder       string
	EntryDeleted bool
	// Conv is the conversation after the call (clearedAt[caller] included), from the transaction's own read.
	Conv ConvDoc
}

// MessageRow is one stored message with its id (the document id).
type MessageRow struct {
	ID string
	MsgDoc
}

// TombstoneRow is one REMOVED or DELETED_ACCOUNT message of ListTombstones: its id and stored state, nothing else.
type TombstoneRow struct {
	ID    string
	State string
}

// MessageQuery is one page of ListMessages: `createdAt DESC, __name__ DESC`, Limit rows. Before resumes below a position
// (an older page: StartAfter); After keeps only messages strictly newer than a position (a `since` refresh or a gap
// fill: EndBefore); ClearedAt, when set, drops every message with createdAt <= ClearedAt (the caller's delete-for-me).
type MessageQuery struct {
	Limit         int
	Before, After *cursor.Cursor
	ClearedAt     time.Time
}

// EntryRow is one inbox or requests entry with its conversation id (the document id).
type EntryRow struct {
	ID string
	EntryDoc
}

// ListQuery is one page of ListEntries: `lastMessageAt DESC, __name__ DESC`, Limit rows. Before resumes below a position
// (an older page: StartAfter); After keeps only entries strictly newer than a position (a `since` refresh: EndBefore). A
// query with After orders and positions by `changedAt` instead (After.CreatedAt is a changedAt), so a takedown or an erasure
// that changes an entry without moving its lastMessageAt still reaches a cached device.
type ListQuery struct {
	Limit         int
	Before, After *cursor.Cursor
	// Archived: only the archived entries, by archivedAt (After is then nil).
	Archived bool
}

// SendParams is everything the send transaction needs; the service has already validated, checked blocks and flags.
type SendParams struct {
	UID, PeerUID string
	ConvID       string
	MsgID        string
	// Text is the normalised message; RequestHash the digest that tells a replay from a reused key.
	Text, RequestHash string
	// SharedPostID is the original post this message shares ("" for none): stored on the message, flagged on both previews.
	SharedPostID string
	// Enc is the validated encrypted request (nil: plaintext). Text and SharedPostID are then empty and RequestHash is
	// encRequestHash. The transaction applies encGate to the conversation it reads; with Enc.Init (mls_init) it also starts
	// encryption: the conversation's encryption fields, the (1, 0) commit record and the welcomes (putInit).
	Enc *encSend
	// EncryptionRequired: FEATURE_E2EE_REQUIRED is effective for the sender or the recipient (the service read both flags
	// in memory). A plaintext request (Enc nil) is then refused with errRequiredPolicy (ENCRYPTION_REQUIRED) by the
	// transaction, after every CANNOT_MESSAGE refusal and the request cap and before any further read or write
	// (requiredGate).
	EncryptionRequired bool
	Now                time.Time
	// CallerFollowsPeer: the caller follows the recipient (from the caller.s cached graph, 60 s). Mutual = this AND the
	// recipient.s FRESH Following[caller] read in the transaction; it only decides the state of a conversation this send
	// creates.
	CallerFollowsPeer bool
	// CallerSilent: the caller muted the recipient (the flag on the sender.s own entry). Whether the RECIPIENT muted the
	// caller (Silent) is read in the transaction and returned in SendResult.
	CallerSilent bool
	// Caller and Peer are the snapshots written into the other side's entry (caller's into the recipient's, peer's into
	// the sender's).
	Caller, Peer PeerDoc
	// MaxUnanswered is MESSAGES_REQUEST_MAX_UNANSWERED; DMNewLimit the daily new-conversation quota for this caller
	// (the new-account tier already applied).
	MaxUnanswered, DMNewLimit int64
	// RecipientGraphInTx reads the recipient.s graph/{uid} through the transaction (graph.TxReader.SnapshotInTx, uncached).
	// Required. Blocked[caller] refuses the send before every cap; Following[caller] makes
	// the conversation mutual; Muted[caller] makes it silent.
	// RecipientFollowingOnly (F9): the recipient's dm_policy is FOLLOWING_ONLY and FEATURE_DM_POLICY is on for them, as the
	// service read it from the recipient's profile (instance-cached, at most CACHE_TTL stale). The rule itself runs in the
	// transaction against the recipient's fresh Following set (dmPolicyRefuses).
	RecipientFollowingOnly bool
	RecipientGraphInTx     func(ctx context.Context, tx *firestore.Transaction) (graph.Snapshot, error)
	// RecipientInTx reads the recipient.s users/{uid} through the transaction (identity.TxProfiles.ProfileInTx). It
	// is called only when this send creates the conversation (purge race, security review L-3); a missing
	// document or a status other than ACTIVE refuses the send. Required for a new conversation.
	RecipientInTx func(ctx context.Context, tx *firestore.Transaction) (identity.Profile, error)
}

// control reports whether this send is an encrypted control message (delete, receipt, timer, edit, reaction).
func (p SendParams) control() bool { return p.Enc != nil && p.Enc.ControlMessage }

// SendResult is the outcome of Send.
type SendResult struct {
	// Replay: the message already existed with the same request digest; nothing was written.
	Replay bool
	// Created: this send created the conversation.
	Created bool
	// AcceptedByReply: this send was the reply that accepted a request.
	AcceptedByReply bool
	// Silent: the recipient muted the caller (the delivery has no unread increment, no push); Mutual: both follow each
	// other. Both come from the graph document read in the transaction, never from a cache.
	Silent, Mutual bool
	// Muted: the recipient muted the conversation at this moment (UpdateChatSettings): unread as usual, no push.
	Muted bool
	// RecipientInRequests: the recipient's entry for this message is in dmRequests (a request), else dmInbox.
	RecipientInRequests bool
	// Msg is the stored message (the replayed one on a replay); Conv the conversation after the send, best effort.
	Msg  MsgDoc
	Conv ConvDoc
}
