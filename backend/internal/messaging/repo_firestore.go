package messaging

import (
	"context"
	"errors"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	// txTimeout bounds one send transaction (all re-runs), like engagement's. maxTxRuns bounds the re-runs after the SDK's
	// own attempts lost the lock race (two senders opening one conversation, a burst on one conversation document while
	// it is a REQUEST).
	txTimeout = 5 * time.Second
	maxTxRuns = 4
	txBackoff = 20 * time.Millisecond
)

// FirestoreRepo implements Repo (and the eraser and exporter sources) on Firestore. Only messaging code builds the
// paths of the three collections.
type FirestoreRepo struct {
	client *firestore.Client
	quotas *quota.Store
	now    func() time.Time
	// hooks is nil in production; tests set it to commit a competing write at the exact point a race would happen.
	hooks *raceHooks
	// Group photos (groups_photo.go): the media seam, and the writer that stages a replaced photo's retire job.
	photos      GroupPhotoLoader
	retirePhoto func(b store.Batch, gid string, old GroupPhoto, changedAt time.Time) error
	// noteEmptyGroup stages the deletion of a group nobody is in any more (SetEmptyGroupCleanup).
	noteEmptyGroup func(b store.Batch, gid, uid string) error
}

// raceHooks are test seams. afterTombstoneRead runs after the page query and before its writes. For the takedown
// transaction, beforeTakedownRun runs at the start of every run of the body (run is 1-based) and afterTakedownReads after
// its reads and before its writes; an error returned from the latter is the body's, so a test can force the contention
// retry (an Aborted error) and commit a competing write between the two runs, when the first run's locks are released
// (the emulator, like Firestore, holds a transaction's read locks, so a competing write cannot commit inside a run).
type raceHooks struct {
	beforeTakedownRun  func(run int)
	afterTakedownReads func(run int) error
	afterTombstoneRead func()
	// afterCiphertextSweepRead runs between the retention sweep's query and its updates.
	afterCiphertextSweepRead func()
	// afterPlaintextRead runs between the plaintext purge's read of a message page and its updates (purge mode only).
	afterPlaintextRead func()
	// commitThenFail runs after a send, accept or delete transaction COMMITTED and returns the error the caller then sees
	// (a deadline that expires while the commit is in flight; the write is applied, the client is told it failed).
	commitThenFail func() error
	takedownRuns   int
}

func (h *raceHooks) takedownRunStart() {
	if h == nil {
		return
	}
	h.takedownRuns++
	if h.beforeTakedownRun != nil {
		h.beforeTakedownRun(h.takedownRuns)
	}
}

func (h *raceHooks) takedownReads() error {
	if h == nil || h.afterTakedownReads == nil {
		return nil
	}
	return h.afterTakedownReads(h.takedownRuns)
}

func (h *raceHooks) tombstoneRead() {
	if h != nil && h.afterTombstoneRead != nil {
		h.afterTombstoneRead()
	}
}

func (h *raceHooks) ciphertextSweepRead() {
	if h != nil && h.afterCiphertextSweepRead != nil {
		h.afterCiphertextSweepRead()
	}
}

func (h *raceHooks) plaintextRead() {
	if h != nil && h.afterPlaintextRead != nil {
		h.afterPlaintextRead()
	}
}

var _ Repo = (*FirestoreRepo)(nil)

// NewFirestoreRepo builds the repo. quotas is needed by Send only (quotas/{uid}.dmNew).
func NewFirestoreRepo(client *firestore.Client, quotas *quota.Store) *FirestoreRepo {
	return &FirestoreRepo{client: client, quotas: quotas, now: time.Now}
}

func (r *FirestoreRepo) convRef(id string) *firestore.DocumentRef {
	return r.client.Collection(conversationsCollection).Doc(id)
}

func (r *FirestoreRepo) msgRef(convID, msgID string) *firestore.DocumentRef {
	return r.convRef(convID).Collection(messagesCollection).Doc(msgID)
}

func (r *FirestoreRepo) inboxRef(uid, convID string) *firestore.DocumentRef {
	return r.client.Collection(usersCollection).Doc(uid).Collection(dmInboxCollection).Doc(convID)
}

