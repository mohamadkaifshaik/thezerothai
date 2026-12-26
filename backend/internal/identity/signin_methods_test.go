package identity

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"log/slog"
	"slices"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"
	fbauth "firebase.google.com/go/v4/auth"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
)

// fakeSignInMethodsAuth is an in-memory AuthClient for sign-in methods unit tests.
type fakeSignInMethodsAuth struct {
	users       map[string]*fbauth.UserRecord
	getErr      error
	updateErr   error
	revokeErr   error
	getCalls    int
	updateCalls int
	revokeCalls int
	deletedProv []string
}

func (f *fakeSignInMethodsAuth) GetUser(_ context.Context, uid string) (*fbauth.UserRecord, error) {
	f.getCalls++
	if f.getErr != nil {
		return nil, f.getErr
	}
	rec, ok := f.users[uid]
	if !ok {
		return nil, ErrAuthUserNotFound
	}
	cp := *rec
	cp.ProviderUserInfo = append([]*fbauth.UserInfo(nil), rec.ProviderUserInfo...)
	return &cp, nil
}

func (f *fakeSignInMethodsAuth) UpdateUser(_ context.Context, uid string, user *fbauth.UserToUpdate) (*fbauth.UserRecord, error) {
	f.updateCalls++
	if f.updateErr != nil {
		return nil, f.updateErr
	}
	rec, ok := f.users[uid]
	if !ok {
		return nil, ErrAuthUserNotFound
	}
	// Extract deleted provider(s) from fbauth.UserToUpdate's formatted representation (its params map is unexported).
	if user != nil {
		rendered := fmt.Sprintf("%+v", user)
		for _, pid := range []string{authn.SignInProviderGoogle, authn.SignInProviderApple, authn.SignInProviderPassword} {
			if strings.Contains(rendered, pid) {
				f.deletedProv = append(f.deletedProv, pid)
				rec = recordWithoutProvider(rec, pid)
			}
		}
	}
	f.users[uid] = rec
	cp := *rec
	cp.ProviderUserInfo = append([]*fbauth.UserInfo(nil), rec.ProviderUserInfo...)
	return &cp, nil
}

func (f *fakeSignInMethodsAuth) RevokeRefreshTokens(_ context.Context, _ string) error {
	f.revokeCalls++
	return f.revokeErr
}

func (f *fakeSignInMethodsAuth) DeleteUser(_ context.Context, _ string) error { return nil }

// fakeSignInMethodsStore is an in-memory SignInMethodsStore for unit tests.
type fakeSignInMethodsStore struct {
	repo         *fakeRepo
	idem         map[string]string            // uid|rpc|key -> reqHash
	removeState  map[string]RemoveReplayState // uid|rpc|key -> state
	removeCounts map[string]int64             // uid -> count today
	applyCalls   int
	checkErr     error
}

func newFakeSignInMethodsStore(repo *fakeRepo) *fakeSignInMethodsStore {
	return &fakeSignInMethodsStore{
		repo:         repo,
		idem:         map[string]string{},
		removeState:  map[string]RemoveReplayState{},
		removeCounts: map[string]int64{},
	}
}

func (f *fakeSignInMethodsStore) ConfirmBaseline(_ context.Context, uid, idempotencyKey, reqHash string, _ time.Time, update func(*AuthBaseline) *AuthBaseline) (Profile, error) {
	k := uid + "|" + rpcConfirmSignInMethods + "|" + idempotencyKey
	if prev, ok := f.idem[k]; ok {
		if prev != reqHash {
			return Profile{}, ErrKeyReused
		}
		p, exists := f.repo.profiles[uid]
		if !exists {
			return Profile{}, ErrNotFound
		}
		return p, nil
	}
	p, ok := f.repo.profiles[uid]
	if !ok {
		return Profile{}, ErrNotFound
	}
	next := update(p.AuthBaseline())
	p.AuthBaselineEnc = encodeAuthBaseline(next)
	f.repo.profiles[uid] = p
	f.idem[k] = reqHash
	return p, nil
}

func (f *fakeSignInMethodsStore) CheckRemoveQuotaAndKey(_ context.Context, uid, idempotencyKey, reqHash string, now time.Time, dailyLimit int64) (RemoveReplayState, error) {
	if f.checkErr != nil {
		return RemoveStateNew, f.checkErr
	}
	k := uid + "|" + rpcRemoveSignInMethod + "|" + idempotencyKey
	if prev, ok := f.idem[k]; ok {
		if prev != reqHash {
			return RemoveStateNew, ErrKeyReused
		}
		if st, ok := f.removeState[k]; ok {
			return st, nil
		}
		return RemoveStateApplied, nil
	}
	if f.removeCounts[uid]+1 > dailyLimit {
		return RemoveStateNew, quota.ExceededError(quota.SignInMethodRemovals, now)
	}
	return RemoveStateNew, nil
}

func (f *fakeSignInMethodsStore) ApplyRemove(_ context.Context, uid, idempotencyKey, reqHash string, cut, now time.Time, dailyLimit int64, prune func(*AuthBaseline) *AuthBaseline) (Profile, RemoveReplayState, error) {
	f.applyCalls++
	k := uid + "|" + rpcRemoveSignInMethod + "|" + idempotencyKey
	if prev, ok := f.idem[k]; ok {
		if prev != reqHash {
			return Profile{}, RemoveStateNew, ErrKeyReused
		}
		p, exists := f.repo.profiles[uid]
		if !exists {
			return Profile{}, RemoveStateNew, ErrNotFound
		}
		st := f.removeState[k]
		if st == RemoveStateNew {
			st = RemoveStateApplied
		}
		return p, st, nil
	}
	p, ok := f.repo.profiles[uid]
	if !ok {
		return Profile{}, RemoveStateNew, ErrNotFound
	}
	if f.removeCounts[uid]+1 > dailyLimit {
		return Profile{}, RemoveStateNew, quota.ExceededError(quota.SignInMethodRemovals, now)
	}
	f.removeCounts[uid]++
	f.idem[k] = reqHash
	f.removeState[k] = RemoveStateApplied
	if cut.After(p.SessionsValidAfter) {
		p.SessionsValidAfter = cut
	}
	p.AuthBaselineEnc = encodeAuthBaseline(prune(p.AuthBaseline()))
	f.repo.profiles[uid] = p
	return p, RemoveStateApplied, nil
}

