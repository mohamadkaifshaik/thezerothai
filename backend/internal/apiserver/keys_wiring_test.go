package apiserver

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/internal/messaging"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// stubMessagingPermission answers every CanMessage with err.
type stubMessagingPermission struct {
	err error
	// shares and sharesErr answer SharesEncryptedConversation; the last arguments are recorded for the forwarding test.
	shares    bool
	sharesErr error
	gotCaller *string
	gotTarget *string
}

func (p stubMessagingPermission) CanMessage(context.Context, string, string) error { return p.err }

func (p stubMessagingPermission) SharesEncryptedConversation(_ context.Context, callerUID, targetUID string) (bool, error) {
	if p.gotCaller != nil {
		*p.gotCaller, *p.gotTarget = callerUID, targetUID
	}
	return p.shares, p.sharesErr
}

// TestKeysPermission_SharesEncryptedConversation: the adapter forwards the answer and the arguments unchanged, and wraps
// a failure (never false) so the original stays in the chain.
func TestKeysPermission_SharesEncryptedConversation(t *testing.T) {
	boom := errors.New("messaging: boom")
	for _, tc := range []struct {
		name      string
		shares    bool
		sharesErr error
	}{
		{"true", true, nil},
		{"false", false, nil},
		{"failure", false, boom},
	} {
		t.Run(tc.name, func(t *testing.T) {
			var caller, target string
			p := keysPermission{m: stubMessagingPermission{shares: tc.shares, sharesErr: tc.sharesErr, gotCaller: &caller, gotTarget: &target}}
			got, err := p.SharesEncryptedConversation(context.Background(), "uid-a", "uid-b")
			if got != tc.shares || caller != "uid-a" || target != "uid-b" {
				t.Fatalf("got %v from (%q, %q), want %v from (uid-a, uid-b)", got, caller, target, tc.shares)
			}
			if tc.sharesErr != nil && got {
				t.Fatalf("got true alongside the error %v, want false", err)
			}
			if tc.sharesErr == nil && err != nil {
				t.Fatalf("err = %v, want nil", err)
			}
			if tc.sharesErr != nil && (err == nil || !errors.Is(err, boom) || !strings.Contains(err.Error(), "keys: messaging shared conversation")) {
				t.Fatalf("err = %v, want a wrapped %v", err, boom)
			}
		})
	}
}

// TestNewKeysModule_RequiresConversationID: a nil conversation id function fails the wiring (keys never imports messaging,
// so the composition root injects messaging.ConversationID).
func TestNewKeysModule_RequiresConversationID(t *testing.T) {
	if _, err := newKeysModule(unusedKeysRepo{}, nil, stubMessagingPermission{}, nil, testClaimCaps(), keysLookupCap(4, 3, func(string) bool { return false }), testKeysReauth, stubCutter{}, nil, stubPush{}, stubGroupDevices{}, nil); err == nil {
		t.Fatal("a nil conversation id function was accepted")
	}
}

// testKeysReauth stands in for config.AccountDeleteReauthMaxAge.
const testKeysReauth = 5 * time.Minute

// TestNewKeysModule_RequiresReauthMaxAge: a zero reauth window fails the wiring (it would refuse every REMOTE removal).
func TestNewKeysModule_RequiresReauthMaxAge(t *testing.T) {
	lookup := keysLookupCap(4, 3, func(string) bool { return false })
	if _, err := newKeysModule(unusedKeysRepo{}, nil, stubMessagingPermission{}, messaging.ConversationID, testClaimCaps(), lookup, 0, stubCutter{}, nil, stubPush{}, stubGroupDevices{}, nil); err == nil {
		t.Fatal("a zero reauth max age was accepted")
	}
}

// stubCutter satisfies keys.SessionCutter, keys.SessionRevoker, and keys.SignInTrust for wiring tests that never cut.
type stubCutter struct{}

func (stubCutter) EndSessionsBefore(context.Context, string, time.Time) error { return nil }
func (stubCutter) RevokeSessionsAt(context.Context, string, time.Time) error  { return nil }
func (stubCutter) SignInMethodTrusted(context.Context) (bool, error)          { return true, nil }

// stubRevokes is identity.SessionRevokes answering err.
type stubRevokes struct{ err error }

func (r stubRevokes) RevokeSessionsAt(context.Context, string, time.Time) error { return r.err }

