package identity

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// AuthBaselineBackfillPage is the maximum number of users documents scanned per page, matching Firebase Admin
// GetUsers's 100-user batch limit so each page makes at most one Auth GetUsers call.
const AuthBaselineBackfillPage = maxAuthGetUsersBatch

const authBaselineField = "authBaseline"

// AuthBaselineScanRow is one users/{uid} document as the backfill scan sees it.
type AuthBaselineScanRow struct {
	UID      string
	Exists   bool
	Baseline *AuthBaseline
}

// AuthBaselineTxResult is the outcome of one conditional backfill write transaction.
type AuthBaselineTxResult int

const (
	// AuthBaselineTxWrote: the document existed without a v2 baseline and was updated to v2.
	AuthBaselineTxWrote AuthBaselineTxResult = iota + 1
	// AuthBaselineTxAlreadyV2: the fresh read inside the transaction found a v2 baseline already stored.
	AuthBaselineTxAlreadyV2
	// AuthBaselineTxGone: users/{uid} no longer exists.
	AuthBaselineTxGone
)

// AuthBaselineStore is the Firestore seam for sign-in baseline v2 backfill and operator rebaseline.
// *FirestoreRepo implements it.
type AuthBaselineStore interface {
	// ScanAuthBaselines reads up to limit users documents after document id `after` ("" = start),
	// ordered by document id, projected to authBaseline.
	ScanAuthBaselines(ctx context.Context, after string, limit int) ([]AuthBaselineScanRow, error)
	// SetAuthBaselineIfNotV2 writes users/{uid}.authBaseline in one transaction ONLY when users/{uid} exists
	// and its stored baseline is absent or v1. Never creates a missing document.
	SetAuthBaselineIfNotV2(ctx context.Context, uid string, b *AuthBaseline) (AuthBaselineTxResult, error)
	// GetProfile reads users/{uid} fresh (ErrNotFound when absent).
	GetProfile(ctx context.Context, uid string) (Profile, error)
	// SetAuthBaseline overwrites users/{uid}.authBaseline in one transaction when users/{uid} exists.
	// Returns ErrNotFound when users/{uid} is absent.
	SetAuthBaseline(ctx context.Context, uid string, b *AuthBaseline) error
}

var _ AuthBaselineStore = (*FirestoreRepo)(nil)

type authBaselineScanDoc struct {
	AuthBaseline *AuthBaseline `firestore:"authBaseline"`
}

// baselineCodeOnlyErr turns a Firestore/gRPC error into a code-only status error carrying only a fixed lower-case
// phrase (never a document path, uid, email, or hash).
func baselineCodeOnlyErr(phrase string, err error) error {
	if err == nil {
		return nil
	}
	code := status.Code(err)
	if code == codes.Unknown {
		switch {
		case errors.Is(err, context.Canceled):
			code = codes.Canceled
		case errors.Is(err, context.DeadlineExceeded):
			code = codes.DeadlineExceeded
		}
	}
	return status.Error(code, phrase)
}

// ScanAuthBaselines implements AuthBaselineStore: one query on users ordered by __name__, projected to authBaseline.
func (r *FirestoreRepo) ScanAuthBaselines(ctx context.Context, after string, limit int) ([]AuthBaselineScanRow, error) {
	if limit < 1 || limit > AuthBaselineBackfillPage {
		return nil, status.Error(codes.InvalidArgument, "identity: baseline scan limit out of range")
	}
	q := r.client.Collection(usersCollection).Select(authBaselineField).OrderBy(firestore.DocumentID, firestore.Asc).Limit(limit)
	if after != "" {
		q = q.StartAfter(after)
	}
	snaps, err := q.Documents(ctx).GetAll()
	if err != nil {
		return nil, baselineCodeOnlyErr("identity: baseline scan users", err)
	}
	rows := make([]AuthBaselineScanRow, 0, len(snaps))
	for _, s := range snaps {
		var d authBaselineScanDoc
		if err := s.DataTo(&d); err != nil {
			return nil, status.Error(codes.DataLoss, "identity: baseline decode user")
		}
		rows = append(rows, AuthBaselineScanRow{
			UID:      s.Ref.ID,
			Exists:   true,
			Baseline: d.AuthBaseline,
		})
	}
	return rows, nil
}