func (f *fakeSignInMethodsStore) MarkRemoveDone(_ context.Context, uid, idempotencyKey string) error {
	k := uid + "|" + rpcRemoveSignInMethod + "|" + idempotencyKey
	if _, ok := f.idem[k]; ok {
		f.removeState[k] = RemoveStateDone
	}
	return nil
}

func newSignInMethodsTestHarness(t *testing.T, flagOn bool, now time.Time) (*Server, *service, *fakeRepo, *fakeSignInMethodsAuth, *fakeSignInMethodsStore, *bytes.Buffer) {
	t.Helper()
	repo := newFakeRepo()
	cache := NewCache(time.Minute)
	auth := &fakeSignInMethodsAuth{users: map[string]*fbauth.UserRecord{}}
	st := newFakeSignInMethodsStore(repo)
	var logBuf bytes.Buffer
	log := slog.New(slog.NewJSONHandler(&logBuf, &slog.HandlerOptions{Level: slog.LevelDebug}))

	mode := flags.Off
	if flagOn {
		mode = flags.On
	}
	reg := flags.NewRegistry(flags.Spec{Name: SignInMethodsFlag, Mode: mode})

	svc := New(repo, cache, 7*24*time.Hour,
		WithFeatureFlags(reg),
		WithSignupAuth(auth, log),
		WithSignInMethodsStore(st, 10),
	).(*service)
	svc.now = func() time.Time { return now }
	svc.signup.notFound = func(err error) bool { return errors.Is(err, ErrAuthUserNotFound) }

	srv := NewServer(svc,
		WithFlagChecker(reg),
		WithReauthMaxAge(5*time.Minute),
		WithClock(func() time.Time { return now }),
	)
	return srv, svc, repo, auth, st, &logBuf
}

func TestListSignInMethods_FlagOff(t *testing.T) {
	now := time.Date(2026, 11, 29, 12, 0, 0, 0, time.UTC)
	srv, _, _, auth, _, _ := newSignInMethodsTestHarness(t, false, now)
	ctx := authn.WithClaims(context.Background(), authn.Claims{UID: "uid-1", SignInProvider: authn.SignInProviderGoogle, AuthTime: now})

	_, err := srv.ListSignInMethods(ctx, connect.NewRequest(&identityv1.ListSignInMethodsRequest{}))
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Reason != commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED || ae.Metadata["feature"] != SignInMethodsFlag {
		t.Fatalf("err = %v, want FEATURE_DISABLED feature=sign_in_methods", err)
	}
	if auth.getCalls != 0 {
		t.Fatalf("expected 0 Auth calls when flag off, got %d", auth.getCalls)
	}
}

func TestListSignInMethods_FiltersAndStates(t *testing.T) {
	now := time.Date(2026, 11, 29, 12, 0, 0, 0, time.UTC)
	srv, _, repo, auth, _, _ := newSignInMethodsTestHarness(t, true, now)
	const uid = "uid-list-1"
	repo.profiles[uid] = Profile{
		UserID: uid,
		Status: AccountStatusActive,
		AuthBaselineEnc: encodeAuthBaseline(&AuthBaseline{
			Subjects: map[string][]string{authn.SignInProviderGoogle: {sha256Hex("g-sub-1")}},
			Password: false,
			V:        AuthBaselineVersionV2,
		}),
	}
	auth.users[uid] = &fbauth.UserRecord{
		UserInfo: &fbauth.UserInfo{UID: uid, Email: "alice@example.com"},
		ProviderUserInfo: []*fbauth.UserInfo{
			{ProviderID: authn.SignInProviderGoogle, UID: "g-sub-1", Email: "alice@gmail.com"},
			{ProviderID: authn.SignInProviderApple, UID: "a-sub-thief", Email: "thief@privaterelay.appleid.com"},
			{ProviderID: authn.SignInProviderPassword, UID: "alice@example.com", Email: "alice@example.com"},
			{ProviderID: "phone", UID: "+15551234567"},
		},
	}
	ctx := authn.WithClaims(context.Background(), authn.Claims{
		UID:            uid,
		SignInProvider: authn.SignInProviderGoogle,
		Identities:     map[string][]string{authn.SignInProviderGoogle: {"g-sub-1"}},
		AuthTime:       now,
	})

	resp, err := srv.ListSignInMethods(ctx, connect.NewRequest(&identityv1.ListSignInMethodsRequest{}))
	if err != nil {
		t.Fatalf("ListSignInMethods err = %v", err)
	}
	if resp.Msg.GetNextCursor() != "" {
		t.Errorf("next_cursor = %q, want empty", resp.Msg.GetNextCursor())
	}
	methods := resp.Msg.GetMethods()
	if len(methods) != 3 {
		t.Fatalf("len(methods) = %d, want 3 (phone excluded): %+v", len(methods), methods)
	}
	// Google: confirmed, current, full email.
	if methods[0].ProviderId != "google.com" || methods[0].Email != "alice@gmail.com" ||
		methods[0].State != identityv1.SignInMethodState_SIGN_IN_METHOD_STATE_CONFIRMED || !methods[0].Current ||
		methods[0].MethodRef != MethodRef("google.com", "g-sub-1") {
		t.Errorf("methods[0] = %+v", methods[0])
	}
	// Apple: unconfirmed, not current, full email.
	if methods[1].ProviderId != "apple.com" || methods[1].Email != "thief@privaterelay.appleid.com" ||
		methods[1].State != identityv1.SignInMethodState_SIGN_IN_METHOD_STATE_UNCONFIRMED || methods[1].Current ||
		methods[1].MethodRef != MethodRef("apple.com", "a-sub-thief") {
		t.Errorf("methods[1] = %+v", methods[1])
	}
	// Password: v2 password=false => unconfirmed.
	if methods[2].ProviderId != "password" || methods[2].Email != "alice@example.com" ||
		methods[2].State != identityv1.SignInMethodState_SIGN_IN_METHOD_STATE_UNCONFIRMED || methods[2].Current ||
		methods[2].MethodRef != "password" {
		t.Errorf("methods[2] = %+v", methods[2])
	}
}