// stubSignInTrust is identity.SignInTrust answering trusted, err.
type stubSignInTrust struct {
	trusted bool
	err     error
	calls   int
}

func (s *stubSignInTrust) SignInMethodTrusted(context.Context) (bool, error) {
	s.calls++
	return s.trusted, s.err
}

// TestIdentityKeysSessions_MapsNoCut (H1 fix round 1): identity's "no cut to revoke for" reaches keys as its own
// sentinel, so the removal finishes; any other C1 refusal becomes keys' no-retry refusal; every other revoke error stays a
// plain error keys retries once inline.
func TestIdentityKeysSessions_MapsNoCut(t *testing.T) {
	refused := fmt.Errorf("%w: %w", identity.ErrNoSessionCut, identity.ErrAuthAdminRefused)
	down := errors.New("auth down")
	for _, tc := range []struct {
		name        string
		err         error
		wantNoCut   bool
		wantRefused bool
		wantErr     bool
	}{
		{"revoked", nil, false, false, false},
		{"no profile", identity.ErrNoSessionCut, true, false, true},
		{"cut cleared (a C1 refusal that is also no cut)", refused, true, false, true},
		{"any other refusal is keys' no-retry refusal", fmt.Errorf("x: %w", identity.ErrAuthAdminRefused), false, true, true},
		{"an Auth failure stays a plain error", down, false, false, true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			err := identityKeysSessions{revokes: stubRevokes{err: tc.err}}.RevokeSessionsAt(context.Background(), "u", time.Now())
			if (err != nil) != tc.wantErr || errors.Is(err, keys.ErrNoCutToRevoke) != tc.wantNoCut || errors.Is(err, keys.ErrRevokeRefused) != tc.wantRefused {
				t.Fatalf("err = %v; want error %v, ErrNoCutToRevoke %v, ErrRevokeRefused %v", err, tc.wantErr, tc.wantNoCut, tc.wantRefused)
			}
		})
	}
	if _, err := newIdentityKeysSessions(nil, nil, identity.SignInQuarantineMonitor, nil); err == nil {
		t.Error("a missing identity service was accepted")
	}
}

func TestIdentityKeysSessions_SignInMethodTrusted(t *testing.T) {
	ctx := authn.WithClaims(context.Background(), authn.Claims{
		UID:            "uid-trust-test",
		SignInProvider: authn.SignInProviderApple,
	})

	t.Run("missing claims fails closed", func(t *testing.T) {
		tr := &stubSignInTrust{trusted: true}
		s := identityKeysSessions{trust: tr, quarantineOn: func(string) bool { return true }, quarantineMode: identity.SignInQuarantineEnforce}
		ok, err := s.SignInMethodTrusted(context.Background())
		if err != nil || ok || tr.calls != 0 {
			t.Fatalf("got (%v, %v) calls=%d; want (false, nil) calls=0", ok, err, tr.calls)
		}
	})

	t.Run("flag off returns true without calling trust", func(t *testing.T) {
		tr := &stubSignInTrust{trusted: false}
		s := identityKeysSessions{trust: tr, quarantineOn: func(string) bool { return false }, quarantineMode: identity.SignInQuarantineEnforce}
		ok, err := s.SignInMethodTrusted(ctx)
		if err != nil || !ok || tr.calls != 0 {
			t.Fatalf("got (%v, %v) calls=%d; want (true, nil) calls=0", ok, err, tr.calls)
		}
	})

	t.Run("monitor mode logs WARN and returns true", func(t *testing.T) {
		var logs bytes.Buffer
		tr := &stubSignInTrust{trusted: false}
		s := identityKeysSessions{
			trust:          tr,
			quarantineOn:   func(string) bool { return true },
			quarantineMode: identity.SignInQuarantineMonitor,
			log:            slog.New(slog.NewJSONHandler(&logs, nil)),
		}
		ok, err := s.SignInMethodTrusted(ctx)
		if err != nil || !ok || tr.calls != 1 {
			t.Fatalf("got (%v, %v) calls=%d; want (true, nil) calls=1", ok, err, tr.calls)
		}
		if !strings.Contains(logs.String(), "sign_in_method_unconfirmed") || strings.Contains(logs.String(), "uid-trust-test") {
			t.Errorf("unexpected logs: %s", logs.String())
		}
	})

	t.Run("enforce mode logs WARN and returns false", func(t *testing.T) {
		var logs bytes.Buffer
		tr := &stubSignInTrust{trusted: false}
		s := identityKeysSessions{
			trust:          tr,
			quarantineOn:   func(string) bool { return true },
			quarantineMode: identity.SignInQuarantineEnforce,
			log:            slog.New(slog.NewJSONHandler(&logs, nil)),
		}
		ok, err := s.SignInMethodTrusted(ctx)
		if err != nil || ok || tr.calls != 1 {
			t.Fatalf("got (%v, %v) calls=%d; want (false, nil) calls=1", ok, err, tr.calls)
		}
		if !strings.Contains(logs.String(), "sign_in_method_unconfirmed") || !strings.Contains(logs.String(), `"mode":"enforce"`) {
			t.Errorf("unexpected logs: %s", logs.String())
		}
	})

	t.Run("trusted caller passes without logging", func(t *testing.T) {
		var logs bytes.Buffer
		tr := &stubSignInTrust{trusted: true}
		s := identityKeysSessions{
			trust:          tr,
			quarantineOn:   func(string) bool { return true },
			quarantineMode: identity.SignInQuarantineEnforce,
			log:            slog.New(slog.NewJSONHandler(&logs, nil)),
		}
		ok, err := s.SignInMethodTrusted(ctx)
		if err != nil || !ok || logs.Len() != 0 {
			t.Fatalf("got (%v, %v) logs=%q; want (true, nil) no logs", ok, err, logs.String())
		}
	})

	t.Run("error propagates", func(t *testing.T) {
		boom := errors.New("backend down")
		tr := &stubSignInTrust{err: boom}
		s := identityKeysSessions{
			trust:          tr,
			quarantineOn:   func(string) bool { return true },
			quarantineMode: identity.SignInQuarantineEnforce,
		}
		if _, err := s.SignInMethodTrusted(ctx); !errors.Is(err, boom) {
			t.Fatalf("err = %v, want %v", err, boom)
		}
	})
}

