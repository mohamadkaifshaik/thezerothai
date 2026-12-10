package messaging

// repo_message_controls.go stores the message controls of plaintext conversations: EditMessage and SetMessageTimer (the
// proto comments of both RPCs). The decisions are pure functions (decideEdit, decideTimer) shared with the unit tests'
// fake, so the order of answers is tested once and holds for both.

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

// EditWindow is MESSAGES_EDIT_WINDOW: a plaintext message can be edited for 15 minutes after it was sent.
const EditWindow = 15 * time.Minute

// limitEditWindow is the LIMIT_REACHED metadata["limit"] of an edit the window (or the message's state) refuses.
const limitEditWindow = "edit_window"

// errEditWindow is an edit of a message that can no longer be edited: older than EditWindow, not VISIBLE, purged or
// disappeared. The wire answer is LIMIT_REACHED "edit_window".
var errEditWindow = errors.New("messaging: message can no longer be edited")

// Allowed disappearing timers (SetMessageTimer ttl_seconds): off, 24 hours, 7 days, 90 days.
var allowedMessageTTLs = map[int64]bool{0: true, 86400: true, 604800: true, 7776000: true}

// EditParams are the inputs to Repo.EditMessage. Text is already normalised (the post grammar).
type EditParams struct {
	UID, ConvID, MsgID, Text string
	Now                      time.Time
}

// EditResult is the outcome of Repo.EditMessage: the conversation and the message as stored after the call; Changed is
// false when the text was already the same (nothing written).
type EditResult struct {
	Conv    ConvDoc
	Msg     MsgDoc
	Changed bool
}

// TimerParams are the inputs to Repo.SetMessageTimer; TTL is one of allowedMessageTTLs.
type TimerParams struct {
	UID, ConvID string
	TTL         int64
	Now         time.Time
}

// TimerResult is the outcome of Repo.SetMessageTimer; Changed is false when the timer already had that value.
type TimerResult struct {
	Conv    ConvDoc
	Changed bool
}

// decideEdit is EditMessage's order of answers once the conversation and the message are read (found = the message
// exists): NOT_FOUND for a non-participant, a missing message or one the caller did not send; CANNOT_MESSAGE when the peer
// is gone; ENCRYPTION_REQUIRED for an encrypted message or conversation; errEditWindow for a message that is not VISIBLE,
// purged, disappeared or older than EditWindow. changed is false for the same text (a success that writes nothing).
func decideEdit(conv ConvDoc, msg MsgDoc, found bool, uid, text string, now time.Time) (changed bool, err error) {
	switch {
	case peerOf(conv.Participants, uid) == "":
		return false, ErrNotFound
	case !found || msg.SenderID != uid:
		return false, ErrNotFound
	case len(conv.Gone) > 0:
		return false, ErrCannotMessage
	case conv.encrypted() || msg.MlsGen >= 1:
		return false, ErrEncryptionRequired
	case msg.State != msgVisible || msg.TextRemoved || msg.disappearedAt(now) || now.Sub(msg.CreatedAt) > EditWindow:
		return false, errEditWindow
	}
	return msg.Text != text, nil
}

// decideTimer is SetMessageTimer's order of answers once the conversation is read: NOT_FOUND for a non-participant,
// CANNOT_MESSAGE when the peer is gone, ENCRYPTION_REQUIRED for an encrypted conversation. changed is false when the
// timer already has the value.
func decideTimer(conv ConvDoc, uid string, ttl int64) (changed bool, err error) {
	switch {
	case peerOf(conv.Participants, uid) == "":
		return false, ErrNotFound
	case len(conv.Gone) > 0:
		return false, ErrCannotMessage
	case conv.encrypted():
		return false, ErrEncryptionRequired
	}
	return conv.MsgTTL != ttl, nil
}

// EditMessage implements Repo.EditMessage: one transaction. Reads: the conversation (1), the message (1) and, for a
// change, the entry of each participant (at most 2) to find the previews that show this message. Writes (a change only):
// the message (text, editedAt), the conversation (rev + 1, updatedAt strictly after the one read) and each such preview
// (snippet, changedAt): at most 4. requestHash is kept, so a retried SendMessage of the original still replays.
func (r *FirestoreRepo) EditMessage(ctx context.Context, p EditParams) (EditResult, error) {
	var out EditResult
	cfg := store.TxnRetry{Timeout: txTimeout, MaxRuns: maxTxRuns, Backoff: txBackoff}
	attempts, err := store.RunTransactionRetry(ctx, r.client, cfg,
		func(ctx context.Context, tx *firestore.Transaction) error {
			out = EditResult{}
			conv, csnap, err := r.txConvSnap(tx, p.ConvID)
			if err != nil {
				return err
			}
			var msg MsgDoc
			msnap, err := tx.Get(r.msgRef(p.ConvID, p.MsgID))
			found := err == nil
			switch {
			case status.Code(err) == codes.NotFound:
			case err != nil:
				return fmt.Errorf("messaging: read message: %w", err)
			default:
				if derr := msnap.DataTo(&msg); derr != nil {
					return fmt.Errorf("messaging: decode message: %w", derr)
				}
			}
			changed, derr := decideEdit(conv, msg, found, p.UID, p.Text, p.Now)
			if derr != nil {
				return derr
			}
			out.Conv, out.Msg = conv, msg
			if !changed {
				return nil
			}
			previews, perr := r.txPreviewsOf(tx, conv, p.ConvID, p.MsgID)
			if perr != nil {
				return perr
			}
			editedAt := wireTime(p.Now)
			nextUpdated := commitStamp(wireTime(csnap.ReadTime), conv.UpdatedAt)
			b := store.NewFirestoreTxBatch(tx)
			b.Update(r.msgRef(p.ConvID, p.MsgID), []firestore.Update{
				{Path: "text", Value: p.Text},
				{Path: "editedAt", Value: editedAt},
			})
			b.Update(r.convRef(p.ConvID), []firestore.Update{
				{Path: "rev", Value: firestore.Increment(1)},
				{Path: "updatedAt", Value: nextUpdated},
			})
			for _, ref := range previews {
				b.Update(ref, []firestore.Update{
					{Path: "last.snippet", Value: snippetOf(p.Text)},
					{Path: "changedAt", Value: firestore.ServerTimestamp},
				})
			}
			if berr := b.Err(); berr != nil {
				return berr
			}
			msg.Text, msg.EditedAt = p.Text, editedAt
			conv.Rev++
			conv.UpdatedAt = nextUpdated
			out = EditResult{Conv: conv, Msg: msg, Changed: true}
			return nil
		})
	store.NoteTxnAttempts(ctx, "messaging_txn_contention", attempts)
	if err != nil {
		if sentinel := controlSentinel(err); sentinel != nil {
			return EditResult{}, sentinel
		}
		return EditResult{}, redactErr(fmt.Errorf("messaging: edit message: %w", err), p.ConvID, p.MsgID)
	}
	return out, nil
}