// SetAuthBaselineIfNotV2 implements AuthBaselineStore: one transaction that re-reads users/{uid} and writes
// authBaseline field-level only when the document exists and is not already v2.
func (r *FirestoreRepo) SetAuthBaselineIfNotV2(ctx context.Context, uid string, b *AuthBaseline) (AuthBaselineTxResult, error) {
	if !b.IsV2() {
		return 0, status.Error(codes.InvalidArgument, "identity: baseline write requires v2")
	}
	var out AuthBaselineTxResult
	_, err := store.RunTransaction(ctx, r.client, func(ctx context.Context, tx *firestore.Transaction) error {
		out = 0
		snap, err := tx.Get(r.userRef(uid))
		if err != nil {
			if status.Code(err) == codes.NotFound {
				out = AuthBaselineTxGone
				return nil
			}
			return baselineCodeOnlyErr("identity: baseline read user", err)
		}
		var d authBaselineScanDoc
		if err := snap.DataTo(&d); err != nil {
			return status.Error(codes.DataLoss, "identity: baseline decode user")
		}
		if d.AuthBaseline.IsV2() {
			out = AuthBaselineTxAlreadyV2
			return nil
		}
		batch := store.NewFirestoreTxBatch(tx)
		batch.Update(r.userRef(uid), []firestore.Update{{Path: authBaselineField, Value: b}})
		if batch.Err() != nil {
			return baselineCodeOnlyErr("identity: baseline update user", batch.Err())
		}
		out = AuthBaselineTxWrote
		return nil
	})
	if err != nil {
		return 0, baselineCodeOnlyErr("identity: baseline write tx", err)
	}
	return out, nil
}

// SetAuthBaseline implements AuthBaselineStore: one transaction that verifies users/{uid} exists and overwrites
// users/{uid}.authBaseline field-level. Returns ErrNotFound if users/{uid} does not exist.
func (r *FirestoreRepo) SetAuthBaseline(ctx context.Context, uid string, b *AuthBaseline) error {
	if !b.IsV2() {
		return status.Error(codes.InvalidArgument, "identity: baseline write requires v2")
	}
	_, err := store.RunTransaction(ctx, r.client, func(ctx context.Context, tx *firestore.Transaction) error {
		if _, err := tx.Get(r.userRef(uid)); err != nil {
			if status.Code(err) == codes.NotFound {
				return ErrNotFound
			}
			return baselineCodeOnlyErr("identity: rebaseline read user", err)
		}
		batch := store.NewFirestoreTxBatch(tx)
		batch.Update(r.userRef(uid), []firestore.Update{{Path: authBaselineField, Value: b}})
		if batch.Err() != nil {
			return baselineCodeOnlyErr("identity: rebaseline update user", batch.Err())
		}
		return nil
	})
	if err != nil {
		if errors.Is(err, ErrNotFound) {
			return ErrNotFound
		}
		return baselineCodeOnlyErr("identity: rebaseline write tx", err)
	}
	return nil
}

// AuthBaselineBackfillOptions configure one page of BackfillAuthBaselinesPage.
type AuthBaselineBackfillOptions struct {
	// DryRun classifies and fetches Auth users but writes nothing to Firestore.
	DryRun bool
	// Limit is the page size (0 = AuthBaselineBackfillPage, capped at 100).
	Limit int
	// CallTimeout bounds each Firestore call; 0 = use ctx as-is.
	CallTimeout time.Duration
	// Log receives C3 NOTICE audit lines for Auth GetUsers calls (nil = slog.Default).
	Log *slog.Logger
}

// AuthBaselineBackfillCounts are aggregate per-user outcomes (never UIDs or hashes).
type AuthBaselineBackfillCounts struct {
	Scanned          int
	AlreadyV2        int
	BackfilledAbsent int
	UpgradedV1       int
	AuthNotFound     int
	SkippedRace      int
	Gone             int
}

// Add sums two count structs.
func (c AuthBaselineBackfillCounts) Add(o AuthBaselineBackfillCounts) AuthBaselineBackfillCounts {
	return AuthBaselineBackfillCounts{
		Scanned:          c.Scanned + o.Scanned,
		AlreadyV2:        c.AlreadyV2 + o.AlreadyV2,
		BackfilledAbsent: c.BackfilledAbsent + o.BackfilledAbsent,
		UpgradedV1:       c.UpgradedV1 + o.UpgradedV1,
		AuthNotFound:     c.AuthNotFound + o.AuthNotFound,
		SkippedRace:      c.SkippedRace + o.SkippedRace,
		Gone:             c.Gone + o.Gone,
	}
}

// AuthBaselineBackfillResult is the outcome of one page of BackfillAuthBaselinesPage.
type AuthBaselineBackfillResult struct {
	Counts AuthBaselineBackfillCounts
	// Last is the raw document id of the last scanned user (stored only in the 0600 checkpoint file, never printed).
	Last string
	// More is true when a full page was returned (more users may follow).
	More bool
}

func withOptionalTimeout(ctx context.Context, d time.Duration) (context.Context, context.CancelFunc) {
	if d <= 0 {
		return ctx, func() {}
	}
	return context.WithTimeout(ctx, d)
}