func TestConfirmSignInMethods_HappyPathAndErrors(t *testing.T) {
	now := time.Date(2026, 11, 29, 12, 0, 0, 0, time.UTC)
	srv, _, repo, auth, _, _ := newSignInMethodsTestHarness(t, true, now)
	const uid = "uid-confirm-1"
	repo.profiles[uid] = Profile{
		UserID: uid,
		Status: AccountStatusActive,
		AuthBaselineEnc: encodeAuthBaseline(&AuthBaseline{
			Subjects: map[string][]string{authn.SignInProviderGoogle: {sha256Hex("g-sub-1")}},
			Password: false,
			V:        AuthBaselineVersionV2,
		}),
	}
	auth.users[uid] = &fbauth.UserRecord{
		UserInfo: &fbauth.UserInfo{UID: uid, Email: "alice@example.com"},
		ProviderUserInfo: []*fbauth.UserInfo{
			{ProviderID: authn.SignInProviderGoogle, UID: "g-sub-1", Email: "alice@gmail.com"},
			{ProviderID: authn.SignInProviderApple, UID: "a-sub-2", Email: "alice@icloud.com"},
			{ProviderID: authn.SignInProviderPassword, UID: "alice@example.com", Email: "alice@example.com"},
		},
	}

	// 1. Stale sign-in => REAUTH_REQUIRED.
	staleCtx := authn.WithClaims(context.Background(), authn.Claims{
		UID: uid, SignInProvider: authn.SignInProviderGoogle,
		Identities: map[string][]string{authn.SignInProviderGoogle: {"g-sub-1"}},
		AuthTime:   now.Add(-10 * time.Minute),
	})
	_, err := srv.ConfirmSignInMethods(staleCtx, connect.NewRequest(&identityv1.ConfirmSignInMethodsRequest{
		IdempotencyKey: "confirm-key-stale-0001",
		MethodRefs:     []string{MethodRef("apple.com", "a-sub-2")},
	}))
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Reason != commonv1.ErrorReason_ERROR_REASON_REAUTH_REQUIRED {
		t.Fatalf("stale err = %v, want REAUTH_REQUIRED", err)
	}

	// 2. Unconfirmed caller => SIGN_IN_METHOD_UNCONFIRMED.
	unconfirmedCtx := authn.WithClaims(context.Background(), authn.Claims{
		UID: uid, SignInProvider: authn.SignInProviderApple,
		Identities: map[string][]string{authn.SignInProviderApple: {"a-sub-2"}},
		AuthTime:   now.Add(-1 * time.Minute),
	})
	_, err = srv.ConfirmSignInMethods(unconfirmedCtx, connect.NewRequest(&identityv1.ConfirmSignInMethodsRequest{
		IdempotencyKey: "confirm-key-unconf-001",
		MethodRefs:     []string{MethodRef("apple.com", "a-sub-2")},
	}))
	if !errors.As(err, &ae) || ae.Code != connect.CodeFailedPrecondition || ae.Reason != commonv1.ErrorReason_ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED {
		t.Fatalf("unconfirmed err = %v, want FAILED_PRECONDITION + SIGN_IN_METHOD_UNCONFIRMED", err)
	}

	// 3. Confirmed caller confirms Apple + ignores unknown ref.
	okCtx := authn.WithClaims(context.Background(), authn.Claims{
		UID: uid, SignInProvider: authn.SignInProviderGoogle,
		Identities: map[string][]string{authn.SignInProviderGoogle: {"g-sub-1"}},
		AuthTime:   now.Add(-1 * time.Minute),
	})
	resp, err := srv.ConfirmSignInMethods(okCtx, connect.NewRequest(&identityv1.ConfirmSignInMethodsRequest{
		IdempotencyKey: "confirm-key-valid-0001",
		MethodRefs:     []string{MethodRef("apple.com", "a-sub-2"), "apple.com:0000000000000000"},
	}))
	if err != nil {
		t.Fatalf("ConfirmSignInMethods err = %v", err)
	}
	b := repo.profiles[uid].AuthBaseline()
	if b == nil || !b.IsV2() || b.ConfirmedAt == nil || !b.TrustsFederatedSubject("apple.com", "a-sub-2") || b.Password {
		t.Fatalf("updated baseline = %+v", b)
	}
	if len(resp.Msg.GetMethods()) != 3 || resp.Msg.GetMethods()[1].State != identityv1.SignInMethodState_SIGN_IN_METHOD_STATE_CONFIRMED {
		t.Fatalf("methods = %+v, want apple confirmed", resp.Msg.GetMethods())
	}

	// 4. Reusing same idempotency_key with different refs => IDEMPOTENCY_KEY_REUSED.
	_, err = srv.ConfirmSignInMethods(okCtx, connect.NewRequest(&identityv1.ConfirmSignInMethodsRequest{
		IdempotencyKey: "confirm-key-valid-0001",
		MethodRefs:     []string{"password"},
	}))
	if !errors.As(err, &ae) || ae.Reason != commonv1.ErrorReason_ERROR_REASON_IDEMPOTENCY_KEY_REUSED {
		t.Fatalf("key reuse err = %v, want IDEMPOTENCY_KEY_REUSED", err)
	}
}