// SetMessageTimer implements Repo.SetMessageTimer: one transaction. Reads the conversation (1); writes it (a change only:
// msgTtl, or its delete for 0, msgTtlBy and updatedAt strictly after the one read): at most 1.
func (r *FirestoreRepo) SetMessageTimer(ctx context.Context, p TimerParams) (TimerResult, error) {
	var out TimerResult
	cfg := store.TxnRetry{Timeout: txTimeout, MaxRuns: maxTxRuns, Backoff: txBackoff}
	attempts, err := store.RunTransactionRetry(ctx, r.client, cfg,
		func(ctx context.Context, tx *firestore.Transaction) error {
			out = TimerResult{}
			conv, csnap, err := r.txConvSnap(tx, p.ConvID)
			if err != nil {
				return err
			}
			changed, derr := decideTimer(conv, p.UID, p.TTL)
			if derr != nil {
				return derr
			}
			out.Conv = conv
			if !changed {
				return nil
			}
			var ttl any = p.TTL
			if p.TTL == 0 {
				ttl = firestore.Delete
			}
			nextUpdated := commitStamp(wireTime(csnap.ReadTime), conv.UpdatedAt)
			if uerr := tx.Update(r.convRef(p.ConvID), []firestore.Update{
				{Path: "msgTtl", Value: ttl},
				{Path: "msgTtlBy", Value: p.UID},
				{Path: "updatedAt", Value: nextUpdated},
			}); uerr != nil {
				return uerr
			}
			conv.MsgTTL, conv.MsgTTLBy, conv.UpdatedAt = p.TTL, p.UID, nextUpdated
			out = TimerResult{Conv: conv, Changed: true}
			return nil
		})
	store.NoteTxnAttempts(ctx, "messaging_txn_contention", attempts)
	if err != nil {
		if sentinel := controlSentinel(err); sentinel != nil {
			return TimerResult{}, sentinel
		}
		return TimerResult{}, redactErr(fmt.Errorf("messaging: set message timer: %w", err), p.ConvID)
	}
	return out, nil
}

// controlSentinel is the decision sentinel an error from a message-control transaction carries, nil for any other error.
func controlSentinel(err error) error {
	for _, s := range []error{ErrNotFound, ErrCannotMessage, ErrEncryptionRequired, errEditWindow} {
		if errors.Is(err, s) {
			return s
		}
	}
	return nil
}

// txConvSnap reads and decodes the conversation inside tx; a missing one is ErrNotFound.
func (r *FirestoreRepo) txConvSnap(tx *firestore.Transaction, convID string) (ConvDoc, *firestore.DocumentSnapshot, error) {
	var conv ConvDoc
	snap, err := tx.Get(r.convRef(convID))
	if status.Code(err) == codes.NotFound {
		return conv, nil, ErrNotFound
	}
	if err != nil {
		return conv, nil, fmt.Errorf("messaging: read conversation: %w", err)
	}
	if derr := snap.DataTo(&conv); derr != nil {
		return conv, nil, fmt.Errorf("messaging: decode conversation: %w", derr)
	}
	return conv, snap, nil
}

// txPreviewsOf reads the entry of each live participant (in its folder) and answers the references of those whose last
// message is msgID. A missing entry (delete-for-me) is skipped.
func (r *FirestoreRepo) txPreviewsOf(tx *firestore.Transaction, conv ConvDoc, convID, msgID string) ([]*firestore.DocumentRef, error) {
	var out []*firestore.DocumentRef
	for _, uid := range conv.Participants {
		if uid == DeletedUID {
			continue
		}
		ref := r.entryRef(uid, convID, entryFolder(conv, uid))
		snap, err := tx.Get(ref)
		if status.Code(err) == codes.NotFound {
			continue
		}
		if err != nil {
			return nil, fmt.Errorf("messaging: read entry: %w", err)
		}
		var e EntryDoc
		if derr := snap.DataTo(&e); derr != nil {
			return nil, fmt.Errorf("messaging: decode entry: %w", derr)
		}
		if e.Last.MessageID == msgID {
			out = append(out, ref)
		}
	}
	return out, nil
}
