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

// TombstoneOwnMessage implements Repo.TombstoneOwnMessage. One transaction verifies
// that the conversation exists, p.UID is a participant, and msg.SenderID == p.UID
// (returning ErrNotFound on any mismatch to avoid leaking message existence). If
// already REMOVED or DELETED_ACCOUNT, returns Already=true without writing.
// Otherwise blanks ciphertext/commitment/text/requestHash, sets state=REMOVED,
// bumps conv.rev, and updates any inbox preview pointing to msgID.
func (r *FirestoreRepo) TombstoneOwnMessage(ctx context.Context, p TombstoneOwnParams) (TombstoneOwnResult, error) {
	var out TombstoneOwnResult
	cfg := store.TxnRetry{Timeout: txTimeout, MaxRuns: maxTxRuns, Backoff: txBackoff}
	attempts, err := store.RunTransactionRetry(ctx, r.client, cfg,
		func(ctx context.Context, tx *firestore.Transaction) error {
			out = TombstoneOwnResult{}

			csnap, err := tx.Get(r.convRef(p.ConvID))
			if status.Code(err) == codes.NotFound {
				return ErrNotFound
			}
			if err != nil {
				return fmt.Errorf("messaging: read conversation: %w", err)
			}
			var conv ConvDoc
			if derr := csnap.DataTo(&conv); derr != nil {
				return fmt.Errorf("messaging: decode conversation: %w", derr)
			}
			if peerOf(conv.Participants, p.UID) == "" {
				return ErrNotFound
			}

			msnap, err := tx.Get(r.msgRef(p.ConvID, p.MsgID))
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
			// Zero-trust author check: only the original sender may tombstone their own message.
			if msg.SenderID != p.UID {
				return ErrNotFound
			}
			out.Conv = conv
			if msg.State != msgVisible {
				out.Already = true
				return nil
			}

			var previews []*firestore.DocumentRef
			for _, uid := range conv.Participants {
				if uid == DeletedUID {
					continue
				}
				ref := r.entryRef(uid, p.ConvID, entryFolder(conv, uid))
				esnap, eerr := tx.Get(ref)
				if status.Code(eerr) == codes.NotFound {
					continue
				}
				if eerr != nil {
					return fmt.Errorf("messaging: read entry: %w", eerr)
				}
				var e EntryDoc
				if derr := esnap.DataTo(&e); derr != nil {
					return fmt.Errorf("messaging: decode entry: %w", derr)
				}
				if e.Last.MessageID == p.MsgID {
					previews = append(previews, ref)
				}
			}

			b := store.NewFirestoreTxBatch(tx)
			ups := []firestore.Update{
				{Path: "state", Value: msgRemoved},
				{Path: "text", Value: ""},
				{Path: "requestHash", Value: ""},
				{Path: "sharedPostId", Value: firestore.Delete},
				{Path: "removedAt", Value: firestore.ServerTimestamp},
				// The sender's own delete (unsend), told apart from a takedown; a disappearing message leaves the sweep.
				{Path: "unsent", Value: true},
				{Path: "disappearDue", Value: firestore.Delete},
			}
			if msg.MlsGen >= 1 {
				ups = append(ups, ciphertextRemoval()...)
			}
			b.Update(r.msgRef(p.ConvID, p.MsgID), ups)

			nextUpdated := notBefore(wireTime(csnap.ReadTime), conv.UpdatedAt.Add(time.Microsecond))
			b.Update(r.convRef(p.ConvID), []firestore.Update{
				{Path: "rev", Value: firestore.Increment(1)},
				{Path: "updatedAt", Value: nextUpdated},
			})
			for _, ref := range previews {
				b.Update(ref, []firestore.Update{
					{Path: "last.snippet", Value: deletedSnippet},
					{Path: "last.state", Value: msgRemoved},
					{Path: "last.sharedPost", Value: false},
					{Path: "changedAt", Value: firestore.ServerTimestamp},
				})
			}
			if berr := b.Err(); berr != nil {
				return berr
			}
			conv.Rev++
			conv.UpdatedAt = nextUpdated
			out.Conv = conv
			return nil
		})
	store.NoteTxnAttempts(ctx, "messaging_txn_contention", attempts)
	if err != nil {
		if errors.Is(err, ErrNotFound) {
			return TombstoneOwnResult{}, ErrNotFound
		}
		return TombstoneOwnResult{}, redactErr(fmt.Errorf("messaging: tombstone own message: %w", err), p.ConvID, p.MsgID)
	}
	return out, nil
}