func TestRemoveSignInMethod_HappyPathRetryAndQuota(t *testing.T) {
	now := time.Date(2026, 11, 29, 12, 0, 0, 0, time.UTC)
	srv, _, repo, auth, st, _ := newSignInMethodsTestHarness(t, true, now)
	const uid = "uid-rem-1"
	appleRef := MethodRef("apple.com", "a-sub-thief")
	googleRef := MethodRef("google.com", "g-sub-1")
	authTime := now.Add(-1 * time.Minute)

	repo.profiles[uid] = Profile{
		UserID: uid,
		Status: AccountStatusActive,
		AuthBaselineEnc: encodeAuthBaseline(&AuthBaseline{
			Subjects: map[string][]string{
				authn.SignInProviderGoogle: {sha256Hex("g-sub-1")},
				authn.SignInProviderApple:  {sha256Hex("a-sub-thief")},
			},
			V: AuthBaselineVersionV2,
		}),
	}
	auth.users[uid] = &fbauth.UserRecord{
		UserInfo: &fbauth.UserInfo{UID: uid, Email: "alice@gmail.com"},
		ProviderUserInfo: []*fbauth.UserInfo{
			{ProviderID: authn.SignInProviderGoogle, UID: "g-sub-1", Email: "alice@gmail.com"},
			{ProviderID: authn.SignInProviderApple, UID: "a-sub-thief", Email: "thief@privaterelay.appleid.com"},
		},
	}
	ctx := authn.WithClaims(context.Background(), authn.Claims{
		UID:            uid,
		SignInProvider: authn.SignInProviderGoogle,
		Identities:     map[string][]string{authn.SignInProviderGoogle: {"g-sub-1"}},
		AuthTime:       authTime,
	})

	// Refusal: current method.
	_, err := srv.RemoveSignInMethod(ctx, connect.NewRequest(&identityv1.RemoveSignInMethodRequest{
		IdempotencyKey: "remove-current-key-001",
		MethodRef:      googleRef,
	}))
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != connect.CodeFailedPrecondition {
		t.Fatalf("remove current err = %v, want FAILED_PRECONDITION", err)
	}
	if auth.updateCalls != 0 || auth.revokeCalls != 0 {
		t.Fatalf("expected 0 Auth mutations on refusal, got update=%d revoke=%d", auth.updateCalls, auth.revokeCalls)
	}

	// Simulate RevokeRefreshTokens failing on first attempt, then succeeding on retry with same key.
	auth.revokeErr = errors.New("transient auth outage")
	_, err = srv.RemoveSignInMethod(ctx, connect.NewRequest(&identityv1.RemoveSignInMethodRequest{
		IdempotencyKey: "remove-apple-key-00001",
		MethodRef:      appleRef,
	}))
	if !errors.As(err, &ae) || ae.Code != connect.CodeUnavailable {
		t.Fatalf("first attempt err = %v, want UNAVAILABLE", err)
	}
	if auth.updateCalls != 1 || !slices.Equal(auth.deletedProv, []string{"apple.com"}) {
		t.Fatalf("expected 1 unlink of apple.com, got calls=%d deleted=%v", auth.updateCalls, auth.deletedProv)
	}
	if !repo.profiles[uid].SessionsValidAfter.Equal(authTime) {
		t.Fatalf("sessionsValidAfter = %v, want %v", repo.profiles[uid].SessionsValidAfter, authTime)
	}
	if repo.profiles[uid].AuthBaseline().TrustsFederatedSubject("apple.com", "a-sub-thief") {
		t.Fatal("removed apple subject must be pruned from baseline")
	}

	// Retry with same key after Auth recovers: method is already gone => skips UpdateUser, does not double-charge quota, revokes!
	auth.revokeErr = nil
	resp, err := srv.RemoveSignInMethod(ctx, connect.NewRequest(&identityv1.RemoveSignInMethodRequest{
		IdempotencyKey: "remove-apple-key-00001",
		MethodRef:      appleRef,
	}))
	if err != nil {
		t.Fatalf("retry err = %v", err)
	}
	if !resp.Msg.GetOtherSessionsEnded() {
		t.Error("other_sessions_ended = false, want true")
	}
	if len(resp.Msg.GetMethods()) != 1 || resp.Msg.GetMethods()[0].ProviderId != "google.com" {
		t.Fatalf("remaining methods = %+v, want only google.com", resp.Msg.GetMethods())
	}
	if auth.updateCalls != 1 {
		t.Errorf("retry must skip unlink when method already gone: updateCalls = %d, want 1", auth.updateCalls)
	}
	if auth.revokeCalls != 2 {
		t.Errorf("retry must run revoke again: revokeCalls = %d, want 2", auth.revokeCalls)
	}
	if st.removeCounts[uid] != 1 {
		t.Errorf("retry must not double-charge quota: removeCounts = %d, want 1", st.removeCounts[uid])
	}

	// Now only 1 method remains (google.com); trying to remove last method (even if caller switched provider) refuses.
	st.removeCounts[uid] = 10 // At daily cap 10/day.
	auth.users[uid].ProviderUserInfo = append(auth.users[uid].ProviderUserInfo,
		&fbauth.UserInfo{ProviderID: authn.SignInProviderPassword, UID: "alice@gmail.com", Email: "alice@gmail.com"},
	)
	_, err = srv.RemoveSignInMethod(ctx, connect.NewRequest(&identityv1.RemoveSignInMethodRequest{
		IdempotencyKey: "remove-quota-cap-00001",
		MethodRef:      "password",
	}))
	if !errors.As(err, &ae) || ae.Code != connect.CodeResourceExhausted || ae.Reason != commonv1.ErrorReason_ERROR_REASON_QUOTA_EXCEEDED || ae.Metadata["quota"] != string(quota.SignInMethodRemovals) {
		t.Fatalf("quota cap err = %v, want RESOURCE_EXHAUSTED + QUOTA_EXCEEDED signInMethodRemovals", err)
	}
	if auth.updateCalls != 1 {
		t.Errorf("over-quota request must not mutate Firebase Auth: updateCalls = %d, want 1", auth.updateCalls)
	}
}