func (r *FirestoreRepo) requestsRef(uid, convID string) *firestore.DocumentRef {
	return r.client.Collection(usersCollection).Doc(uid).Collection(dmRequestsCollection).Doc(convID)
}

// GetConversation implements Repo.
func (r *FirestoreRepo) GetConversation(ctx context.Context, id string) (ConvDoc, bool, error) {
	snap, err := r.convRef(id).Get(ctx)
	if status.Code(err) == codes.NotFound {
		return ConvDoc{}, false, nil
	}
	if err != nil {
		return ConvDoc{}, false, fmt.Errorf("messaging: get conversation: %w", err)
	}
	var c ConvDoc
	if err := snap.DataTo(&c); err != nil {
		return ConvDoc{}, false, fmt.Errorf("messaging: decode conversation: %w", err)
	}
	return c, true, nil
}

// GetConversations implements Repo: one GetAll on conversations/{id} for every id (ListConversations passes the
// erased-peer rows of one page, so at most MaxPageSize; more is an error, never a larger read). Missing documents are
// absent, not an error.
func (r *FirestoreRepo) GetConversations(ctx context.Context, ids []string) (map[string]ConvDoc, error) {
	out := make(map[string]ConvDoc, len(ids))
	if len(ids) == 0 {
		return out, nil
	}
	if len(ids) > MaxPageSize {
		return nil, fmt.Errorf("messaging: get conversations: %d ids exceeds the limit of %d", len(ids), MaxPageSize)
	}
	refs := make([]*firestore.DocumentRef, len(ids))
	for i, id := range ids {
		refs[i] = r.convRef(id)
	}
	snaps, err := r.client.GetAll(ctx, refs)
	if err != nil {
		return nil, fmt.Errorf("messaging: get conversations: %w", err)
	}
	for i, snap := range snaps {
		if !snap.Exists() {
			continue
		}
		var c ConvDoc
		if err := snap.DataTo(&c); err != nil {
			return nil, fmt.Errorf("messaging: decode conversation: %w", err)
		}
		out[ids[i]] = c
	}
	return out, nil
}

// GetEntry implements Repo: users/{uid}/dmInbox/{convId} or dmRequests/{convId} by folder (entryRequests, else inbox).
func (r *FirestoreRepo) GetEntry(ctx context.Context, uid, convID, folder string) (EntryDoc, bool, error) {
	snap, err := r.entryRef(uid, convID, folder).Get(ctx)
	if status.Code(err) == codes.NotFound {
		return EntryDoc{}, false, nil
	}
	if err != nil {
		return EntryDoc{}, false, fmt.Errorf("messaging: get entry: %w", err)
	}
	var e EntryDoc
	if err := snap.DataTo(&e); err != nil {
		return EntryDoc{}, false, fmt.Errorf("messaging: decode entry: %w", err)
	}
	return e, true, nil
}

// GetMessage implements Repo: the stored message; found is false when it is missing. A send reads it to answer a
// replay, a message report to take its evidence.
func (r *FirestoreRepo) GetMessage(ctx context.Context, convID, msgID string) (MsgDoc, bool, error) {
	snap, err := r.msgRef(convID, msgID).Get(ctx)
	if status.Code(err) == codes.NotFound {
		return MsgDoc{}, false, nil
	}
	if err != nil {
		return MsgDoc{}, false, fmt.Errorf("messaging: get message: %w", err)
	}
	var m MsgDoc
	if err := snap.DataTo(&m); err != nil {
		return MsgDoc{}, false, fmt.Errorf("messaging: decode message: %w", err)
	}
	return m, true, nil
}