// TestSessionRevokeCutAgeCoversMarkTTL: identity never refuses a cut a live removal mark can still carry. The limit
// must be at least keys.RemovalMarkTTL (identity adds the reauth window and the TTL deletion lag on top).
func TestSessionRevokeCutAgeCoversMarkTTL(t *testing.T) {
	if identity.MaxSessionRevokeCutAge < keys.RemovalMarkTTL {
		t.Fatalf("identity.MaxSessionRevokeCutAge = %v < keys.RemovalMarkTTL = %v: a retry of a live mark would be refused", identity.MaxSessionRevokeCutAge, keys.RemovalMarkTTL)
	}
}

// TestNewKeysModule_RequiresSessionCutter: a nil session cutter fails the wiring (a REMOTE removal with device_sign_out on
// could not cut, keys never imports identity).
func TestNewKeysModule_RequiresSessionCutter(t *testing.T) {
	lookup := keysLookupCap(4, 3, func(string) bool { return false })
	if _, err := newKeysModule(unusedKeysRepo{}, nil, stubMessagingPermission{}, messaging.ConversationID, testClaimCaps(), lookup, testKeysReauth, nil, nil, stubPush{}, stubGroupDevices{}, nil); err == nil {
		t.Fatal("a nil session cutter was accepted")
	}
}

// TestKeysRevokeCap (H1 review L6): KEYS_SESSION_REVOKES_PER_DAY=0 (or below) is off, a nil cap, never NewDailyCap's
// clamp to 1; a positive value allows exactly that many revokes per uid per day.
func TestKeysRevokeCap(t *testing.T) {
	for _, off := range []int64{0, -1} {
		if c := keysRevokeCap(off); c != nil {
			t.Errorf("keysRevokeCap(%d) = %v, want nil (off)", off, c)
		}
	}
	c := keysRevokeCap(2)
	if c == nil {
		t.Fatal("keysRevokeCap(2) = nil")
	}
	var allowed int
	for range 3 {
		if c.Allow("u") {
			allowed++
		}
	}
	if allowed != 2 {
		t.Errorf("keysRevokeCap(2) allowed %d of 3 for one uid, want 2", allowed)
	}
	if !c.Allow("other") {
		t.Error("another uid shares the counter")
	}
}

// cappedAuditRepo is the minimal keys.Repo stub that lets RemoveDevice reach revokeSessions with a cut already done.
type cappedAuditRepo struct{ unusedKeysRepo }