func TestAuthAdmin_SignInMethods_C1AndC3(t *testing.T) {
	now := time.Date(2026, 11, 29, 12, 0, 0, 0, time.UTC)
	const (
		rawUID   = "uid-secret-raw-999"
		rawEmail = "victim-secret@example.com"
		rawSubG  = "google-raw-subject-12345"
		rawSubA  = "apple-raw-subject-67890"
	)
	baseProfile := Profile{
		UserID: rawUID,
		Status: AccountStatusActive,
		AuthBaselineEnc: encodeAuthBaseline(&AuthBaseline{
			Subjects: map[string][]string{authn.SignInProviderGoogle: {sha256Hex(rawSubG)}},
			V:        AuthBaselineVersionV2,
		}),
	}
	twoMethodRec := &fbauth.UserRecord{
		UserInfo: &fbauth.UserInfo{UID: rawUID, Email: rawEmail},
		ProviderUserInfo: []*fbauth.UserInfo{
			{ProviderID: authn.SignInProviderGoogle, UID: rawSubG, Email: rawEmail},
			{ProviderID: authn.SignInProviderApple, UID: rawSubA, Email: "thief-secret@icloud.com"},
		},
	}
	oneMethodRec := &fbauth.UserRecord{
		UserInfo: &fbauth.UserInfo{UID: rawUID, Email: rawEmail},
		ProviderUserInfo: []*fbauth.UserInfo{
			{ProviderID: authn.SignInProviderApple, UID: rawSubA, Email: "thief-secret@icloud.com"},
		},
	}
	recentClaims := authn.Claims{
		UID: rawUID, SignInProvider: authn.SignInProviderGoogle,
		Identities: map[string][]string{authn.SignInProviderGoogle: {rawSubG}},
		AuthTime:   now.Add(-time.Minute),
	}

	cases := []struct {
		name      string
		claims    authn.Claims
		rec       *fbauth.UserRecord
		methodRef string
	}{
		{"current method", recentClaims, twoMethodRec, MethodRef("google.com", rawSubG)},
		{"last method", recentClaims, oneMethodRec, MethodRef("apple.com", rawSubA)},
		{"not recent", authn.Claims{UID: rawUID, SignInProvider: authn.SignInProviderGoogle, Identities: map[string][]string{authn.SignInProviderGoogle: {rawSubG}}, AuthTime: now.Add(-10 * time.Minute)}, twoMethodRec, MethodRef("apple.com", rawSubA)},
		{"unconfirmed caller", authn.Claims{UID: rawUID, SignInProvider: authn.SignInProviderApple, Identities: map[string][]string{authn.SignInProviderApple: {rawSubA}}, AuthTime: now.Add(-time.Minute)}, twoMethodRec, MethodRef("google.com", rawSubG)},
		{"ref not present", recentClaims, twoMethodRec, "password"},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			var buf bytes.Buffer
			log := slog.New(slog.NewJSONHandler(&buf, &slog.HandlerOptions{Level: slog.LevelDebug}))
			a := newAuthAdmin(&fakeSignInMethodsAuth{}, log)
			ctx := authn.WithClaims(context.Background(), tc.claims)
			_, err := a.unlinkMethodTarget(ctx, rawUID, tc.claims, baseProfile, tc.rec, tc.methodRef, 5*time.Minute, now)
			if !errors.Is(err, ErrAuthAdminRefused) {
				t.Fatalf("err = %v, want ErrAuthAdminRefused", err)
			}
			logged := buf.String()
			lines := strings.Split(strings.TrimSpace(logged), "\n")
			if len(lines) != 1 {
				t.Fatalf("expected 1 C1/C3 log line, got %d:\n%s", len(lines), logged)
			}
			for _, secret := range []string{rawUID, rawEmail, rawSubG, rawSubA, "thief-secret@icloud.com"} {
				if strings.Contains(logged, secret) {
					t.Errorf("log leaked secret %q:\n%s", secret, logged)
				}
			}
			if !strings.Contains(logged, `"auth_admin_op":"unlink_method"`) || !strings.Contains(logged, `"account_job":"sign_in_methods"`) || !strings.Contains(logged, `"actor":"caller"`) {
				t.Errorf("missing C3 fields in log:\n%s", logged)
			}
		})
	}
}

func TestGetMe_SignInMethodsNeedReview(t *testing.T) {
	now := time.Date(2026, 11, 29, 12, 0, 0, 0, time.UTC)
	const uid = "uid-me-review"

	v2GoogleOnly := encodeAuthBaseline(&AuthBaseline{
		Subjects: map[string][]string{authn.SignInProviderGoogle: {sha256Hex("g-1")}},
		Password: false,
		V:        AuthBaselineVersionV2,
	})
	v1GoogleOnly := encodeAuthBaseline(&AuthBaseline{
		Subjects: map[string][]string{authn.SignInProviderGoogle: {sha256Hex("g-1")}},
		V:        AuthBaselineVersionV1,
	})

	tests := []struct {
		name        string
		flagOn      bool
		baselineEnc string
		claims      authn.Claims
		want        bool
	}{
		{
			name:        "flag off always false even with unconfirmed apple identity",
			flagOn:      false,
			baselineEnc: v2GoogleOnly,
			claims: authn.Claims{
				UID: uid, SignInProvider: authn.SignInProviderGoogle,
				Identities: map[string][]string{authn.SignInProviderGoogle: {"g-1"}, authn.SignInProviderApple: {"a-thief"}},
			},
			want: false,
		},
		{
			name:        "flag on, nil baseline fails open",
			flagOn:      true,
			baselineEnc: "",
			claims: authn.Claims{
				UID: uid, SignInProvider: authn.SignInProviderGoogle,
				Identities: map[string][]string{authn.SignInProviderGoogle: {"g-1"}, authn.SignInProviderApple: {"a-thief"}},
			},
			want: false,
		},
		{
			name:        "flag on, all federated confirmed and signed in with google (password false not visible)",
			flagOn:      true,
			baselineEnc: v2GoogleOnly,
			claims: authn.Claims{
				UID: uid, SignInProvider: authn.SignInProviderGoogle,
				Identities: map[string][]string{authn.SignInProviderGoogle: {"g-1"}},
			},
			want: false,
		},
		{
			name:        "flag on, unconfirmed apple identity in token triggers review",
			flagOn:      true,
			baselineEnc: v2GoogleOnly,
			claims: authn.Claims{
				UID: uid, SignInProvider: authn.SignInProviderGoogle,
				Identities: map[string][]string{authn.SignInProviderGoogle: {"g-1"}, authn.SignInProviderApple: {"a-thief"}},
			},
			want: true,
		},
		{
			name:        "flag on, password sign-in with v2 password=false triggers review",
			flagOn:      true,
			baselineEnc: v2GoogleOnly,
			claims: authn.Claims{
				UID: uid, SignInProvider: authn.SignInProviderPassword,
			},
			want: true,
		},
		{
			name:        "flag on, password sign-in with v1 baseline trusts password",
			flagOn:      true,
			baselineEnc: v1GoogleOnly,
			claims: authn.Claims{
				UID: uid, SignInProvider: authn.SignInProviderPassword,
			},
			want: false,
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			srv, _, repo, _, _, _ := newSignInMethodsTestHarness(t, tc.flagOn, now)
			repo.profiles[uid] = Profile{UserID: uid, Status: AccountStatusActive, AuthBaselineEnc: tc.baselineEnc}
			ctx := authn.WithClaims(context.Background(), tc.claims)
			resp, err := srv.GetMe(ctx, connect.NewRequest(&identityv1.GetMeRequest{}))
			if err != nil {
				t.Fatalf("GetMe err = %v", err)
			}
			if resp.Msg.GetSignInMethodsNeedReview() != tc.want {
				t.Errorf("sign_in_methods_need_review = %v, want %v", resp.Msg.GetSignInMethodsNeedReview(), tc.want)
			}
		})
	}
}

