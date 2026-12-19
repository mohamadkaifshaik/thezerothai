package billing

import (
	"context"
	"errors"
	"testing"
	"time"
)

type reconciliationFake struct {
	binding Binding
	commits int
	reject  bool
}

func (s *reconciliationFake) BeginVerification(context.Context, string) (Binding, int64, error) {
	return s.binding, 1, nil
}
func (s *reconciliationFake) CommitVerification(_ context.Context, b Binding, g int64, snapshot Snapshot) error {
	s.commits++
	if s.reject {
		return ErrUnavailable
	}
	return nil
}

type providerFunc func(context.Context, Binding) (Snapshot, error)

func (f providerFunc) GetCustomer(c context.Context, b Binding) (Snapshot, error) { return f(c, b) }

func TestReconcileRejectsUnverifiedAndFencedResults(t *testing.T) {
	b := testBinding()
	now := b.CreatedAt.Add(time.Hour)
	for _, tc := range []struct {
		name                   string
		providerErr, commitErr bool
		wrongOwner, stale      bool
		wantCommits            int
	}{
		{name: "valid", wantCommits: 1},
		{name: "provider failure", providerErr: true},
		{name: "wrong owner", wrongOwner: true},
		{name: "stale", stale: true},
		{name: "newer generation wins", commitErr: true, wantCommits: 1},
	} {
		t.Run(tc.name, func(t *testing.T) {
			store := &reconciliationFake{binding: b, reject: tc.commitErr}
			provider := providerFunc(func(context.Context, Binding) (Snapshot, error) {
				if tc.providerErr {
					return Snapshot{}, ErrUnavailable
				}
				s := Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: now}
				if tc.wrongOwner {
					s.UID = "other"
				}
				if tc.stale {
					s.VerifiedAt = now.Add(-MaxVerificationAge)
				}
				return s, nil
			})
			r, _ := NewReconciler(store, provider, func() time.Time { return now })
			_, err := r.Refresh(context.Background(), b.UID)
			wantError := tc.providerErr || tc.commitErr || tc.wrongOwner || tc.stale
			if (err != nil) != wantError || store.commits != tc.wantCommits {
				t.Fatalf("error=%v commits=%d", err, store.commits)
			}
			if tc.providerErr && !errors.Is(err, ErrUnavailable) {
				t.Fatal("provider error lost")
			}
		})
	}
}

// A verification generation orders account snapshots. It cannot identify a
// checkout or turn an older Free response into proof of cancellation.
type orderedReadbacks struct {
	binding    Binding
	generation int64
	latest     Snapshot
}

func (s *orderedReadbacks) BeginVerification(context.Context, string) (Binding, int64, error) {
	s.generation++
	return s.binding, s.generation, nil
}

func (s *orderedReadbacks) CommitVerification(_ context.Context, b Binding, generation int64, result Snapshot) error {
	if generation != s.generation || b != s.binding {
		return ErrUnavailable
	}
	s.latest = result
	return nil
}

func TestLateFreeReadCannotReplaceNewerPaidVerification(t *testing.T) {
	b := testBinding()
	now := b.CreatedAt.Add(time.Hour)
	store := &orderedReadbacks{binding: b}
	ctx := context.Background()
	var reconciler *Reconciler
	provider := providerFunc(func(context.Context, Binding) (Snapshot, error) {
		s := Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: now}
		if store.generation == 1 {
			// A second read completes while the first one is still in flight.
			if _, err := reconciler.Refresh(ctx, b.UID); err != nil {
				t.Fatal(err)
			}
		} else {
			s.Grants = []Grant{{Entitlement: PlusEntitlement, AccessUntil: now.Add(time.Hour)}}
		}
		return s, nil
	})
	var err error
	reconciler, err = NewReconciler(store, provider, func() time.Time { return now })
	if err != nil {
		t.Fatal(err)
	}
	if _, err = reconciler.Refresh(ctx, b.UID); !errors.Is(err, ErrUnavailable) {
		t.Fatalf("late read returned %v", err)
	}
	if tier, err := EffectiveTier(b, store.latest, now); err != nil || tier != TierPlus {
		t.Fatalf("tier=%v err=%v", tier, err)
	}
}

// lookupFake is a reconciliation store that can also return the last committed snapshot (FirestoreBindings does).
type lookupFake struct {
	reconciliationFake
	stored Snapshot
	err    error
}

func (s *lookupFake) LookupVerification(context.Context, string) (Binding, Snapshot, error) {
	return s.binding, s.stored, s.err
}

func TestReusableNeedsAFreshMatchingSnapshot(t *testing.T) {
	b := testBinding()
	now := b.CreatedAt.Add(time.Hour)
	fresh := Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: now.Add(-time.Minute)}
	for _, tc := range []struct {
		name string
		edit func(*Snapshot)
		want bool
	}{
		{"one minute old", func(*Snapshot) {}, true},
		{"just under FreshFor", func(s *Snapshot) { s.VerifiedAt = now.Add(-FreshFor + time.Second) }, true},
		{"FreshFor old", func(s *Snapshot) { s.VerifiedAt = now.Add(-FreshFor) }, false},
		{"none stored", func(s *Snapshot) { *s = Snapshot{} }, false},
		{"another owner", func(s *Snapshot) { s.UID = "other" }, false},
		{"another environment", func(s *Snapshot) { s.Environment = Production }, false},
		{"from the future", func(s *Snapshot) { s.VerifiedAt = now.Add(time.Hour) }, false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			s := fresh
			tc.edit(&s)
			if got := Reusable(b, s, now); got != tc.want {
				t.Fatalf("Reusable = %t, want %t", got, tc.want)
			}
		})
	}
}

// Premium audit P2-4: a verification that loses the generation race answers with the winner's committed snapshot
// when that one is fresh, and still fails when nothing fresh is stored (for example a webhook deleted it).
func TestRefreshLosingARaceUsesTheWinnersSnapshot(t *testing.T) {
	b := testBinding()
	now := b.CreatedAt.Add(time.Hour)
	winner := Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: now.Add(-time.Second), Grants: []Grant{{PlusEntitlement, now.Add(time.Hour)}}}
	provider := providerFunc(func(context.Context, Binding) (Snapshot, error) {
		return Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: now}, nil
	})
	for _, tc := range []struct {
		name    string
		stored  Snapshot
		lookErr error
		wantErr bool
	}{
		{name: "winner committed", stored: winner},
		{name: "nothing stored", wantErr: true},
		{name: "lookup fails", stored: winner, lookErr: ErrUnavailable, wantErr: true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			store := &lookupFake{reconciliationFake: reconciliationFake{binding: b, reject: true}, stored: tc.stored, err: tc.lookErr}
			r, _ := NewReconciler(store, provider, func() time.Time { return now })
			got, err := r.Refresh(context.Background(), b.UID)
			if (err != nil) != tc.wantErr {
				t.Fatalf("err = %v", err)
			}
			if !tc.wantErr && !got.VerifiedAt.Equal(winner.VerifiedAt) {
				t.Fatalf("snapshot = %v, want the winner's", got)
			}
		})
	}
}