// Send implements Repo: one transaction.
//
// Reads, fresh and before any write: conversations/{convId} (1) and the recipient.s graph/{uid} (1, RecipientGraphInTx,
// a Block, Mute or Unfollow by the recipient decides this send; a gone conversation stops before it). A missing
// conversation adds the recipient.s users/{uid} (1, RecipientInTx) and quotas/{uid} (1): 4 in all. A send refused by the unanswered-request
// cap first reads the message document (1) because a replay of the last allowed message must replay, not refuse; so does a
// send into an existing conversation refused by encGate (ENCRYPTION_REQUIRED, VALIDATION ciphertext, STALE_EPOCH).
// An encrypted send (p.Enc) stores ciphertext, commitment, the pair, mlsKey and ctExpireAt on the message and an empty,
// encrypted preview; it never writes the conversation beyond what a plaintext send writes, except an mls_init.
//
// mls_init (p.Enc.Init) reads, after every refusal and before any write, the earlier welcome of each addressed device
// (at most MaxWelcomeDevices queries, Limit 1 each) and the (1, 0) commit record (1 read: only a leftover of an earlier
// conversation with this id can be there), at most 11 reads, and writes in addition: the conversation's encryption fields (in
// the conversation Create of a new one, or in the one Update of an existing one, merged with requestCount or state when
// those are written too: at most 1 extra write), the commit record (1, 0) (Create; over a leftover, an Update under its
// update time), one welcome per device (Set) and
// the delete of each device's earlier welcome: at most 1 + 1 + 10 + 10 = 22 writes beyond an ordinary send. The answers
// it adds (encGate): the welcome-device verdict (computed before the transaction, answered after every existing refusal
// and after the replay lookup of an existing conversation), then STALE_EPOCH for a conversation already MLS.
//
// Writes: the message (Create, deterministic id), the sender's dmInbox entry and the recipient's entry (field-level
// Set with MergeAll; unreadCount is a FieldValue.Increment unless the recipient muted the caller). An accepted
// conversation writes only those three. An existing REQUEST also updates the conversation (requestCount +1). A new
// conversation also creates the conversation and increments quotas.dmNew. The reply that accepts a request updates the
// conversation state and deletes the replier's dmRequests entry (it moves to dmInbox). The entry maps also carry
// requestPending (set or deleted inside the same MergeAll writes).
//
// A replay is AlreadyExists at commit on the message Create: the whole transaction rolls back, the stored
// message is read and returned, or ErrKeyReused when its request digest differs. A message a moderator took
// down (state REMOVED, digest cleared) replays as that tombstone.
//
// An error from Send does NOT prove nothing was written. txTimeout (or the request deadline) can expire while the
// Commit RPC is in flight; Firestore does not roll a commit back because the client stopped waiting, so the message may be
// stored while the caller sees DeadlineExceeded (service.failure maps it to UNAVAILABLE busy). The retry is safe by
// construction: the message id derives from (sender, key), so the same-key retry is AlreadyExists at commit and replays.
func (r *FirestoreRepo) Send(ctx context.Context, p SendParams) (SendResult, error) {
	if r.quotas == nil {
		return SendResult{}, errors.New("messaging: repo has no quota store configured")
	}
	// Two passes at most: the second only when AlreadyExists came from the conversation Create of a concurrent first
	// message instead of from the message (the SDK normally serialises that by aborting and re-running the body).
	for pass := 0; pass < 2; pass++ {
		var res SendResult
		attempts, err := store.RunTransactionRetry(ctx, r.txRunner(), store.TxnRetry{Timeout: txTimeout, MaxRuns: maxTxRuns, Backoff: txBackoff},
			func(ctx context.Context, tx *firestore.Transaction) error {
				var terr error
				res, terr = r.sendTx(ctx, tx, p)
				return terr
			})
		store.NoteTxnAttempts(ctx, "messaging_txn_contention", attempts)
		switch {
		case err == nil:
			return res, nil
		case status.Code(err) != codes.AlreadyExists:
			return SendResult{}, err
		}
		stored, found, gerr := r.GetMessage(ctx, p.ConvID, p.MsgID)
		if gerr != nil {
			return SendResult{}, gerr
		}
		if !found {
			continue
		}
		// A moderator takedown clears the digest (and the text), so a retry of the same key can no longer be compared: it
		// replays the tombstone (REMOVED) instead of answering "key reused". The message id is derived from the sender's own
		// uid and key, so only the sender gets here. The plaintext purge clears the digest too (textRemoved): a purged message
		// that is still VISIBLE replays as stored (text_removed, no text). A purged one later tombstoned by the eraser
		// (DELETED_ACCOUNT) does not: it keeps the tombstone's rule.
		if stored.State != msgRemoved && (!stored.TextRemoved || stored.State != msgVisible) && stored.RequestHash != p.RequestHash {
			return SendResult{}, ErrKeyReused
		}
		return SendResult{Replay: true, Msg: stored, Conv: res.Conv}, nil
	}
	return SendResult{}, fmt.Errorf("messaging: send: %w", store.ErrContended)
}