func TestSignInMethods_NilBaselineSeedsFromRecord(t *testing.T) {
	now := time.Date(2026, 11, 29, 12, 0, 0, 0, time.UTC)
	const uid = "uid-pre700-nil"
	authTime := now.Add(-time.Minute)

	// 1. ConfirmSignInMethods with nil baseline and empty/partial refs must preserve caller's linked methods.
	t.Run("ConfirmSignInMethods preserves linked methods when baseline is nil", func(t *testing.T) {
		srv, _, repo, auth, _, _ := newSignInMethodsTestHarness(t, true, now)
		repo.profiles[uid] = Profile{UserID: uid, Status: AccountStatusActive, AuthBaselineEnc: ""}
		auth.users[uid] = &fbauth.UserRecord{
			UserInfo: &fbauth.UserInfo{UID: uid, Email: "alice@example.com"},
			ProviderUserInfo: []*fbauth.UserInfo{
				{ProviderID: authn.SignInProviderGoogle, UID: "g-sub-1", Email: "alice@gmail.com"},
				{ProviderID: authn.SignInProviderPassword, UID: "alice@example.com", Email: "alice@example.com"},
			},
		}
		ctx := authn.WithClaims(context.Background(), authn.Claims{
			UID: uid, SignInProvider: authn.SignInProviderGoogle,
			Identities: map[string][]string{authn.SignInProviderGoogle: {"g-sub-1"}},
			AuthTime:   authTime,
		})
		resp, err := srv.ConfirmSignInMethods(ctx, connect.NewRequest(&identityv1.ConfirmSignInMethodsRequest{
			IdempotencyKey: "confirm-nil-base-00001",
			MethodRefs:     nil,
		}))
		if err != nil {
			t.Fatalf("ConfirmSignInMethods err = %v", err)
		}
		b := repo.profiles[uid].AuthBaseline()
		if b == nil || !b.IsV2() || b.ConfirmedAt == nil || !b.TrustsFederatedSubject("google.com", "g-sub-1") || !b.TrustsPassword() {
			t.Fatalf("baseline = %+v, want v2 trusting google.com + password", b)
		}
		for _, m := range resp.Msg.GetMethods() {
			if m.GetState() != identityv1.SignInMethodState_SIGN_IN_METHOD_STATE_CONFIRMED {
				t.Errorf("method %s state = %v, want CONFIRMED", m.GetProviderId(), m.GetState())
			}
		}
	})

	// 2. RemoveSignInMethod with nil baseline must keep the caller's own method trusted and prune only the removed one.
	t.Run("RemoveSignInMethod preserves caller method when baseline is nil", func(t *testing.T) {
		srv, _, repo, auth, _, _ := newSignInMethodsTestHarness(t, true, now)
		repo.profiles[uid] = Profile{UserID: uid, Status: AccountStatusActive, AuthBaselineEnc: ""}
		auth.users[uid] = &fbauth.UserRecord{
			UserInfo: &fbauth.UserInfo{UID: uid, Email: "alice@example.com"},
			ProviderUserInfo: []*fbauth.UserInfo{
				{ProviderID: authn.SignInProviderGoogle, UID: "g-sub-1", Email: "alice@gmail.com"},
				{ProviderID: authn.SignInProviderApple, UID: "a-sub-2", Email: "alice@icloud.com"},
			},
		}
		ctx := authn.WithClaims(context.Background(), authn.Claims{
			UID: uid, SignInProvider: authn.SignInProviderGoogle,
			Identities: map[string][]string{authn.SignInProviderGoogle: {"g-sub-1"}},
			AuthTime:   authTime,
		})
		resp, err := srv.RemoveSignInMethod(ctx, connect.NewRequest(&identityv1.RemoveSignInMethodRequest{
			IdempotencyKey: "remove-nil-base-000001",
			MethodRef:      MethodRef("apple.com", "a-sub-2"),
		}))
		if err != nil {
			t.Fatalf("RemoveSignInMethod err = %v", err)
		}
		b := repo.profiles[uid].AuthBaseline()
		if b == nil || !b.IsV2() || b.ConfirmedAt == nil {
			t.Fatalf("baseline = %+v, want v2 with confirmedAt", b)
		}
		if !b.TrustsFederatedSubject("google.com", "g-sub-1") {
			t.Fatal("caller's google.com method was dropped from baseline (self-lockout)")
		}
		if b.TrustsFederatedSubject("apple.com", "a-sub-2") {
			t.Fatal("removed apple.com method must not be trusted in baseline")
		}
		if len(resp.Msg.GetMethods()) != 1 || resp.Msg.GetMethods()[0].GetState() != identityv1.SignInMethodState_SIGN_IN_METHOD_STATE_CONFIRMED {
			t.Fatalf("remaining methods = %+v, want confirmed google.com", resp.Msg.GetMethods())
		}
	})
}

