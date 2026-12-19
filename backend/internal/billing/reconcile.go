package billing

import (
	"context"
	"time"
)

// ReconciliationStore fences every readback. Commit must atomically verify the
// active account, unchanged binding and generation before persisting a snapshot.
// A later attempt or webhook invalidation makes an earlier commit fail closed.
type ReconciliationStore interface {
	BeginVerification(context.Context, string) (Binding, int64, error)
	CommitVerification(context.Context, Binding, int64, Snapshot) error
}

// FreshFor is how long a committed verification answers status and paid checks before the provider is read again
// (Premium audit P2-1). Every accepted webhook deletes the stored snapshot first (repo_webhook.go), so a snapshot that
// is still stored has seen every notification since it was verified; the window only bounds changes RevenueCat makes
// without a webhook. It is well inside MaxVerificationAge, so a reused answer stays valid for 10 more minutes.
const FreshFor = 5 * time.Minute

// VerificationLookup is optionally implemented by a SubscriptionReader or ReconciliationStore that can return the last
// committed snapshot together with the binding in one read. ErrNotFound means no binding; a zero Snapshot means none is
// stored (never verified, or a webhook is waiting).
type VerificationLookup interface {
	LookupVerification(context.Context, string) (Binding, Snapshot, error)
}

// Reusable reports whether a committed snapshot may answer instead of a provider readback: it belongs to the binding
// (EffectiveTier's owner, environment and freshness checks) and was verified less than FreshFor before now.
func Reusable(b Binding, s Snapshot, now time.Time) bool {
	if s.VerifiedAt.IsZero() || !now.Before(s.VerifiedAt.Add(FreshFor)) {
		return false
	}
	_, err := EffectiveTier(b, s, now)
	return err == nil
}

type Reconciler struct {
	store    ReconciliationStore
	provider Provider
	now      func() time.Time
}

func NewReconciler(store ReconciliationStore, provider Provider, now func() time.Time) (*Reconciler, error) {
	if store == nil || provider == nil {
		return nil, ErrInvalidInput
	}
	if now == nil {
		now = time.Now
	}
	return &Reconciler{store: store, provider: provider, now: now}, nil
}

// Refresh does not allocate a binding. Notifications cannot recreate an account.
func (r *Reconciler) Refresh(ctx context.Context, uid string) (Snapshot, error) {
	if !validUID(uid) {
		return Snapshot{}, ErrInvalidInput
	}
	b, generation, err := r.store.BeginVerification(ctx, uid)
	if err != nil {
		return Snapshot{}, err
	}
	if !validBinding(b) || b.UID != uid || generation <= 0 {
		return Snapshot{}, ErrOwnership
	}
	snapshot, err := r.provider.GetCustomer(ctx, b)
	if err != nil {
		return Snapshot{}, err
	}
	if _, err = EffectiveTier(b, snapshot, r.now()); err != nil {
		return Snapshot{}, err
	}
	if err = r.store.CommitVerification(ctx, b, generation, snapshot); err != nil {
		// Two verifications of one account at once (a status refresh during a long post, or two devices) fence each
		// other, and the loser used to answer unavailable (Premium audit P2-4). If the winner's snapshot is committed
		// and fresh, it is as good an answer as ours; a webhook in between deletes it, so this never hides a change.
		if lookup, ok := r.store.(VerificationLookup); ok {
			if wb, ws, lerr := lookup.LookupVerification(ctx, uid); lerr == nil && sameBinding(wb, b) && Reusable(wb, ws, r.now()) {
				return ws, nil
			}
		}
		return Snapshot{}, err
	}
	return snapshot, nil
}

func sameBinding(a, b Binding) bool {
	return a.UID == b.UID && a.CustomerID == b.CustomerID && a.Environment == b.Environment && a.CreatedAt.Equal(b.CreatedAt)
}
