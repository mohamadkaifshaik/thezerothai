package messaging

import (
	"context"
	"errors"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// removedSnippet is what a taken-down message leaves in a participant's inbox preview (the wire preview carries no
// snippet for a tombstone; the stored value only has to hold none of the removed text).
const removedSnippet = "Message removed"

// The stored message states as TakedownResult reports them, exported so the operator tool compares against the module's own
// values and not against copies of the strings.
const (
	MessageStateVisible        = msgVisible
	MessageStateRemoved        = msgRemoved
	MessageStateDeletedAccount = msgDeletedAccount
)

// TakedownResult is what TakedownMessage did.
type TakedownResult struct {
	// Before and After are the message's stored state (VISIBLE, REMOVED or DELETED_ACCOUNT). After is REMOVED for a message
	// that was VISIBLE; a message that is already REMOVED or DELETED_ACCOUNT stays as it is.
	Before, After string
	// Entries is the number of inbox or request entries whose preview was rewritten (or would be, on a dry run).
	Entries int
	// Wrote is true when anything was written; false on a dry run, on a repeat, and for a DELETED_ACCOUNT tombstone.
	Wrote bool
}

// Moderator is messaging's operator seam: `opsctl messages takedown` takes one message down. The
// FirestoreRepo implements it; it is not part of the Repo the service uses.
type Moderator interface {
	// TakedownMessage tombstones one message. It reads the message, and for a VISIBLE one the conversation and each
	// participant's entry that still exists (at most 2); it writes the message, the conversation (revision) and each entry
	// whose preview is that message (at most 2); a repeat writes nothing. Returns ErrNotFound for a message or conversation that does not exist.
	TakedownMessage(ctx context.Context, convID, msgID string, dryRun bool) (TakedownResult, error)
	// TakedownGroupMessage removes one group text message for everyone (see the method).
	TakedownGroupMessage(ctx context.Context, gid, msgID string, now time.Time, dryRun bool) (GroupTakedownResult, error)
}

var _ Moderator = (*FirestoreRepo)(nil)

// TakedownMessage implements Moderator. One transaction reads everything first, then writes: the message becomes `REMOVED`
// with its text and request digest cleared (field-level Update, never Set, so a message deleted meanwhile is never
// recreated; an encrypted message also loses its ciphertext, commitment and ctExpireAt and gets ctRemoved, keeping its
// pair and mlsKey; its conversation's commit and welcome records are untouched), and every participant's entry whose preview (`last.messageId`) is this message gets its snippet replaced and
// its `last.state` set to REMOVED. lastMessageAt is not touched (the inbox keeps its order). A takedown reaches devices that
// cached the thread or the inbox: the conversation gets `rev` +1 (a ListMessages since token
// issued before it is retired at the next poll, the client cold-opens and drops the cached text) and `updatedAt` strictly
// forward, the message `removedAt`, and each rewritten entry `changedAt` in server time (the next ListConversations since
// refresh returns it). The revision is bumped even when no entry previews the message.
//
// Idempotent: a message that is already REMOVED or DELETED_ACCOUNT is left alone. A participant that is
// the DeletedUID placeholder, or whose entry no longer exists (deleted for themselves), is skipped. The tombstone keeps
// senderId, so the sender's own account deletion later finds the message through `senderId == uid` and keeps the REMOVED
// state (TombstonePage, whose writes carry the document's LastUpdateTime, so a takedown that commits during a page is never
// overwritten). Clearing requestHash means a retry of the same idempotency key can no longer be compared: Send replays the
// REMOVED tombstone for it (no key-reused error, no second message).
//
// dryRun reads exactly the same and writes nothing; it runs as a read-only transaction.
func (r *FirestoreRepo) TakedownMessage(ctx context.Context, convID, msgID string, dryRun bool) (TakedownResult, error) {
	var out TakedownResult
	cfg := store.TxnRetry{Timeout: txTimeout, MaxRuns: maxTxRuns, Backoff: txBackoff}
	if dryRun {
		cfg.Options = []firestore.TransactionOption{firestore.ReadOnly} // reads only: no locks taken, nothing to commit
	}
	attempts, err := store.RunTransactionRetry(ctx, r.client, cfg,
		func(ctx context.Context, tx *firestore.Transaction) error {
			out = TakedownResult{}
			r.hooks.takedownRunStart()

			msnap, err := tx.Get(r.msgRef(convID, msgID))
			if status.Code(err) == codes.NotFound {
				return ErrNotFound
			}
			if err != nil {
				return fmt.Errorf("messaging: read message: %w", err)
			}
			var msg MsgDoc
			if derr := msnap.DataTo(&msg); derr != nil {
				return fmt.Errorf("messaging: decode message: %w", derr)
			}
			out.Before, out.After = msg.State, msg.State
			if msg.State != msgVisible {
				return nil // already REMOVED, or tombstoned by the sender's account deletion: nothing to take down
			}
			out.After = msgRemoved

			csnap, err := tx.Get(r.convRef(convID))
			if status.Code(err) == codes.NotFound {
				return ErrNotFound // a message without its conversation is part of a tree being deleted
			}
			if err != nil {
				return fmt.Errorf("messaging: read conversation: %w", err)
			}
			var conv ConvDoc
			if derr := csnap.DataTo(&conv); derr != nil {
				return fmt.Errorf("messaging: decode conversation: %w", derr)
			}

			// Every read before any write: the participants' entries that still preview this message.
			var previews []*firestore.DocumentRef
			for _, uid := range conv.Participants {
				if uid == DeletedUID {
					continue
				}
				ref := r.entryRef(uid, convID, entryFolder(conv, uid))
				esnap, eerr := tx.Get(ref)
				if status.Code(eerr) == codes.NotFound {
					continue // the participant deleted the conversation for themselves
				}
				if eerr != nil {
					return fmt.Errorf("messaging: read entry: %w", eerr)
				}
				var e EntryDoc
				if derr := esnap.DataTo(&e); derr != nil {
					return fmt.Errorf("messaging: decode entry: %w", derr)
				}
				if e.Last.MessageID == msgID {
					previews = append(previews, ref)
				}
			}
			out.Entries = len(previews)
			if herr := r.hooks.takedownReads(); herr != nil {
				return herr
			}
			if dryRun {
				return nil
			}

			b := store.NewFirestoreTxBatch(tx)
			ups := []firestore.Update{
				{Path: "state", Value: msgRemoved}, {Path: "text", Value: ""}, {Path: "requestHash", Value: ""},
				{Path: "sharedPostId", Value: firestore.Delete}, // the shared post's id goes with the text
				{Path: "removedAt", Value: firestore.ServerTimestamp},
			}
			if msg.MlsGen >= 1 {
				// An encrypted message's bytes go with it: ciphertext, commitment and ctExpireAt deleted, ctRemoved set; its
				// pair and mlsKey stay (it remains in its epoch's completeness set).
				ups = append(ups, ciphertextRemoval()...)
			}
			b.Update(r.msgRef(convID, msgID), ups)
			// The thread revision: every ListMessages since token issued before this commit is retired at its next poll, even
			// when no inbox preview shows the message (the thread still did). updatedAt moves strictly forward so the instance
			// cache, which never replaces a copy with an older updatedAt (putConv), cannot restore a pre-takedown one. The stamp
			// is the transaction's own read time (Firestore server time), never the operator's laptop clock: updatedAt is the
			// floor of Accept's changedAt, Delete's clearedAt and, through stampAfterClear, of every later send, so a clock
			// that runs ahead would push all of them into the future.
			b.Update(r.convRef(convID), []firestore.Update{
				{Path: "rev", Value: firestore.Increment(1)},
				{Path: "updatedAt", Value: notBefore(wireTime(csnap.ReadTime), conv.UpdatedAt.Add(time.Microsecond))},
			})
			for _, ref := range previews {
				// changedAt in server time (not the operator's clock) puts the entry in every cached device's next since refresh.
				b.Update(ref, []firestore.Update{
					{Path: "last.snippet", Value: removedSnippet}, {Path: "last.state", Value: msgRemoved}, {Path: "last.sharedPost", Value: false},
					{Path: "changedAt", Value: firestore.ServerTimestamp},
				})
			}
			if berr := b.Err(); berr != nil {
				return berr
			}
			out.Wrote = true
			return nil
		})
	store.NoteTxnAttempts(ctx, "messaging_txn_contention", attempts)
	if err != nil {
		if errors.Is(err, ErrNotFound) {
			return TakedownResult{}, ErrNotFound
		}
		return TakedownResult{}, redactErr(fmt.Errorf("messaging: take down message: %w", err), convID, msgID)
	}
	return out, nil
}

// GroupTakedownResult is what TakedownGroupMessage did. Before and After are VISIBLE, UNSENT or REMOVED.
type GroupTakedownResult struct {
	Before, After string
	// Wrote is false on a dry run and when the message was already unsent or removed.
	Wrote bool
}

// Group message states as TakedownGroupMessage reports them.
const (
	groupMsgVisible = "VISIBLE"
	groupMsgUnsent  = "UNSENT"
	groupMsgRemoved = "REMOVED"
)

func groupMsgState(m GroupMsgDoc) string {
	switch {
	case m.Removed:
		return groupMsgRemoved
	case m.Unsent:
		return groupMsgUnsent
	}
	return groupMsgVisible
}

// TakedownGroupMessage removes one group text message for everyone (moderator takedown, opsctl messages takedown-group):
// one transaction that reads the group and the message and, for a visible text message, clears its text, ciphertext and
// report commitment, marks it Unsent and Removed (so clients sync the change and show no content), and rewrites the
// group's preview when it showed this message. A message already unsent or removed writes nothing. A system line is
// ErrNotFound. dryRun reads the same and writes nothing.
func (r *FirestoreRepo) TakedownGroupMessage(ctx context.Context, gid, msgID string, now time.Time, dryRun bool) (GroupTakedownResult, error) {
	var out GroupTakedownResult
	_, _, err := r.UpdateGroupMessage(ctx, gid, msgID, func(g *GroupDoc, gFound bool, m *GroupMsgDoc, mFound bool) (bool, bool, error) {
		if !gFound || !mFound || m.Event != groupEvText {
			return false, false, ErrNotFound
		}
		out = GroupTakedownResult{Before: groupMsgState(*m), After: groupMsgState(*m)}
		if m.Unsent || m.Removed {
			return false, false, nil
		}
		out.After = groupMsgRemoved
		if dryRun {
			return false, false, nil
		}
		m.Text, m.Unsent, m.Removed, m.UpdatedAt, m.Ciphertext, m.Commitment = "", true, true, now.UTC(), nil, nil
		groupChanged := g.Last.MsgID == msgID
		if groupChanged {
			g.Last = lastOf(msgID, *m)
		}
		out.Wrote = true
		return true, groupChanged, nil
	})
	return out, err
}