func (cappedAuditRepo) MarkRemovedCut(context.Context, string, string, time.Time, bool, time.Time) (keys.MarkState, error) {
	return keys.MarkState{CutAt: time.Date(2026, 11, 29, 10, 0, 0, 0, time.UTC), CutDone: true}, nil
}

func (cappedAuditRepo) Remove(context.Context, string, string) error { return nil }

// TestKeysRevokeCappedLogMatchesIdentityAudit (fix round 2 R5): keys never imports identity, so this wiring test pins
// that keys' keys_session_revoke_capped WARN line emits the exact auth_admin_op, account_job and actor values defined by
// identity's revoke audit constants (keeping both in the same C4 log-based metric family).
func TestKeysRevokeCappedLogMatchesIdentityAudit(t *testing.T) {
	var logs bytes.Buffer
	uidCap := keysRevokeCap(1)
	if !uidCap.Allow("uid-capped") { // exhaust the per-uid backstop so the next removal logs capped
		t.Fatal("pre-spending cap unit failed")
	}
	lookup := keysLookupCap(4, 3, func(string) bool { return false })
	mod, err := newKeysModule(cappedAuditRepo{}, nil, stubMessagingPermission{}, messaging.ConversationID, testClaimCaps(),
		lookup, testKeysReauth, stubCutter{}, uidCap, stubPush{}, stubGroupDevices{}, slog.New(slog.NewJSONHandler(&logs, nil)))
	if err != nil {
		t.Fatal(err)
	}
	if _, err := mod.svc.RemoveDevice(context.Background(), "uid-capped", "device-0000000001", keys.RemoveRemote); err != nil {
		t.Fatalf("RemoveDevice: %v", err)
	}
	var line map[string]any
	if err := json.Unmarshal(bytes.TrimSpace(logs.Bytes()), &line); err != nil {
		t.Fatalf("parse log %q: %v", logs.String(), err)
	}
	if line["msg"] != "keys_session_revoke_capped" || line["level"] != "WARN" {
		t.Fatalf("unexpected log line: %v", line)
	}
	for k, want := range map[string]string{
		"auth_admin_op": identity.AuditOpRevokeSessions,
		"account_job":   identity.AuditJobSessionCut,
		"actor":         identity.AuditActorCaller,
		"outcome":       "capped",
		"cap":           "uid",
	} {
		if got := line[k]; got != want {
			t.Errorf("keys_session_revoke_capped %s = %v, want %q", k, got, want)
		}
	}
}

// profileGetter is a GetProfile stub for freshSessionCuts.
type profileGetter struct {
	p   identity.Profile
	err error
}

func (g profileGetter) GetProfile(context.Context, string) (identity.Profile, error) {
	return g.p, g.err
}

// TestFreshSessionCuts: the stored cut; a missing profile is no cut; any other failure is an error, never "no cut".
func TestFreshSessionCuts(t *testing.T) {
	cut := time.Date(2026, 11, 26, 9, 0, 0, 0, time.UTC)
	if got, err := (freshSessionCuts{repo: profileGetter{p: identity.Profile{SessionsValidAfter: cut}}}).FreshSessionsValidAfter(context.Background(), "u"); err != nil || !got.Equal(cut) {
		t.Errorf("stored cut = %v, %v", got, err)
	}
	if got, err := (freshSessionCuts{repo: profileGetter{err: identity.ErrNotFound}}).FreshSessionsValidAfter(context.Background(), "u"); err != nil || !got.IsZero() {
		t.Errorf("missing profile = %v, %v; want no cut", got, err)
	}
	if _, err := (freshSessionCuts{repo: profileGetter{err: errors.New("down")}}).FreshSessionsValidAfter(context.Background(), "u"); err == nil {
		t.Error("a failed read answered no cut")
	}
	// A session ended on its own is before the cut answered to it; the account's other sessions are not.
	ended := profileGetter{p: identity.Profile{SessionsValidAfter: cut,
		SessionsEnc: `[{"s":"2026-11-27T09:00:00Z","l":"2026-11-27T09:00:00Z","e":true}]`}}
	for at, refused := range map[time.Time]bool{cut.Add(24 * time.Hour): true, cut.Add(25 * time.Hour): false} {
		ctx := authn.WithClaims(context.Background(), authn.Claims{UID: "u", AuthTime: at})
		if got, err := (freshSessionCuts{repo: ended}).FreshSessionsValidAfter(ctx, "u"); err != nil || at.Before(got) != refused {
			t.Errorf("session of %v: cut = %v, %v; want refused %v", at, got, err, refused)
		}
	}
}

