package identity

import (
	"context"
	"errors"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// FirestoreSignInMethodsStore implements SignInMethodsStore over Firestore (users/{uid}, idempotency/{key}, quotas/{uid}).
type FirestoreSignInMethodsStore struct {
	repo   *FirestoreRepo
	idem   *idempotency.Store
	quotas *quota.Store
}

// NewFirestoreSignInMethodsStore builds the Firestore-backed SignInMethodsStore.
func NewFirestoreSignInMethodsStore(repo *FirestoreRepo, idem *idempotency.Store, quotas *quota.Store) *FirestoreSignInMethodsStore {
	return &FirestoreSignInMethodsStore{repo: repo, idem: idem, quotas: quotas}
}

var _ SignInMethodsStore = (*FirestoreSignInMethodsStore)(nil)

// ConfirmBaseline updates users/{uid}.authBaseline to v2 + confirmedAt atomically with idempotency/{key} (2R/2W).
func (s *FirestoreSignInMethodsStore) ConfirmBaseline(
	ctx context.Context,
	uid, idempotencyKey, reqHash string,
	now time.Time,
	update func(cur *AuthBaseline) *AuthBaseline,
) (Profile, error) {
	key := idempotency.Key(uid, rpcConfirmSignInMethods, idempotencyKey)
	var out Profile
	_, err := store.RunTransaction(ctx, s.repo.client, func(ctx context.Context, tx *firestore.Transaction) error {
		rec, err := s.idem.Get(ctx, tx, key)
		replay := false
		switch {
		case err == nil:
			if rec.RequestHash != reqHash {
				return ErrKeyReused
			}
			replay = true
		case !errors.Is(err, idempotency.ErrNotFound):
			return err
		}

		snap, err := tx.Get(s.repo.userRef(uid))
		if err != nil {
			if status.Code(err) == codes.NotFound {
				return ErrNotFound
			}
			return fmt.Errorf("identity: get user: %w", err)
		}
		var d userDoc
		if err := snap.DataTo(&d); err != nil {
			return fmt.Errorf("identity: decode user: %w", err)
		}
		if replay {
			out = d.toProfile(uid)
			return nil
		}
		next := update(d.AuthBaseline)
		b := store.NewFirestoreTxBatch(tx)
		b.Update(s.repo.userRef(uid), []firestore.Update{{Path: authBaselineField, Value: next}})
		s.idem.Put(b, key, idempotency.Record{
			UID:         uid,
			RPC:         rpcConfirmSignInMethods,
			RequestHash: reqHash,
			ExpireAt:    now.Add(idempotency.TTL),
		})
		if b.Err() != nil {
			return b.Err()
		}
		d.AuthBaseline = next
		out = d.toProfile(uid)
		return nil
	})
	if err != nil {
		return Profile{}, err
	}
	return out, nil
}

// CheckRemoveQuotaAndKey performs a read-only pre-check of idempotency/{key} and quotas/{uid} before mutating Firebase Auth.
func (s *FirestoreSignInMethodsStore) CheckRemoveQuotaAndKey(
	ctx context.Context,
	uid, idempotencyKey, reqHash string,
	now time.Time,
	dailyLimit int64,
) (RemoveReplayState, error) {
	key := idempotency.Key(uid, rpcRemoveSignInMethod, idempotencyKey)
	snap, err := s.idem.Ref(key).Get(ctx)
	if err == nil {
		var rec idempotency.Record
		if derr := snap.DataTo(&rec); derr != nil {
			return RemoveStateNew, fmt.Errorf("identity: decode idempotency: %w", derr)
		}
		if rec.RequestHash != reqHash {
			return RemoveStateNew, ErrKeyReused
		}
		if rec.Result[removeIdemStateKey] == removeIdemStateDone {
			return RemoveStateDone, nil
		}
		return RemoveStateApplied, nil
	}
	if status.Code(err) != codes.NotFound {
		return RemoveStateNew, fmt.Errorf("identity: get idempotency: %w", err)
	}

	qSnap, err := s.quotas.Ref(uid).Get(ctx)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return RemoveStateNew, nil
		}
		return RemoveStateNew, fmt.Errorf("identity: get quota: %w", err)
	}
	var qRec quota.Record
	if err := qSnap.DataTo(&qRec); err != nil {
		return RemoveStateNew, fmt.Errorf("identity: decode quota: %w", err)
	}
	if qRec.Day == quota.TodayAt(now) && qRec.SignInMethodRemovals+1 > dailyLimit {
		return RemoveStateNew, quota.ExceededError(quota.SignInMethodRemovals, now)
	}
	return RemoveStateNew, nil
}

