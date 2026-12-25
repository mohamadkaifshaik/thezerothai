package notifications

// push_drop.go: the push registrations of the sign-ins an account ends are dropped, so a lost or stolen phone stops
// receiving notifications: every earlier one when the sessions are cut (a REMOTE device removal, removal-server design Q9,
// Plan 6 lane D PR 5; "sign out everywhere else", a password change, a removed sign-in method), one when one session is
// ended. keys and identity call it through keys.PushRegistrations and identity.PushDropper, filled by the composition
// root; neither imports this package.

import (
	"context"
	"errors"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// dropPage is the device page of a drop: well above MaxDevicesPerUser (the cap is kept by every
// registration), so one page is the normal case, and at most 2*dropPage writes per batch.
const dropPage = 50

// errDropRaced reports a drop batch whose preconditions lost a race with a concurrent registration.
var errDropRaced = errors.New("notifications: drop push registrations: a registration changed during the drop")

// The stages a DropError names (keys.PushDropReasoner): fixed words a log line may carry instead of the error text.
const (
	DropStageQuery      = "query"
	DropStageTokenIndex = "token_index"
	DropStageCommit     = "commit"
	DropStageRaced      = "raced"
)

// DropError is a failed drop with the stage it failed at. Its text names no uid, token or device id;
// the cause (a Firestore error, with its gRPC status) stays in the chain.
type DropError struct {
	Stage string
	Err   error
}

func (e *DropError) Error() string {
	return "notifications: drop push registrations: " + e.Stage + ": " + e.Err.Error()
}

func (e *DropError) Unwrap() error { return e.Err }

// PushDropReason implements keys.PushDropReasoner (keys never imports this package; the method is matched by shape).
func (e *DropError) PushDropReason() string { return e.Stage }

// signedInBefore reports whether the device registered from a sign-in before cut. A registration that does not name its
// sign-in (written before that was kept) counts as before: it cannot be told apart from the lost phone's.
func (d deviceDoc) signedInBefore(cut time.Time) bool { return d.SignedInAt.Before(cut) }

// mayBeOf reports whether the device may belong to the sign-in of signedInAt: it names that one, or none, or it names
// another but has not registered since that one began. The last is a phone that signed in again without registering
// since; dropping an honest device there costs it alerts until it next opens, keeping a lost one costs more.
func (d deviceDoc) mayBeOf(signedInAt time.Time) bool {
	return d.SignedInAt.IsZero() || d.SignedInAt.Equal(signedInAt) || d.UpdatedAt.Before(signedInAt)
}

// DropPushRegistrationsBefore implements keys.PushRegistrations and identity.PushDropper: it deletes the
// users/{uid}/devices documents of the sign-ins before cut (signedInBefore) and the deviceTokens entries that still name
// uid (a token another account took over is theirs and is kept), page by page, and answers how many devices it deleted.
// The push preferences (users/{uid}/settings/notifications) are kept: they are the user's choice, not a device's.
// Idempotent: no such registrations is 0, nil.
//
// Reads: one devices query per page (Limit dropPage, no index: a plain subcollection listing) and one GetAll of the
// dropped devices' token entries. Writes: one batch per page, every delete conditioned on the update time it read, so a
// concurrent registration (a token taken over, a device refreshed) fails the batch instead of being clobbered: one inline
// re-read, then an error (the caller logs it and a retry of the removal tries again). Errors carry no uid, token or
// device id.
func (r *FirestoreRepo) DropPushRegistrationsBefore(ctx context.Context, uid string, cut time.Time) (int, error) {
	return r.dropDevices(ctx, uid, func(d deviceDoc) bool { return d.signedInBefore(cut) })
}

// DropPushRegistrationsOf is DropPushRegistrationsBefore for the devices that may belong to the one sign-in of signedInAt
// (mayBeOf).
func (r *FirestoreRepo) DropPushRegistrationsOf(ctx context.Context, uid string, signedInAt time.Time) (int, error) {
	return r.dropDevices(ctx, uid, func(d deviceDoc) bool { return d.mayBeOf(signedInAt) })
}

// dropDevices deletes uid's devices that drop names, with their owned token entries.
func (r *FirestoreRepo) dropDevices(ctx context.Context, uid string, drop func(deviceDoc) bool) (int, error) {
	total := 0
	var after *firestore.DocumentSnapshot
	for {
		n, last, err := r.dropDevicePage(ctx, uid, after, drop)
		if errors.Is(err, errDropRaced) {
			n, last, err = r.dropDevicePage(ctx, uid, after, drop)
		}
		total += n
		if errors.Is(err, errDropRaced) {
			return total, &DropError{Stage: DropStageRaced, Err: err}
		}
		if err != nil {
			return total, err
		}
		if last == nil {
			return total, nil
		}
		after = last
	}
}

// dropDevicePage deletes those of the page of uid's devices after the document after (nil = the first page) that drop
// names, and their owned token entries. last is the page's last document when the page was full, else nil.
func (r *FirestoreRepo) dropDevicePage(ctx context.Context, uid string, after *firestore.DocumentSnapshot, drop func(deviceDoc) bool) (n int, last *firestore.DocumentSnapshot, err error) {
	q := r.devices(uid).OrderBy(firestore.DocumentID, firestore.Asc).Limit(dropPage)
	if after != nil {
		q = q.StartAfter(after)
	}
	page, err := q.Documents(ctx).GetAll()
	if err != nil {
		return 0, nil, &DropError{Stage: DropStageQuery, Err: err}
	}
	if len(page) == dropPage {
		last = page[len(page)-1]
	}
	docs := make([]*firestore.DocumentSnapshot, 0, len(page))
	for _, s := range page {
		var d deviceDoc
		// One that does not decode names no sign-in: dropped, as before sign-ins were kept.
		if err := s.DataTo(&d); err != nil || drop(d) {
			docs = append(docs, s)
		}
	}
	if len(docs) == 0 {
		return 0, last, nil
	}
	owned, err := r.ownedTokenIndex(ctx, uid, docs)
	if err != nil {
		return 0, nil, &DropError{Stage: DropStageTokenIndex, Err: err}
	}
	committed, err := r.commitPurge(ctx, func(b store.Batch) {
		for _, s := range owned {
			b.Delete(s.Ref, firestore.LastUpdateTime(s.UpdateTime))
		}
		for _, s := range docs {
			b.Delete(s.Ref, firestore.LastUpdateTime(s.UpdateTime))
		}
	})
	if err != nil {
		return 0, nil, &DropError{Stage: DropStageCommit, Err: err}
	}
	if !committed {
		return 0, nil, errDropRaced
	}
	return len(docs), last, nil
}

// ownedTokenIndex reads the deviceTokens entries of docs' tokens (one GetAll) and returns those that exist and still name
// uid: a token another account took over is theirs now.
func (r *FirestoreRepo) ownedTokenIndex(ctx context.Context, uid string, docs []*firestore.DocumentSnapshot) ([]*firestore.DocumentSnapshot, error) {
	refs := make([]*firestore.DocumentRef, 0, len(docs))
	for _, s := range docs {
		var d deviceDoc
		if err := s.DataTo(&d); err == nil && d.Token != "" {
			refs = append(refs, r.tokenRef(d.Token))
		}
	}
	if len(refs) == 0 {
		return nil, nil
	}
	snaps, err := r.client.GetAll(ctx, refs)
	if err != nil {
		return nil, fmt.Errorf("token index: %w", err)
	}
	out := make([]*firestore.DocumentSnapshot, 0, len(snaps))
	for _, s := range snaps {
		if !s.Exists() {
			continue
		}
		var idx tokenIndexDoc
		if err := s.DataTo(&idx); err == nil && idx.UID == uid {
			out = append(out, s)
		}
	}
	return out, nil
}