// txConversation reads conversations/{id} inside a transaction (always fresh, never the instance cache). A missing
// document is nil. Send, Accept and Delete all open their transaction with it.
func (r *FirestoreRepo) txConversation(ctx context.Context, tx *firestore.Transaction, id string) (*ConvDoc, error) {
	snap, err := tx.Get(r.convRef(id))
	switch status.Code(err) {
	case codes.OK:
		var c ConvDoc
		if derr := snap.DataTo(&c); derr != nil {
			return nil, fmt.Errorf("messaging: decode conversation: %w", derr)
		}
		return &c, nil
	case codes.NotFound:
		return nil, nil
	default:
		return nil, fmt.Errorf("messaging: read conversation: %w", err)
	}
}

// sendTx is one run of the send transaction body. res.Conv carries the conversation as read (or created) even when the
// body fails, so the replay path can answer without another read.
func (r *FirestoreRepo) sendTx(ctx context.Context, tx *firestore.Transaction, p SendParams) (SendResult, error) {
	conv, err := r.txConversation(ctx, tx, p.ConvID)
	if err != nil {
		return SendResult{}, err
	}

	res := SendResult{}
	if conv != nil {
		res.Conv = *conv
		// Not a participant, or a participant of a conversation whose peer is gone: refused before the graph read.
		if !conv.hasParticipant(p.UID) || len(conv.Gone) > 0 {
			_, derr := decideSend(conv, p.UID, false, p.MaxUnanswered, p.control())
			return res, derr
		}
	}

	// The recipient.s graph, fresh and serialised with their Block, Mute, Follow and Unfollow (A8). A block is
	// checked before decideSend, so no cap (request limit, new-conversation quota) can reveal it.
	if p.RecipientGraphInTx == nil {
		return res, errors.New("messaging: send has no recipient graph reader")
	}
	theirs, gerr := p.RecipientGraphInTx(ctx, tx)
	if gerr != nil {
		return res, fmt.Errorf("messaging: recipient graph: %w", gerr)
	}
	res.Silent, res.Mutual = theirs.Muted[p.UID], p.CallerFollowsPeer && theirs.Following[p.UID]
	if theirs.Blocked[p.UID] {
		return res, errBlocked
	}

	// F9: the recipient's FOLLOWING_ONLY policy, after the block and before every cap so no cap can reveal it.
	if dmPolicyRefuses(conv, p.UID, p.RecipientFollowingOnly, theirs.Following[p.UID]) {
		return res, errDMPolicy
	}

	dec, derr := decideSend(conv, p.UID, res.Mutual, p.MaxUnanswered, p.control())
	if errors.Is(derr, ErrRequestLimit) {
		// The refused send may be the replay of the last allowed message of this key: answer it as a replay.
		return r.replayOrRefuse(ctx, tx, p, res, derr)
	}
	if derr != nil {
		return res, derr
	}
	// The encryption rule (ENCRYPTION_REQUIRED, VALIDATION ciphertext, STALE_EPOCH) against the conversation this
	// transaction read, after every existing refusal and before any write. A refused send may be the replay of a message
	// stored under this key (the epoch moved on since, or the conversation became encrypted): it is answered as a replay,
	// with another request as a reused key, through the same 1-read lookup as the request cap. A new conversation is gated
	// below, after its recipient and quota checks.
	if conv != nil {
		if gerr := encGate(conv, p.Enc); gerr != nil {
			return r.replayOrRefuse(ctx, tx, p, res, gerr)
		}
	}
	// FEATURE_E2EE_REQUIRED (requiredGate): a plaintext send while the policy applies, at the same point, before the new
	// conversation's reads. A refused send into an existing conversation may be the replay of a plaintext message stored
	// under this key before the flag was switched on: answered as a replay through the same lookup. No conversation means
	// no stored message to replay.
	if gerr := requiredGate(p.EncryptionRequired, p.Enc); gerr != nil {
		if conv != nil {
			return r.replayOrRefuse(ctx, tx, p, res, gerr)
		}
		return res, gerr
	}

	var qrec quota.Record
	if dec.CreateConv {
		// A new conversation: the recipient.s users doc through the transaction (the purge race, D8; a DeleteAccount or
		// suspension committing meanwhile conflicts with this send), then today.s new-conversation quota.
		if p.RecipientInTx == nil {
			return res, errors.New("messaging: new conversation has no recipient reader")
		}
		if ferr := checkRecipient(p.RecipientInTx(ctx, tx)); ferr != nil {
			return res, ferr
		}
		if qrec, err = r.quotas.Get(ctx, tx, p.UID); err != nil {
			return res, fmt.Errorf("messaging: quota lookup: %w", err)
		}
	}

	// mls_init: the earlier welcome of each addressed device, the last reads before any write (at most MaxWelcomeDevices
	// queries). Only with a good device verdict: an existing conversation reaches here only past encGate (verdict good,
	// not yet MLS); a new one with a bad verdict is refused below, after its quota check, and needs no reads for it.
	// Then the (1, 0) record (1 read): only a leftover of an earlier conversation with this id can be there (putInit).
	starting := p.Enc != nil && p.Enc.Init != nil
	var earlier []*firestore.DocumentRef
	var leftover time.Time
	if starting && p.Enc.Init.DevicesOK {
		if earlier, err = r.earlierWelcomes(tx, p.ConvID, p.Enc.Init.Targets); err != nil {
			return res, err
		}
		if leftover, err = r.initLeftover(tx, p.ConvID); err != nil {
			return res, err
		}
	}

	// The stamp of the message and of both entries: the handler's clock, but strictly after either participant's
	// clearedAt as this transaction read it (0 extra reads). A DeleteConversation that committed between the handler's
	// clock read and this attempt would otherwise leave the recreated entry with a preview and an unread count but an
	// empty thread (ListMessages hides createdAt <= clearedAt). It also holds whatever the clock skew between instances.
	now := stampAfterClear(wireTime(p.Now), conv)
	b := store.NewFirestoreTxBatch(tx)
	// Only an encrypted message carries the encrypted fields: on a plaintext message they stay zero and omitempty leaves them out.
	msg := newMsgDoc(p, now)
	// A plaintext message sent under the conversation's disappearing timer carries its expiry (message controls).
	applyDisappear(&msg, conv)
	b.Create(r.msgRef(p.ConvID, p.MsgID), msg)

	switch {
	case dec.CreateConv:
		doc := ConvDoc{
			Kind: kindDirect, Participants: sortedPair(p.UID, p.PeerUID), State: dec.State,
			CreatedAt: now, UpdatedAt: now,
		}
		if dec.State == stateRequest {
			doc.RequestFrom, doc.RequestTo, doc.RequestCount = p.UID, p.PeerUID, 1
		}
		if starting {
			startEncryption(&doc)
		}
		b.Create(r.convRef(p.ConvID), doc)
		if qerr := quota.CheckAndReserve(b, r.quotas.Ref(p.UID), qrec, quota.DMNew, p.DMNewLimit); qerr != nil {
			return res, ErrDMNewDaily
		}
		// After the recipient and quota refusals: an encrypted request cannot open a conversation without mls_init
		// (VALIDATION ciphertext), and an mls_init's welcome-device verdict is answered here (VALIDATION
		// welcome_device_ids). Returning aborts the transaction, so the buffered writes above are never committed.
		if gerr := encGate(nil, p.Enc); gerr != nil {
			return res, gerr
		}
		res.Conv, res.Created = doc, true
	default:
		// An existing conversation gets at most ONE update: the request counter or the accepting reply's state (both as
		// before) and, for an mls_init (the upgrade of a NONE conversation), the encryption fields.
		var ups []firestore.Update
		updatedAt := now
		switch {
		case dec.IncRequest:
			ups = append(ups, firestore.Update{Path: "requestCount", Value: firestore.Increment(1)})
			res.Conv.RequestCount++
		case dec.AcceptNow:
			ups = append(ups, firestore.Update{Path: "state", Value: stateAccepted})
			res.Conv.State, res.AcceptedByReply = stateAccepted, true
		}
		if starting {
			// Strictly after the updatedAt this transaction read, whichever arm above ran (commitStamp): an equal stamp would
			// let the instance cache keep the NONE copy for up to 60 s (putConv keeps a copy unless the newcomer is newer).
			updatedAt = commitStamp(now, conv.UpdatedAt)
			ups = append(ups, initUpdates()...)
			startEncryption(&res.Conv)
			res.Conv.UpdatedAt = updatedAt
		}
		if len(ups) > 0 {
			b.Update(r.convRef(p.ConvID), append(ups, firestore.Update{Path: "updatedAt", Value: updatedAt}))
		}
	}
	if starting {
		r.putInit(b, p, earlier, leftover, now)
	}
	res.RecipientInRequests = dec.RecipientInRequests

	// Control messages (delete, receipt, ttl update, edit, reaction) do not
	// overwrite inbox previews or increment unread counters on existing conversations.
	if p.Enc != nil && p.Enc.ControlMessage && !res.Created {
		if berr := b.Err(); berr != nil {
			return res, berr
		}
		res.Msg = msg
		return res, nil
	}

	// An encrypted message has no text, so its snippet is empty; the preview says encrypted instead.
	snippet, encrypted := snippetOf(p.Text), p.Enc != nil
	// The sender's own entry: always dmInbox (the requester sees the conversation in the Inbox, as on X). unreadCount is
	// not touched; createdAt is set when this send created the conversation.
	own := map[string]any{
		"peerId": p.PeerUID, "peer": p.Peer.fields(), "lastMessageAt": now, "changedAt": now, "silent": p.CallerSilent,
		"last": LastDoc{MessageID: p.MsgID, FromSelf: true, Snippet: snippet, State: msgVisible, SharedPost: p.SharedPostID != "", Encrypted: encrypted, ExpiresAt: expiresAtPtr(msg.ExpiresAt)}.fields(),
	}
	// The recipient's entry: dmRequests while the request is unaccepted, else dmInbox.
	other := map[string]any{
		"peerId": p.UID, "peer": p.Caller.fields(), "lastMessageAt": now, "changedAt": now, "silent": res.Silent,
		"last": LastDoc{MessageID: p.MsgID, FromSelf: false, Snippet: snippet, State: msgVisible, SharedPost: p.SharedPostID != "", Encrypted: encrypted, ExpiresAt: expiresAtPtr(msg.ExpiresAt)}.fields(),
	}
	if !res.Silent {
		other["unreadCount"] = firestore.Increment(1)
	}
	// requestPending : true on the requester's own entry while the conversation is
	// REQUEST after this send, else deleted in the same MergeAll map. The peer's entry always deletes it, so the reply that
	// accepts a request clears the requester's flag in the write it already makes.
	if dec.State == stateRequest {
		own["requestPending"] = true
	} else {
		own["requestPending"] = firestore.Delete
	}
	other["requestPending"] = firestore.Delete
	// A new message brings the chat back from the archive (UpdateChatSettings): always for its sender, for the recipient
	// unless they muted it or its sender.
	own["archivedAt"] = firestore.Delete
	res.Muted = conv != nil && conv.MutedUntil[p.PeerUID].After(now)
	if !res.Silent && !res.Muted {
		other["archivedAt"] = firestore.Delete
	}
	if res.Created {
		own["createdAt"], other["createdAt"] = now, now
	}
	b.Set(r.inboxRef(p.UID, p.ConvID), own, firestore.MergeAll)
	otherRef := r.inboxRef(p.PeerUID, p.ConvID)
	if dec.RecipientInRequests {
		otherRef = r.requestsRef(p.PeerUID, p.ConvID)
	}
	b.Set(otherRef, other, firestore.MergeAll)
	if dec.AcceptNow {
		b.Delete(r.requestsRef(p.UID, p.ConvID))
	}
	if berr := b.Err(); berr != nil {
		return res, berr
	}
	res.Msg = msg
	return res, nil
}

