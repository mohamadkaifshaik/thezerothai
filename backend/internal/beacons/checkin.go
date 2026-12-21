package beacons

import (
	"context"
	"encoding/json"
	"errors"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	rpcCheckIn  = "CheckInBeacon"
	CheckInKind = "beacon_checkin"
)

var (
	errOutsideWindow = errors.New("beacons: outside check-in window")
	errStaleRevision = errors.New("beacons: stale edit revision")
)

type checkInWork struct {
	ID string
	At time.Time
}

// CheckIn serializes against leave, removal, reschedule and cancellation. A second key
// for the same attendance returns the original timestamp without staging another award.
func (r *FirestoreRepo) CheckIn(ctx context.Context, p StateParams, ob CancelOutbox) (time.Time, error) {
	if err := r.ready(); err != nil {
		return time.Time{}, err
	}
	var at time.Time
	attempts, err := r.run(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		rec, found, err := r.lookup(ctx, tx, p.IdemKey, p.RequestHash)
		if err != nil {
			return err
		}
		if found {
			at, err = time.Parse(time.RFC3339Nano, rec.Result["at"])
			return err
		}
		d, err := r.getBeacon(ctx, tx, p.BeaconID)
		if err != nil {
			return err
		}
		if d.Hidden {
			return ErrNotFound
		}
		if d.Status == string(StatusCancelled) {
			return ErrCancelled
		}
		pd, ok, err := r.getParticipantTx(ctx, tx, p.BeaconID, p.UID)
		if err != nil {
			return err
		}
		if !ok || pd.State != PStateAccepted || p.UID == d.OrganiserID {
			return ErrNotParticipant
		}
		if p.precheck != nil {
			if err := p.precheck(ctx, tx, d.CommunityID, d.OrganiserID, p.UID); err != nil {
				return err
			}
		}
		at = pd.CheckedInAt.UTC()
		b := store.NewFirestoreTxBatch(tx)
		if at.IsZero() {
			if p.Now.Before(d.StartAt.Add(-15*time.Minute)) || p.Now.After(d.EndAt.Add(time.Hour)) {
				return errOutsideWindow
			}
			at = p.Now.UTC().Truncate(time.Microsecond)
			b.Update(r.participantRef(p.BeaconID, p.UID), []firestore.Update{{Path: "checkedInAt", Value: at}})
			if ob != nil {
				data, err := json.Marshal(checkInWork{p.BeaconID, at})
				if err != nil {
					return err
				}
				if err := ob.Stage(b, outbox.Entry{Kind: CheckInKind, Key: idempotency.Key(p.UID, rpcCheckIn, p.BeaconID), UID: p.UID, Payload: data}); err != nil {
					return err
				}
			}
		}
		r.putIdemResult(b, p.Now, p.UID, p.IdemKey, rpcCheckIn, p.RequestHash, map[string]string{"id": p.BeaconID, "at": at.Format(time.RFC3339Nano)})
		return b.Err()
	})
	store.NoteTxnAttempts(ctx, "beacons_txn_contention", attempts)
	if err != nil {
		return time.Time{}, err
	}
	return at, nil
}

// Reload the owner on delivery. Deleted, hidden and cancelled plans earn nothing.
func NewCheckInHandler(repo Repo, award func(context.Context, string, string, string, time.Time) error) outbox.Handler {
	return func(ctx context.Context, item outbox.Item) error {
		var w checkInWork
		if err := json.Unmarshal(item.Payload, &w); err != nil {
			return err
		}
		if validateBeaconID(w.ID) != nil || w.At.IsZero() || item.UID == "" {
			return errors.New("invalid check-in work")
		}
		rows, err := repo.GetBeacons(ctx, []string{w.ID})
		if err != nil {
			return err
		}
		b, ok := rows[w.ID]
		if !ok || b.Hidden || b.Status == StatusCancelled {
			return nil
		}
		return award(ctx, b.OrganiserID, item.UID, w.ID, w.At)
	}
}