// stubPush satisfies keys.PushRegistrations for wiring tests that never drop.
type stubPush struct{}

func (stubPush) DropPushRegistrationsBefore(context.Context, string, time.Time) (int, error) {
	return 0, nil
}

type stubGroupDevices struct{}

func (stubGroupDevices) RemoveGroupDevice(context.Context, string, string) (int, error) {
	return 0, nil
}

// TestNewKeysModule_RequiresGroupDevices: a nil group seam fails the wiring (a removed device would stay in its
// encrypted groups, audit P0).
func TestNewKeysModule_RequiresGroupDevices(t *testing.T) {
	lookup := keysLookupCap(4, 3, func(string) bool { return false })
	if _, err := newKeysModule(unusedKeysRepo{}, nil, stubMessagingPermission{}, messaging.ConversationID, testClaimCaps(), lookup, testKeysReauth, stubCutter{}, nil, stubPush{}, nil, nil); err == nil {
		t.Fatal("newKeysModule without group devices: want error")
	}
}

// TestNewKeysModule_RequiresPushRegistrations: a nil push seam fails the wiring (a REMOTE removal with a cut could not
// drop the lost phone's push registrations; keys never imports notifications).
func TestNewKeysModule_RequiresPushRegistrations(t *testing.T) {
	lookup := keysLookupCap(4, 3, func(string) bool { return false })
	if _, err := newKeysModule(unusedKeysRepo{}, nil, stubMessagingPermission{}, messaging.ConversationID, testClaimCaps(), lookup, testKeysReauth, stubCutter{}, nil, nil, stubGroupDevices{}, nil); err == nil {
		t.Fatal("a nil push registrations seam was accepted")
	}
}

// TestKeysPermission_Adapter: messaging's one refusal becomes keys' refusal; nil stays nil; ErrSelf and any other error
// pass through as failures to decide (never keys.ErrCannotMessage), with the original still in the chain.
func TestKeysPermission_Adapter(t *testing.T) {
	plain := errors.New("messaging: profiles: boom")
	tests := []struct {
		name    string
		in      error
		refusal bool
	}{
		{"nil is allowed", nil, false},
		{"messaging refusal becomes the keys refusal", messaging.ErrCannotMessage, true},
		{"self passes through, not a refusal", messaging.ErrSelf, false},
		{"a plain error passes through, not a refusal", plain, false},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			got := keysPermission{m: stubMessagingPermission{err: tc.in}}.CanMessage(context.Background(), "uid-a", "uid-b")
			switch {
			case tc.in == nil:
				if got != nil {
					t.Fatalf("got %v, want nil", got)
				}
			case tc.refusal:
				if got != keys.ErrCannotMessage {
					t.Fatalf("got %v, want exactly keys.ErrCannotMessage", got)
				}
			default:
				if got == nil || errors.Is(got, keys.ErrCannotMessage) || !errors.Is(got, tc.in) {
					t.Fatalf("got %v, want a non-refusal wrapping %v", got, tc.in)
				}
			}
		})
	}
}

// unusedKeysRepo satisfies keys.Repo for wiring tests whose calls never reach the repository (a nil embedded interface:
// any call panics).
type unusedKeysRepo struct{ keys.Repo }