// replayOrRefuse answers a send the unanswered-request cap or the encryption rule (encGate) of an existing conversation
// would refuse: when the message of this key already exists
// with the same digest it is a replay (returned as a successful, write-free result), with another digest ErrKeyReused,
// otherwise the original refusal. 1 extra read, only on this path.
func (r *FirestoreRepo) replayOrRefuse(ctx context.Context, tx *firestore.Transaction, p SendParams, res SendResult, refusal error) (SendResult, error) {
	snap, err := tx.Get(r.msgRef(p.ConvID, p.MsgID))
	switch status.Code(err) {
	case codes.OK:
		var stored MsgDoc
		if derr := snap.DataTo(&stored); derr != nil {
			return res, fmt.Errorf("messaging: decode message: %w", derr)
		}
		// A taken-down message replays as REMOVED, a purged VISIBLE one (textRemoved, digest cleared) as stored with
		// text_removed; a purged message the eraser tombstoned since (DELETED_ACCOUNT) is not a replay.
		if stored.State != msgRemoved && (!stored.TextRemoved || stored.State != msgVisible) && stored.RequestHash != p.RequestHash {
			return res, ErrKeyReused
		}
		res.Replay, res.Msg = true, stored
		return res, nil
	case codes.NotFound:
		return res, refusal
	default:
		return res, fmt.Errorf("messaging: read message: %w", err)
	}
}

