package identity

import (
	"context"
	"errors"
	"testing"
	"time"

	fbauth "firebase.google.com/go/v4/auth"
)

func tokenValidityRig(t *testing.T) (*service, *fakeRepo, *fakeAuthClient, *opLog) {
	t.Helper()
	repo := newFakeRepo()
	log := &opLog{}
	auth := newFakeAuthClient(log)
	s := newTestService(repo)
	s.signup = newAuthAdmin(auth, nil)
	s.signup.notFound = func(err error) bool { return errors.Is(err, errFakeUserNotFound) }
	s.sessionAuth = s.signup
	return s, repo, auth, log
}

func countOps(l *opLog, op string) int {
	l.mu.Lock()
	defer l.mu.Unlock()
	n := 0
	for _, o := range l.ops {
		if o == op {
			n++
		}
	}
	return n
}

// TestTokenValidity_ReadsAuthAndCut: tokensValidAfter and disabled come from the Auth record, the session cut from
// users/{uid}; a missing profile is no cut, not an error.
func TestTokenValidity_ReadsAuthAndCut(t *testing.T) {
	ctx := context.Background()
	s, repo, auth, _ := tokenValidityRig(t)
	validAfter := cutT1
	auth.users["u1"] = &fbauth.UserRecord{UserInfo: &fbauth.UserInfo{UID: "u1"}, TokensValidAfterMillis: validAfter.UnixMilli()}
	repo.profiles["u1"] = Profile{UserID: "u1", Status: AccountStatusActive, SessionsValidAfter: cutT0}

	v, err := s.TokenValidity(ctx, "u1", true)
	if err != nil {
		t.Fatal(err)
	}
	if !v.ValidAfter.Equal(validAfter) || v.Disabled || !v.SessionsValidAfter.Equal(cutT0) {
		t.Fatalf("TokenValidity = %+v, want validAfter %v, cut %v, enabled", v, validAfter, cutT0)
	}

	v, err = s.TokenValidity(ctx, "no-profile", true)
	if err != nil {
		t.Fatalf("missing profile: %v", err)
	}
	if v.Disabled || !v.SessionsValidAfter.IsZero() {
		t.Fatalf("missing profile = %+v, want enabled with no cut", v)
	}
}

// TestTokenValidity_DisabledOrMissingUser: a disabled or deleted Auth user reads as disabled (revoked).
func TestTokenValidity_DisabledOrMissingUser(t *testing.T) {
	ctx := context.Background()
	s, _, auth, _ := tokenValidityRig(t)
	auth.users["off"] = &fbauth.UserRecord{UserInfo: &fbauth.UserInfo{UID: "off"}, Disabled: true}
	if v, err := s.TokenValidity(ctx, "off", true); err != nil || !v.Disabled {
		t.Fatalf("disabled user = %+v, %v; want Disabled", v, err)
	}
	auth.missing = true
	if v, err := s.TokenValidity(ctx, "gone", true); err != nil || !v.Disabled {
		t.Fatalf("missing user = %+v, %v; want Disabled", v, err)
	}
}

// TestTokenValidity_AuthErrorIsReturned: an Auth outage is an error (the interceptor decides open or closed), never a
// silent "valid".
func TestTokenValidity_AuthErrorIsReturned(t *testing.T) {
	s, _, auth, _ := tokenValidityRig(t)
	auth.err["GetUser"] = errors.New("auth down")
	if _, err := s.TokenValidity(context.Background(), "u1", true); err == nil {
		t.Fatal("TokenValidity with Auth down = nil error, want an error")
	}
}

// TestTokenValidity_CacheOnlyForNonFresh: a cached read reuses the Auth answer; a fresh read always asks Auth again.
func TestTokenValidity_CacheOnlyForNonFresh(t *testing.T) {
	ctx := context.Background()
	s, repo, _, log := tokenValidityRig(t)
	repo.profiles["u1"] = Profile{UserID: "u1", Status: AccountStatusActive}

	for range 3 {
		if _, err := s.TokenValidity(ctx, "u1", false); err != nil {
			t.Fatal(err)
		}
	}
	if n := countOps(log, "auth.GetUser"); n != 1 {
		t.Fatalf("cached reads: GetUser calls = %d, want 1", n)
	}
	for range 2 {
		if _, err := s.TokenValidity(ctx, "u1", true); err != nil {
			t.Fatal(err)
		}
	}
	if n := countOps(log, "auth.GetUser"); n != 3 {
		t.Fatalf("fresh reads: GetUser calls = %d, want 3", n)
	}
}

// TestTokenValidity_FreshReadsTheCutUncached: the fresh path reads users/{uid} past the profile cache, so a cut another
// instance just wrote is seen.
func TestTokenValidity_FreshReadsTheCutUncached(t *testing.T) {
	ctx := context.Background()
	s, repo, _, _ := tokenValidityRig(t)
	repo.profiles["u1"] = Profile{UserID: "u1", Status: AccountStatusActive}
	if _, err := s.getProfileCached(ctx, "u1"); err != nil { // warm the cache with no cut
		t.Fatal(err)
	}
	p := repo.profiles["u1"]
	p.SessionsValidAfter = cutT2 // "another instance" writes a cut
	repo.profiles["u1"] = p

	v, err := s.TokenValidity(ctx, "u1", true)
	if err != nil {
		t.Fatal(err)
	}
	if !v.SessionsValidAfter.Equal(cutT2) {
		t.Fatalf("fresh cut = %v, want %v (uncached)", v.SessionsValidAfter, cutT2)
	}
}