// BackfillAuthBaselinesPage scans one page of up to 100 users, skips accounts already at v2 (0 Auth calls, 0 writes),
// fetches Firebase Auth records for the remaining absent/v1 accounts in a single confined GetUsers batch (C1 + C3),
// and (unless DryRun) writes v2 baselines conditionally. Errors are code-only (never a uid, email, or hash).
func BackfillAuthBaselinesPage(ctx context.Context, st AuthBaselineStore, authClient AuthBaselineClient, after string, opts AuthBaselineBackfillOptions) (AuthBaselineBackfillResult, error) {
	if st == nil {
		return AuthBaselineBackfillResult{}, status.Error(codes.InvalidArgument, "identity: baseline backfill missing store")
	}
	if authClient == nil {
		return AuthBaselineBackfillResult{}, status.Error(codes.InvalidArgument, "identity: baseline backfill missing auth client")
	}
	limit := opts.Limit
	if limit <= 0 || limit > AuthBaselineBackfillPage {
		limit = AuthBaselineBackfillPage
	}

	sctx, scancel := withOptionalTimeout(ctx, opts.CallTimeout)
	rows, err := st.ScanAuthBaselines(sctx, after, limit)
	scancel()
	if err != nil {
		return AuthBaselineBackfillResult{}, baselineCodeOnlyErr("identity: baseline scan users", err)
	}

	var res AuthBaselineBackfillResult
	res.Counts.Scanned = len(rows)
	res.More = len(rows) == limit
	lastUID := ""
	if len(rows) > 0 {
		lastUID = rows[len(rows)-1].UID
	}

	var need []AuthBaselineScanRow
	for _, r := range rows {
		if r.Baseline.IsV2() {
			res.Counts.AlreadyV2++
			continue
		}
		need = append(need, r)
	}
	if len(need) == 0 {
		res.Last = lastUID
		return res, nil
	}

	admin := newBaselineAuthAdmin(authClient, opts.Log)
	target, err := admin.baselineBackfillTarget(ctx, need)
	if err != nil {
		return AuthBaselineBackfillResult{}, baselineCodeOnlyErr("identity: baseline auth refused", err)
	}
	users, err := admin.getUsersForBackfill(ctx, target)
	if err != nil {
		return AuthBaselineBackfillResult{}, baselineCodeOnlyErr("identity: baseline auth get users", err)
	}

	for _, r := range need {
		rec, ok := users[r.UID]
		if !ok || rec == nil {
			res.Counts.AuthNotFound++
			continue
		}
		wasAbsent := r.Baseline == nil
		if opts.DryRun {
			if wasAbsent {
				res.Counts.BackfilledAbsent++
			} else {
				res.Counts.UpgradedV1++
			}
			continue
		}
		b := baselineFromRecord(rec)
		wctx, wcancel := withOptionalTimeout(ctx, opts.CallTimeout)
		txRes, err := st.SetAuthBaselineIfNotV2(wctx, r.UID, b)
		wcancel()
		if err != nil {
			// Leave res.Last empty so the caller does not advance its checkpoint past this partially failed page.
			return res, baselineCodeOnlyErr("identity: baseline write user", err)
		}
		switch txRes {
		case AuthBaselineTxWrote:
			if wasAbsent {
				res.Counts.BackfilledAbsent++
			} else {
				res.Counts.UpgradedV1++
			}
		case AuthBaselineTxAlreadyV2:
			res.Counts.SkippedRace++
		case AuthBaselineTxGone:
			res.Counts.Gone++
		}
	}
	res.Last = lastUID
	return res, nil
}

// RebaselineUser sets users/{uid}.authBaseline to a fresh v2 snapshot from Firebase Auth GetUser (confined via
// authadmin.go, actor=operator, audited at NOTICE with uid_hash), stamping ConfirmedAt=now. Returns ErrNotFound if
// users/{uid} is absent and ErrAuthUserNotFound if the Firebase Auth user is absent.
func RebaselineUser(ctx context.Context, st AuthBaselineStore, authClient AuthBaselineClient, uid string, now time.Time, log *slog.Logger) (AuthBaseline, error) {
	if st == nil {
		return AuthBaseline{}, errors.New("identity: rebaseline: no store configured")
	}
	if authClient == nil {
		return AuthBaseline{}, errors.New("identity: rebaseline: no auth client configured")
	}
	if !ValidUserID(uid) {
		return AuthBaseline{}, errors.New("identity: rebaseline: invalid user id")
	}
	p, err := st.GetProfile(ctx, uid)
	if err != nil {
		if errors.Is(err, ErrNotFound) {
			return AuthBaseline{}, ErrNotFound
		}
		return AuthBaseline{}, fmt.Errorf("identity: rebaseline get profile: %w", baselineCodeOnlyErr("identity: rebaseline get profile", err))
	}
	admin := newBaselineAuthAdmin(authClient, log)
	target, err := admin.rebaselineTarget(ctx, p)
	if err != nil {
		return AuthBaseline{}, err
	}
	rec, err := admin.getUserForRebaseline(ctx, target)
	if err != nil {
		return AuthBaseline{}, err
	}
	b := baselineFromRecord(rec)
	ts := now.UTC()
	b.ConfirmedAt = &ts
	if err := st.SetAuthBaseline(ctx, uid, b); err != nil {
		return AuthBaseline{}, err
	}
	return *b, nil
}