func sortedPair(a, b string) []string {
	if b < a {
		a, b = b, a
	}
	return []string{a, b}
}

// requestCountCap bounds CountRequests (the query-limit rule: every query has a Limit, aggregations included). The client shows "999+".
const requestCountCap = 1000

// ListEntries implements Repo: `users/{uid}/{folder}` ordered `lastMessageAt DESC, __name__ DESC` (a since refresh:
// `changedAt DESC, __name__ DESC`; automatic single-field indexes, no composite), Limit q.Limit. folder is
// dmInboxCollection or dmRequestsCollection: the caller picks it from an enum, never from request text.
func (r *FirestoreRepo) ListEntries(ctx context.Context, uid, folder string, q ListQuery) ([]EntryRow, error) {
	col := r.client.Collection(usersCollection).Doc(uid).Collection(folder)
	// First and older pages follow the inbox order (lastMessageAt). A since refresh follows changedAt instead: a takedown or an
	// erasure changes an entry without moving lastMessageAt, and only the change stamp can surface it. An entry without
	// changedAt (written before it existed) never matches the since query.
	field := "lastMessageAt"
	switch {
	case q.Archived:
		field = "archivedAt"
	case q.After != nil:
		field = "changedAt"
	}
	query := col.OrderBy(field, firestore.Desc).OrderBy(firestore.DocumentID, firestore.Desc)
	if q.Before != nil {
		query = query.StartAfter(q.Before.CreatedAt, col.Doc(q.Before.DocID))
	}
	if q.After != nil {
		query = query.EndBefore(q.After.CreatedAt, col.Doc(q.After.DocID))
	}
	return entryRows(ctx, query.Limit(q.Limit), folder)
}