// TestTokenValidity_NoAuthWired: a service without the Auth client cannot vouch for a token.
func TestTokenValidity_NoAuthWired(t *testing.T) {
	s := newTestService(newFakeRepo())
	if _, err := s.TokenValidity(context.Background(), "u1", true); !errors.Is(err, ErrNoRevocationAuth) {
		t.Fatalf("err = %v, want ErrNoRevocationAuth", err)
	}
}

// TestEndOtherSessions_AdvancesTheCut: the cut moves to the caller's auth_time (never back) and the call is idempotent.
func TestEndOtherSessions_AdvancesTheCut(t *testing.T) {
	ctx := context.Background()
	s, repo, _, log := tokenValidityRig(t)
	repo.profiles["u1"] = Profile{UserID: "u1", Status: AccountStatusActive, SessionsValidAfter: cutT0}

	cut, err := s.EndOtherSessions(ctx, "u1", cutT1, EndSessionsReasonPasswordChanged)
	if err != nil {
		t.Fatal(err)
	}
	if !cut.Equal(cutT1) || !repo.profiles["u1"].SessionsValidAfter.Equal(cutT1) {
		t.Fatalf("cut = %v, stored %v; want %v", cut, repo.profiles["u1"].SessionsValidAfter, cutT1)
	}
	// An older auth_time never moves it back.
	if cut, err = s.EndOtherSessions(ctx, "u1", cutT0, EndSessionsReasonUserRequested); err != nil || !cut.Equal(cutT1) {
		t.Fatalf("older auth_time: cut = %v, %v; want %v", cut, err, cutT1)
	}
	if repo.cutWrites != 1 {
		t.Fatalf("writes = %d, want 1", repo.cutWrites)
	}
	// No refresh-token revoke: Firebase's password change already did it.
	if n := countOps(log, "auth.RevokeRefreshTokens"); n != 0 {
		t.Fatalf("RevokeRefreshTokens calls = %d, want 0", n)
	}
}

// TestEndOtherSessions_InvalidatesTheCache: this instance enforces the new cut at once.
func TestEndOtherSessions_InvalidatesTheCache(t *testing.T) {
	ctx := context.Background()
	s, repo, _, _ := tokenValidityRig(t)
	repo.profiles["u1"] = Profile{UserID: "u1", Status: AccountStatusActive}
	if _, err := s.SessionsValidAfter(ctx, "u1"); err != nil {
		t.Fatal(err)
	}
	if _, err := s.EndOtherSessions(ctx, "u1", cutT1, EndSessionsReasonPasswordChanged); err != nil {
		t.Fatal(err)
	}
	if got, err := s.SessionsValidAfter(ctx, "u1"); err != nil || !got.Equal(cutT1) {
		t.Fatalf("SessionsValidAfter after = %v, %v; want %v", got, err, cutT1)
	}
}

// TestEndOtherSessions_Errors: no auth_time is REAUTH_REQUIRED; a missing profile is NOT_FOUND; a store error is returned.
func TestEndOtherSessions_Errors(t *testing.T) {
	ctx := context.Background()
	s, repo, _, _ := tokenValidityRig(t)
	if _, err := s.EndOtherSessions(ctx, "u1", time.Time{}, EndSessionsReasonUnspecified); err == nil {
		t.Fatal("zero auth_time accepted")
	}
	if _, err := s.EndOtherSessions(ctx, "nobody", cutT1, EndSessionsReasonUnspecified); err == nil {
		t.Fatal("missing profile accepted")
	}
	repo.profiles["u1"] = Profile{UserID: "u1", Status: AccountStatusActive}
	repo.cutErr = errors.New("firestore down")
	if _, err := s.EndOtherSessions(ctx, "u1", cutT1, EndSessionsReasonUnspecified); err == nil {
		t.Fatal("store error swallowed")
	}
}

// TestTokenValidity_DeletionPending: a fresh read reports a DELETING profile even once the deletion job has disabled the
// Auth user (the revocation check lets a DeleteAccount replay through on it); an ACTIVE profile and a cached read of a
// disabled user do not.
func TestTokenValidity_DeletionPending(t *testing.T) {
	ctx := context.Background()
	s, repo, auth, _ := tokenValidityRig(t)
	auth.users["del"] = &fbauth.UserRecord{UserInfo: &fbauth.UserInfo{UID: "del"}, Disabled: true, TokensValidAfterMillis: cutT1.UnixMilli()}
	repo.profiles["del"] = Profile{UserID: "del", Status: AccountStatusDeleting}
	v, err := s.TokenValidity(ctx, "del", true)
	if err != nil || !v.Disabled || !v.DeletionPending {
		t.Fatalf("deleting + disabled = %+v, %v; want Disabled and DeletionPending", v, err)
	}
	if v, err := s.TokenValidity(ctx, "del", false); err != nil || !v.Disabled || v.DeletionPending {
		t.Fatalf("cached read = %+v, %v; want Disabled without DeletionPending", v, err)
	}

	auth.users["act"] = &fbauth.UserRecord{UserInfo: &fbauth.UserInfo{UID: "act"}}
	repo.profiles["act"] = Profile{UserID: "act", Status: AccountStatusActive}
	if v, err := s.TokenValidity(ctx, "act", true); err != nil || v.DeletionPending {
		t.Fatalf("active = %+v, %v; want no DeletionPending", v, err)
	}
}