func TestRemoveSignInMethod_PreChecksBeforeAuthAndRedactsErrors(t *testing.T) {
	now := time.Date(2026, 11, 29, 12, 0, 0, 0, time.UTC)
	const uid = "uid-secret-precheck-42"
	authTime := now.Add(-time.Minute)
	ctx := authn.WithClaims(context.Background(), authn.Claims{
		UID: uid, SignInProvider: authn.SignInProviderGoogle,
		Identities: map[string][]string{authn.SignInProviderGoogle: {"g-sub-1"}},
		AuthTime:   authTime,
	})
	baseProfile := Profile{
		UserID: uid, Status: AccountStatusActive,
		AuthBaselineEnc: encodeAuthBaseline(&AuthBaseline{
			Subjects: map[string][]string{authn.SignInProviderGoogle: {sha256Hex("g-sub-1")}},
			V:        AuthBaselineVersionV2,
		}),
	}

	t.Run("over quota rejects before Auth GetUser", func(t *testing.T) {
		srv, _, repo, auth, st, _ := newSignInMethodsTestHarness(t, true, now)
		repo.profiles[uid] = baseProfile
		st.removeCounts[uid] = 10
		_, err := srv.RemoveSignInMethod(ctx, connect.NewRequest(&identityv1.RemoveSignInMethodRequest{
			IdempotencyKey: "remove-over-quota-0001",
			MethodRef:      "password",
		}))
		var ae *apierr.Error
		if !errors.As(err, &ae) || ae.Reason != commonv1.ErrorReason_ERROR_REASON_QUOTA_EXCEEDED {
			t.Fatalf("err = %v, want QUOTA_EXCEEDED", err)
		}
		if auth.getCalls != 0 || auth.updateCalls != 0 {
			t.Fatalf("expected 0 Auth calls when over quota, got get=%d update=%d", auth.getCalls, auth.updateCalls)
		}
	})

	t.Run("reused idempotency key rejects before Auth GetUser", func(t *testing.T) {
		srv, _, repo, auth, st, _ := newSignInMethodsTestHarness(t, true, now)
		repo.profiles[uid] = baseProfile
		st.idem[uid+"|"+rpcRemoveSignInMethod+"|remove-reused-key-0001"] = "different-hash"
		_, err := srv.RemoveSignInMethod(ctx, connect.NewRequest(&identityv1.RemoveSignInMethodRequest{
			IdempotencyKey: "remove-reused-key-0001",
			MethodRef:      "password",
		}))
		var ae *apierr.Error
		if !errors.As(err, &ae) || ae.Reason != commonv1.ErrorReason_ERROR_REASON_IDEMPOTENCY_KEY_REUSED {
			t.Fatalf("err = %v, want IDEMPOTENCY_KEY_REUSED", err)
		}
		if auth.getCalls != 0 || auth.updateCalls != 0 {
			t.Fatalf("expected 0 Auth calls on reused key, got get=%d update=%d", auth.getCalls, auth.updateCalls)
		}
	})

	t.Run("non-apierr from CheckRemoveQuotaAndKey is redacted", func(t *testing.T) {
		srv, _, repo, auth, st, _ := newSignInMethodsTestHarness(t, true, now)
		repo.profiles[uid] = baseProfile
		st.checkErr = errors.New("firestore backend error on users/" + uid)
		_, err := srv.RemoveSignInMethod(ctx, connect.NewRequest(&identityv1.RemoveSignInMethodRequest{
			IdempotencyKey: "remove-check-err-00001",
			MethodRef:      "password",
		}))
		if err == nil {
			t.Fatal("expected error")
		}
		if strings.Contains(err.Error(), uid) {
			t.Errorf("error leaked raw uid: %v", err)
		}
		if auth.getCalls != 0 {
			t.Errorf("expected 0 Auth calls on store error, got %d", auth.getCalls)
		}
	})
}

// Without metadata "reason" the app reads FAILED_PRECONDITION as "create your profile first".
func TestRemoveSignInMethod_RefusalNamesItsReason(t *testing.T) {
	now := time.Date(2026, 11, 29, 12, 0, 0, 0, time.UTC)
	const uid = "uid-refusal-1"
	srv, _, repo, _, _, _ := newSignInMethodsTestHarness(t, true, now)
	repo.profiles[uid] = Profile{UserID: uid, Status: AccountStatusActive, AuthBaselineEnc: encodeAuthBaseline(&AuthBaseline{
		Subjects: map[string][]string{authn.SignInProviderGoogle: {sha256Hex("g-sub-1")}}, V: AuthBaselineVersionV2,
	})}
	ctx := authn.WithClaims(context.Background(), authn.Claims{
		UID: uid, SignInProvider: authn.SignInProviderGoogle,
		Identities: map[string][]string{authn.SignInProviderGoogle: {"g-sub-1"}}, AuthTime: now.Add(-time.Minute),
	})
	_, err := srv.RemoveSignInMethod(ctx, connect.NewRequest(&identityv1.RemoveSignInMethodRequest{
		IdempotencyKey: "remove-refusal-000001", MethodRef: MethodRef(authn.SignInProviderGoogle, "g-sub-1"),
	}))
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != connect.CodeFailedPrecondition || ae.Metadata["reason"] != "current_method" {
		t.Fatalf("err = %+v, want FAILED_PRECONDITION reason=current_method", err)
	}
}