// entryRows reads the entries of a query on one person's folder.
func entryRows(ctx context.Context, q firestore.Query, what string) ([]EntryRow, error) {
	docs, err := q.Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("messaging: list %s: %w", what, err)
	}
	out := make([]EntryRow, 0, len(docs))
	for _, d := range docs {
		var e EntryDoc
		if err := d.DataTo(&e); err != nil {
			return nil, fmt.Errorf("messaging: decode entry: %w", err)
		}
		out = append(out, EntryRow{ID: d.Ref.ID, EntryDoc: e})
	}
	return out, nil
}

// CountRequests implements Repo: count() on users/{uid}/dmRequests, Limit requestCountCap.
func (r *FirestoreRepo) CountRequests(ctx context.Context, uid string) (int64, error) {
	q := r.client.Collection(usersCollection).Doc(uid).Collection(dmRequestsCollection).Limit(requestCountCap)
	return countOf(ctx, q, "requests")
}

// unreadConversationsCap bounds CountUnreadConversations: the count is never above 100 and the client shows
// "99+".
const unreadConversationsCap = 100

// CountUnreadConversations implements Repo: count() of users/{uid}/dmInbox where unreadCount > 0, Limit
// unreadConversationsCap, on the automatic single-field index. Requests (dmRequests) never count.
func (r *FirestoreRepo) CountUnreadConversations(ctx context.Context, uid string) (int64, error) {
	q := r.client.Collection(usersCollection).Doc(uid).Collection(dmInboxCollection).
		Where("unreadCount", ">", 0).Limit(unreadConversationsCap)
	return countOf(ctx, q, "unread conversations")
}

