package communities

import (
	"context"
	"errors"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// MemberInTx reads the member doc inside the caller's transaction: never cached, so a
// ban made on another instance a second ago is seen. A missing doc (or one with another state) is MemberNone with a nil error: the
// NotFound of tx.Get must never leave this method, because CreatePost reads a NotFound from its own transaction as a vanished parent.
// It implements TxMemberReader for PostGate.
func (r *FirestoreRepo) MemberInTx(ctx context.Context, tx *firestore.Transaction, communityID, uid string) (MemberState, error) {
	st, _, err := r.MemberSinceInTx(ctx, tx, communityID, uid)
	return st, err
}

// MemberSinceInTx is MemberInTx with the join time of a JOINED doc (zero when absent): the post approval's new-member rule.
func (r *FirestoreRepo) MemberSinceInTx(ctx context.Context, tx *firestore.Transaction, communityID, uid string) (MemberState, time.Time, error) {
	if r == nil || r.client == nil {
		return MemberNone, time.Time{}, errors.New("communities: repo has no firestore client")
	}
	snap, err := tx.Get(r.memberRef(communityID, uid))
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return MemberNone, time.Time{}, nil
		}
		return MemberNone, time.Time{}, logger.RedactErr(fmt.Errorf("communities: get member in tx: %w", err), communityID, uid)
	}
	var d memberDoc
	if err := snap.DataTo(&d); err != nil {
		return MemberNone, time.Time{}, logger.RedactErr(fmt.Errorf("communities: decode member: %w", err), communityID, uid)
	}
	switch MemberState(d.State) {
	case MemberJoined:
		var at time.Time
		if d.JoinedAt != nil {
			at = *d.JoinedAt
		}
		return MemberJoined, at, nil
	case MemberBanned:
		return MemberBanned, time.Time{}, nil
	}
	return MemberNone, time.Time{}, nil
}