func TestKeysLookupDailyCap(t *testing.T) {
	isNew := true
	cap := keysLookupCap(4, 3, func(string) bool { return isNew })
	mod, err := newKeysModule(unusedKeysRepo{}, nil, stubMessagingPermission{}, messaging.ConversationID, testClaimCaps(), cap, testKeysReauth, stubCutter{}, nil, stubPush{}, stubGroupDevices{}, nil)
	if err != nil {
		t.Fatal(err)
	}
	for _, tc := range []struct {
		name, caller string
		targets      []string
		newAccount   bool
		want         commonv1.ErrorReason
	}{
		{"invalid costs nothing", "caller", []string{"peer", "peer"}, true, commonv1.ErrorReason_ERROR_REASON_VALIDATION},
		{"two targets", "caller", []string{"caller", "peer"}, true, 0},
		{"batch exceeds new tier", "caller", []string{"peer", "other"}, true, commonv1.ErrorReason_ERROR_REASON_RATE_LIMITED},
		{"remaining unit", "caller", []string{"peer"}, true, 0},
		{"new tier full", "caller", []string{"peer"}, true, commonv1.ErrorReason_ERROR_REASON_RATE_LIMITED},
		{"caller ages out", "caller", []string{"peer"}, false, 0},
		{"prior usage still counts", "caller", []string{"peer"}, false, commonv1.ErrorReason_ERROR_REASON_RATE_LIMITED},
		{"another caller", "second", []string{"peer", "other"}, true, 0},
	} {
		t.Run(tc.name, func(t *testing.T) {
			isNew = tc.newAccount
			_, err := mod.svc.GetDevices(context.Background(), tc.caller, tc.targets)
			if tc.want == 0 {
				if err != nil {
					t.Fatal(err)
				}
				return
			}
			var ae *apierr.Error
			if !errors.As(err, &ae) || ae.Reason != tc.want {
				t.Fatalf("got %v, want %v", err, tc.want)
			}
			if tc.want == commonv1.ErrorReason_ERROR_REASON_RATE_LIMITED && (ae.Code != connect.CodeResourceExhausted || ae.Metadata["limit"] != "keys_device_lookups_daily") {
				t.Fatalf("unexpected quota refusal: %+v", ae)
			}
		})
	}
}

// testClaimCaps is a claim cap of 2 a day, for others' devices and for one's own.
func testClaimCaps() keys.ClaimCaps {
	return keys.ClaimCaps{Others: ratelimit.NewDailyCap(2), Own: ratelimit.NewDailyCap(2)}
}

// TestNewKeysModule_PerTargetClaimCapIsWired: the cap handed to newKeysModule is the one the service draws on (through
// the real adapter), before the permission check: with a cap of 2 the third claim of one target is RATE_LIMITED
// keys_claims_per_target_daily although every claim was refused; and a nil cap fails the wiring.
func TestNewKeysModule_PerTargetClaimCapIsWired(t *testing.T) {
	perm := stubMessagingPermission{err: messaging.ErrCannotMessage}
	lookup := keysLookupCap(4, 3, func(string) bool { return false })
	if _, err := newKeysModule(unusedKeysRepo{}, nil, perm, messaging.ConversationID, keys.ClaimCaps{Others: ratelimit.NewDailyCap(2)}, lookup, testKeysReauth, stubCutter{}, nil, stubPush{}, stubGroupDevices{}, nil); err == nil {
		t.Fatal("a missing cap on the caller's own devices was accepted")
	}
	if _, err := newKeysModule(unusedKeysRepo{}, nil, perm, messaging.ConversationID, keys.ClaimCaps{Own: ratelimit.NewDailyCap(2)}, lookup, testKeysReauth, stubCutter{}, nil, stubPush{}, stubGroupDevices{}, nil); err == nil {
		t.Fatal("a missing per-target claim cap was accepted")
	}
	mod, err := newKeysModule(unusedKeysRepo{}, nil, perm, messaging.ConversationID, testClaimCaps(), lookup, testKeysReauth, stubCutter{}, nil, stubPush{}, stubGroupDevices{}, nil)
	if err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	for i := 0; i < 2; i++ {
		_, _, err := mod.svc.Claim(ctx, "uid-claimer", "uid-target", "")
		var ae *apierr.Error
		if !errors.As(err, &ae) || ae.Reason != commonv1.ErrorReason_ERROR_REASON_CANNOT_MESSAGE {
			t.Fatalf("claim %d = %v, want CANNOT_MESSAGE", i+1, err)
		}
	}
	_, _, err = mod.svc.Claim(ctx, "uid-claimer", "uid-target", "")
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != connect.CodeResourceExhausted || ae.Reason != commonv1.ErrorReason_ERROR_REASON_RATE_LIMITED ||
		ae.Metadata["limit"] != keys.LimitClaimsPerTargetDaily {
		t.Fatalf("third claim = %v, want RATE_LIMITED limit=%s", err, keys.LimitClaimsPerTargetDaily)
	}
	if _, _, err := mod.svc.Claim(ctx, "uid-claimer", "uid-elsewhere", ""); errors.As(err, &ae) && ae.Code == connect.CodeResourceExhausted {
		t.Fatal("another target shares the counter")
	}
}