// ListMessages implements Repo: conversations/{id}/messages ordered `createdAt DESC, __name__ DESC` (automatic
// single-field index, no composite), Limit q.Limit, and `createdAt > ClearedAt` when the caller cleared the thread (a
// range on the ordered field, the same index).
func (r *FirestoreRepo) ListMessages(ctx context.Context, convID string, q MessageQuery) ([]MessageRow, error) {
	col := r.convRef(convID).Collection(messagesCollection)
	query := col.Query
	if !q.ClearedAt.IsZero() {
		query = query.Where("createdAt", ">", q.ClearedAt)
	}
	query = query.OrderBy("createdAt", firestore.Desc).OrderBy(firestore.DocumentID, firestore.Desc)
	if q.Before != nil {
		query = query.StartAfter(q.Before.CreatedAt, col.Doc(q.Before.DocID))
	}
	if q.After != nil {
		query = query.EndBefore(q.After.CreatedAt, col.Doc(q.After.DocID))
	}
	docs, err := query.Limit(q.Limit).Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("messaging: list messages: %w", err)
	}
	out := make([]MessageRow, 0, len(docs))
	for _, d := range docs {
		var m MsgDoc
		if err := d.DataTo(&m); err != nil {
			return nil, fmt.Errorf("messaging: decode message: %w", err)
		}
		out = append(out, MessageRow{ID: d.Ref.ID, MsgDoc: m})
	}
	return out, nil
}

// MarkRead implements Repo: a field-level Update (never Set) of the caller's own entry; Update carries the Exists precondition by
// definition, so a missing entry (unknown id, non-participant, deleted for the caller) is NotFound and writes nothing. dmInbox is tried
// first, then dmRequests: an entry lives in exactly one of them. It reads nothing, and a NotFound attempt writes nothing.
func (r *FirestoreRepo) MarkRead(ctx context.Context, uid, convID string, at time.Time, receipt bool) (bool, error) {
	updates := []firestore.Update{{Path: "unreadCount", Value: 0}, {Path: "lastReadAt", Value: wireTime(at)}}
	if receipt {
		updates = append(updates, firestore.Update{Path: "readReceiptAt", Value: wireTime(at)})
	}
	for _, ref := range []*firestore.DocumentRef{r.inboxRef(uid, convID), r.requestsRef(uid, convID)} {
		_, err := ref.Update(ctx, updates) // Update itself requires the document to exist (an explicit Exists precondition is refused by the SDK)
		switch status.Code(err) {
		case codes.OK:
			return true, nil
		case codes.NotFound:
		default:
			return false, fmt.Errorf("messaging: mark read: %w", err)
		}
	}
	return false, nil
}

// txRunner is the transaction runner of the send, accept, delete and commit transactions: the client itself, or in a test with the
// commitThenFail seam the client followed by an error after a successful commit.
func (r *FirestoreRepo) txRunner() store.TxnRunner {
	if r.hooks == nil || r.hooks.commitThenFail == nil {
		return r.client
	}
	return commitThenFailRunner{client: r.client, fail: r.hooks.commitThenFail}
}

type commitThenFailRunner struct {
	client *firestore.Client
	fail   func() error
}

func (c commitThenFailRunner) RunTransaction(ctx context.Context, f func(context.Context, *firestore.Transaction) error, opts ...firestore.TransactionOption) error {
	if err := c.client.RunTransaction(ctx, f, opts...); err != nil {
		return err
	}
	return c.fail()
}
