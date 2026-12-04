package identity

import (
	"context"
	"fmt"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// brandVerifiedField is users/{uid}.verified: the team-verified brand tick (the teal tick), written only here, for
// `opsctl identity brand-verify|brand-unverify`.
const brandVerifiedField = "verified"

// SetBrandVerified sets users/{uid}.verified to verified in one transaction: the read and, only when the value changes, a
// field-level Update of that one field (never a Set or merge, so billing's plusUntil and every other field stay as they
// are, and a missing document is never created). changed=false, nothing written, when the field already has the value.
// ErrNotFound when the document is absent; ErrStatusConflict when verified is true and the account is not ACTIVE (a
// suspended or deleting account is never verified; clearing the flag is allowed in any status). API instances serve the
// old tick from their cache for up to 60 s.
func (r *FirestoreRepo) SetBrandVerified(ctx context.Context, uid string, verified bool) (changed bool, err error) {
	_, err = store.RunTransaction(ctx, r.client, func(ctx context.Context, tx *firestore.Transaction) error {
		changed = false
		snap, err := tx.Get(r.userRef(uid))
		if err != nil {
			if status.Code(err) == codes.NotFound {
				return ErrNotFound
			}
			return fmt.Errorf("identity: get user for brand verification: %w", err)
		}
		var d userDoc
		if err := snap.DataTo(&d); err != nil {
			return fmt.Errorf("identity: decode user for brand verification: %w", err)
		}
		if verified && statusFromString(d.Status) != AccountStatusActive {
			return ErrStatusConflict
		}
		if d.Verified == verified {
			return nil
		}
		b := store.NewFirestoreTxBatch(tx)
		b.Update(r.userRef(uid), []firestore.Update{{Path: brandVerifiedField, Value: verified}})
		if err := b.Err(); err != nil {
			return err
		}
		changed = true
		return nil
	})
	if err != nil {
		return false, err
	}
	return changed, nil
}