// ApplyRemove atomically reserves daily removal quota (unless replay), creates idempotency/{key} with state="applied",
// advances users/{uid}.sessionsValidAfter to max(stored, cut), and prunes the removed method from authBaseline with confirmedAt.
// On replay it returns the current profile and recorded state without rewriting users/{uid}.
func (s *FirestoreSignInMethodsStore) ApplyRemove(
	ctx context.Context,
	uid, idempotencyKey, reqHash string,
	cut, now time.Time,
	dailyLimit int64,
	prune func(cur *AuthBaseline) *AuthBaseline,
) (Profile, RemoveReplayState, error) {
	key := idempotency.Key(uid, rpcRemoveSignInMethod, idempotencyKey)
	var out Profile
	state := RemoveStateApplied
	_, err := store.RunTransaction(ctx, s.repo.client, func(ctx context.Context, tx *firestore.Transaction) error {
		rec, err := s.idem.Get(ctx, tx, key)
		replay := false
		switch {
		case err == nil:
			if rec.RequestHash != reqHash {
				return ErrKeyReused
			}
			replay = true
			if rec.Result[removeIdemStateKey] == removeIdemStateDone {
				state = RemoveStateDone
			} else {
				state = RemoveStateApplied
			}
		case !errors.Is(err, idempotency.ErrNotFound):
			return err
		}

		var qRec quota.Record
		if !replay {
			qRec, err = s.quotas.Get(ctx, tx, uid)
			if err != nil {
				return err
			}
		}

		snap, err := tx.Get(s.repo.userRef(uid))
		if err != nil {
			if status.Code(err) == codes.NotFound {
				return ErrNotFound
			}
			return fmt.Errorf("identity: get user: %w", err)
		}
		var d userDoc
		if err := snap.DataTo(&d); err != nil {
			return fmt.Errorf("identity: decode user: %w", err)
		}
		if replay {
			out = d.toProfile(uid)
			return nil
		}

		b := store.NewFirestoreTxBatch(tx)
		if err := quota.CheckAndReserve(b, s.quotas.Ref(uid), qRec, quota.SignInMethodRemovals, dailyLimit); err != nil {
			return err
		}
		s.idem.Put(b, key, idempotency.Record{
			UID:         uid,
			RPC:         rpcRemoveSignInMethod,
			RequestHash: reqHash,
			Result:      map[string]string{removeIdemStateKey: removeIdemStateApplied},
			ExpireAt:    now.Add(idempotency.TTL),
		})

		nextCut := cut.UTC()
		existingCut := derefTime(d.SessionsValidAfter)
		updates := make([]firestore.Update, 0, 2)
		if nextCut.After(existingCut) {
			updates = append(updates, firestore.Update{Path: sessionsValidAfterField, Value: nextCut})
			d.SessionsValidAfter = &nextCut
		}
		nextBaseline := prune(d.AuthBaseline)
		updates = append(updates, firestore.Update{Path: authBaselineField, Value: nextBaseline})
		d.AuthBaseline = nextBaseline
		b.Update(s.repo.userRef(uid), updates)

		if b.Err() != nil {
			return b.Err()
		}
		state = RemoveStateApplied
		out = d.toProfile(uid)
		return nil
	})
	if err != nil {
		return Profile{}, RemoveStateNew, err
	}
	return out, state, nil
}

// MarkRemoveDone updates idempotency/{key}.result.state to "done" after RevokeSessionsAt succeeds.
func (s *FirestoreSignInMethodsStore) MarkRemoveDone(ctx context.Context, uid, idempotencyKey string) error {
	key := idempotency.Key(uid, rpcRemoveSignInMethod, idempotencyKey)
	_, err := s.idem.Ref(key).Update(ctx, []firestore.Update{
		{FieldPath: firestore.FieldPath{"result", removeIdemStateKey}, Value: removeIdemStateDone},
	})
	if err != nil && status.Code(err) != codes.NotFound {
		return fmt.Errorf("identity: mark remove done: %w", err)
	}
	return nil
}
