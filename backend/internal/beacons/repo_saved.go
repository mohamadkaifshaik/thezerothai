// repo_saved.go is the storage of saved plans: one document per user, users/{uid}/beaconStats/saved, with the end of each
// plan by its id. It holds no copy of a plan, and only its owner ever reads it.
package beacons

import (
	"context"
	"errors"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	rpcSetSaved = "SetBeaconSaved"
	savedDoc    = "saved"

	// savedMax bounds the document and the reads of ListSavedBeacons.
	savedMax = 100
)

// ErrSavedLimit: savedMax plans are saved.
var ErrSavedLimit = errors.New("beacons: saved limit reached")

type savedPlans struct {
	Plans map[string]time.Time `firestore:"plans"`
}

// SavedParams is one SetSaved write. EndAt is the end of the plan being saved.
type SavedParams struct {
	UID, BeaconID, IdemKey, RequestHash string
	Saved                               bool
	EndAt, Now                          time.Time
}

func (r *FirestoreRepo) savedRef(uid string) *firestore.DocumentRef {
	return r.client.Collection(usersCollection).Doc(uid).Collection(statsSubcollection).Doc(savedDoc)
}

func decodeSaved(snap *firestore.DocumentSnapshot, err error) (map[string]time.Time, error) {
	if status.Code(err) == codes.NotFound {
		return map[string]time.Time{}, nil
	}
	if err != nil {
		return nil, fmt.Errorf("beacons: read saved plans: %w", err)
	}
	var d savedPlans
	if err := snap.DataTo(&d); err != nil {
		return nil, fmt.Errorf("beacons: decode saved plans: %w", err)
	}
	if d.Plans == nil {
		d.Plans = map[string]time.Time{}
	}
	return d.Plans, nil
}

// Saved implements Repo.
func (r *FirestoreRepo) Saved(ctx context.Context, uid string) (map[string]time.Time, error) {
	if err := r.readable(); err != nil {
		return nil, err
	}
	plans, err := decodeSaved(r.savedRef(uid).Get(ctx))
	if err != nil {
		return nil, logger.RedactErr(err, uid)
	}
	return plans, nil
}

// SetSaved implements Repo: one transaction. Plans that ended more than ExpireAfterStart ago are deleted by now, so a
// write takes them off; that is also how a full list gets room.
func (r *FirestoreRepo) SetSaved(ctx context.Context, p SavedParams) error {
	if err := r.ready(); err != nil {
		return err
	}
	attempts, err := r.run(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		if _, found, err := r.lookup(ctx, tx, p.IdemKey, p.RequestHash); err != nil || found {
			return err
		}
		plans, err := decodeSaved(tx.Get(r.savedRef(p.UID)))
		if err != nil {
			return logger.RedactErr(err, p.UID)
		}
		b := store.NewFirestoreTxBatch(tx)
		if _, saved := plans[p.BeaconID]; saved != p.Saved {
			delete(plans, p.BeaconID)
			for id, end := range plans {
				if end.Before(p.Now.Add(-ExpireAfterStart)) {
					delete(plans, id)
				}
			}
			if p.Saved {
				if len(plans) >= savedMax {
					return ErrSavedLimit
				}
				plans[p.BeaconID] = p.EndAt.UTC()
			}
			b.Set(r.savedRef(p.UID), savedPlans{Plans: plans})
		}
		r.putIdem(b, p.Now, p.UID, p.IdemKey, rpcSetSaved, p.RequestHash, p.BeaconID)
		return b.Err()
	})
	store.NoteTxnAttempts(ctx, "beacons_txn_contention", attempts)
	return err
}