func TestConfirmSignInMethods_BoundsMethodRefs(t *testing.T) {
	now := time.Date(2026, 11, 29, 12, 0, 0, 0, time.UTC)
	srv, _, _, auth, _, _ := newSignInMethodsTestHarness(t, true, now)
	ctx := authn.WithClaims(context.Background(), authn.Claims{
		UID: "uid-bound-1", SignInProvider: authn.SignInProviderGoogle, AuthTime: now.Add(-time.Minute),
	})
	refs := make([]string, 17)
	for i := range refs {
		refs[i] = "password"
	}
	_, err := srv.ConfirmSignInMethods(ctx, connect.NewRequest(&identityv1.ConfirmSignInMethodsRequest{
		IdempotencyKey: "confirm-too-many-00001",
		MethodRefs:     refs,
	}))
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != connect.CodeInvalidArgument || ae.Reason != commonv1.ErrorReason_ERROR_REASON_VALIDATION || ae.Metadata["field"] != "method_refs" {
		t.Fatalf("err = %v, want INVALID_ARGUMENT + VALIDATION field=method_refs", err)
	}
	if auth.getCalls != 0 {
		t.Fatalf("expected 0 Auth calls, got %d", auth.getCalls)
	}
}

func TestRemoveSignInMethod_ReplaySkipsUnlinkWriteAndRevoke(t *testing.T) {
	now := time.Date(2026, 11, 29, 12, 0, 0, 0, time.UTC)
	srv, svc, repo, auth, st, _ := newSignInMethodsTestHarness(t, true, now)
	push := &fakePushDrops{err: errors.New("push store down")}
	svc.push = push
	uid := "uid-replay-1"
	googleSub := "gsub-replay-1"
	confirmedAt := now.Add(-time.Hour)
	repo.profiles[uid] = Profile{
		UserID: uid,
		Status: AccountStatusActive,
		AuthBaselineEnc: encodeAuthBaseline(&AuthBaseline{
			V: AuthBaselineVersionV2, ConfirmedAt: &confirmedAt, Password: true,
			Subjects: map[string][]string{authn.SignInProviderGoogle: {sha256Hex(googleSub)}},
		}),
	}
	auth.users[uid] = &fbauth.UserRecord{
		UserInfo: &fbauth.UserInfo{UID: uid, Email: "u@example.com"},
		ProviderUserInfo: []*fbauth.UserInfo{
			{ProviderID: authn.SignInProviderGoogle, UID: googleSub, Email: "u@example.com"},
			{ProviderID: authn.SignInProviderPassword, UID: "u@example.com", Email: "u@example.com"},
		},
	}
	ctx := authn.WithClaims(context.Background(), authn.Claims{
		UID: uid, SignInProvider: authn.SignInProviderGoogle, AuthTime: now.Add(-time.Minute),
		Identities: map[string][]string{authn.SignInProviderGoogle: {googleSub}},
	})
	key := "remove-replay-key-0001"

	// First attempt: ApplyRemove succeeds, RevokeSessionsAt fails -> state remains "applied".
	auth.revokeErr = errors.New("transient revoke outage")
	if _, err := srv.RemoveSignInMethod(ctx, connect.NewRequest(&identityv1.RemoveSignInMethodRequest{
		IdempotencyKey: key, MethodRef: "password",
	})); err == nil {
		t.Fatal("expected error when revoke fails")
	}
	if auth.updateCalls != 1 || st.applyCalls != 1 || auth.revokeCalls != 1 {
		t.Fatalf("after first attempt: update=%d apply=%d revoke=%d, want 1,1,1", auth.updateCalls, st.applyCalls, auth.revokeCalls)
	}

	// Simulate user re-linking password before replay.
	auth.users[uid].ProviderUserInfo = append(auth.users[uid].ProviderUserInfo,
		&fbauth.UserInfo{ProviderID: authn.SignInProviderPassword, UID: "u@example.com", Email: "u@example.com"})

	// Second attempt (state == "applied"): must NOT unlink or re-run ApplyRemove; only retries RevokeSessionsAt and marks "done".
	auth.revokeErr = nil
	if len(push.calls) != 0 {
		t.Fatalf("push dropped %v before the revoke succeeded", push.calls)
	}
	// The ended sessions' push registrations go too; a failed drop fails the attempt and leaves it "applied".
	if _, err := srv.RemoveSignInMethod(ctx, connect.NewRequest(&identityv1.RemoveSignInMethodRequest{
		IdempotencyKey: key, MethodRef: "password",
	})); err == nil {
		t.Fatal("expected error when the push drop fails")
	}
	push.err = nil
	auth.revokeCalls = 1 // the attempts below are counted from the first one
	if _, err := srv.RemoveSignInMethod(ctx, connect.NewRequest(&identityv1.RemoveSignInMethodRequest{
		IdempotencyKey: key, MethodRef: "password",
	})); err != nil {
		t.Fatalf("applied replay failed: %v", err)
	}
	if auth.updateCalls != 1 || st.applyCalls != 1 || auth.revokeCalls != 2 {
		t.Fatalf("after applied replay: update=%d apply=%d revoke=%d, want 1,1,2", auth.updateCalls, st.applyCalls, auth.revokeCalls)
	}

	// Third attempt (state == "done"): must NOT unlink, apply, or revoke.
	if _, err := srv.RemoveSignInMethod(ctx, connect.NewRequest(&identityv1.RemoveSignInMethodRequest{
		IdempotencyKey: key, MethodRef: "password",
	})); err != nil {
		t.Fatalf("done replay failed: %v", err)
	}
	if auth.updateCalls != 1 || st.applyCalls != 1 || auth.revokeCalls != 2 {
		t.Fatalf("after done replay: update=%d apply=%d revoke=%d, want 1,1,2", auth.updateCalls, st.applyCalls, auth.revokeCalls)
	}
	want := fmt.Sprintf("%s before %d", uid, now.Add(-time.Minute).Unix())
	if !slices.Equal(push.calls, []string{want, want}) {
		t.Fatalf("push drops = %v, want %q twice", push.calls, want)
	}
}
