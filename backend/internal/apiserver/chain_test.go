package apiserver

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"sync/atomic"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1/identityv1connect"
	messagingv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1/messagingv1connect"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/degraded"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// The chain order of the session cut (security audit H2; removal-server design 3.3 and 5, "apiserver chain-order
// test"): through the real chainInterceptors, a session refused with SESSION_ENDED draws on no per-minute bucket and no
// daily cap, and the verified-identity gate still runs before the cut lookup.

type chainAppCheck struct{}

func (chainAppCheck) VerifyToken(context.Context, string) error { return nil }

type chainIDVerifier map[string]authn.Claims

func (v chainIDVerifier) VerifyIDToken(_ context.Context, tok string) (authn.Claims, error) {
	c, ok := v[tok]
	if !ok {
		return authn.Claims{}, errors.New("bad token")
	}
	return c, nil
}

type chainCuts struct {
	cut   map[string]time.Time
	calls atomic.Int64
}

func (c *chainCuts) SessionsValidAfter(_ context.Context, uid string) (time.Time, error) {
	c.calls.Add(1)
	return c.cut[uid], nil
}

type chainActive struct{}

func (chainActive) AccountStatus(context.Context, string) (bool, authn.AccountStatus, error) {
	return true, authn.AccountStatusActive, nil
}

var passThrough = connect.UnaryInterceptorFunc(func(next connect.UnaryFunc) connect.UnaryFunc { return next })

// TestSessionCutEnforced: the cut check runs in every mode but globally off: an allowlist that does not list the cut
// user still enforces (dropping a user from the allowlist must not reopen the thief), on enforces, unset/off does not.
func TestSessionCutEnforced(t *testing.T) {
	for _, tc := range []struct {
		name string
		spec flags.Spec
		want bool
	}{
		{"off", flags.Spec{Name: keys.DeviceSignOutFlag, Mode: flags.Off}, false},
		{"allowlist without the cut user", flags.Spec{Name: keys.DeviceSignOutFlag, Mode: flags.Allowlist, Allowlist: map[string]struct{}{"someone-else": {}}}, true},
		{"percent 0", flags.Spec{Name: keys.DeviceSignOutFlag, Mode: flags.Percent}, true},
		{"on", flags.Spec{Name: keys.DeviceSignOutFlag, Mode: flags.On}, true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if got := sessionCutEnforced(flags.NewRegistry(tc.spec))(); got != tc.want {
				t.Errorf("enforced = %v, want %v", got, tc.want)
			}
		})
	}
	if sessionCutEnforced(flags.NewRegistry())() {
		t.Error("an unregistered flag must read as globally off")
	}
}

func TestChain_SessionCutRunsBeforeTheRateLimiter(t *testing.T) {
	const (
		uid       = "uid-chain-cut"
		perMinute = 3
		daily     = 5
	)
	cut := time.Date(2026, 11, 23, 9, 0, 0, 0, time.UTC)
	commit := messagingv1connect.MessagingServiceCommitConversationProcedure

	cfg := defaultRateLimitCfg()
	cfg.RateLimit.PerUserPerMinute = 1_000_000
	cfg.RateLimit.PerIPPerMinute = 1_000_000
	cfg.RateLimit.MessagesCommitPerUserPerMinute = perMinute
	cfg.RateLimit.MessagesCommitsPerDay = daily
	rl := RateLimitConfig(cfg)
	cuts := &chainCuts{cut: map[string]time.Time{uid: cut}}
	var cutOn atomic.Bool
	cutOn.Store(true)
	ics := chainInterceptors(chainDeps{
		log: slog.New(slog.NewTextHandler(io.Discard, nil)), projectID: "demo-dzeroth-local",
		appCheck: chainAppCheck{}, appCheckMode: authn.ModeMonitor,
		idVerifier: chainIDVerifier{
			"old":      {UID: uid, SignInProvider: authn.SignInProviderGoogle, EmailVerified: true, AuthTime: cut.Add(-time.Hour)},
			"fresh":    {UID: uid, SignInProvider: authn.SignInProviderGoogle, EmailVerified: true, AuthTime: cut},
			"phone":    {UID: uid, SignInProvider: "phone", AuthTime: cut.Add(-time.Hour)},
			"old-free": {UID: "uid-other", SignInProvider: authn.SignInProviderGoogle, AuthTime: cut.Add(-time.Hour)},
		},
		profileExempt: profileExemptProcedures(),
		sessionCuts:   cuts, sessionCutOn: cutOn.Load,
		rateLimit: rl, degradedMode: config.DegradedMode(""), media: degraded.ProcedureSet{},
		accountStatus: chainActive{}, publicIDs: passThrough,
	})
	var reached atomic.Int64
	mux := http.NewServeMux()
	// CommitConversation, and a profile-exempt procedure (CheckHandleAvailability: AccountStatus skips it, the cut must
	// not; CR M4).
	exempt := identityv1connect.IdentityServiceCheckHandleAvailabilityProcedure
	for _, proc := range []string{commit, exempt} {
		mux.Handle(proc, connect.NewUnaryHandler(proc,
			func(context.Context, *connect.Request[commonv1.ErrorDetail]) (*connect.Response[commonv1.ErrorDetail], error) {
				reached.Add(1)
				return connect.NewResponse(&commonv1.ErrorDetail{}), nil
			}, connect.WithInterceptors(ics...)))
	}
	srv := httptest.NewServer(mux)
	t.Cleanup(srv.Close)
	invokeAt := func(proc, tok string) error {
		c := connect.NewClient[commonv1.ErrorDetail, commonv1.ErrorDetail](srv.Client(), srv.URL+proc)
		req := connect.NewRequest(&commonv1.ErrorDetail{})
		req.Header().Set("Authorization", "Bearer "+tok)
		_, err := c.CallUnary(context.Background(), req)
		return err
	}
	invoke := func(tok string) error { return invokeAt(commit, tok) }
	reasonOf := func(err error) commonv1.ErrorReason {
		var ce *connect.Error
		if !errors.As(err, &ce) {
			return commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED
		}
		for _, d := range ce.Details() {
			if v, verr := d.Value(); verr == nil {
				if ed, ok := v.(*commonv1.ErrorDetail); ok {
					return ed.GetReason()
				}
			}
		}
		return commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED
	}

	// Many more refused calls than the bucket and the daily cap allow.
	for i := range 3 * daily {
		err := invoke("old")
		if connect.CodeOf(err) != connect.CodeUnauthenticated || reasonOf(err) != commonv1.ErrorReason_ERROR_REASON_SESSION_ENDED {
			t.Fatalf("call %d with the old session = %v, want UNAUTHENTICATED + SESSION_ENDED", i+1, err)
		}
	}
	// A profile-exempt procedure is cut too: the check covers every RPC (deviation 7).
	if err := invokeAt(exempt, "old"); connect.CodeOf(err) != connect.CodeUnauthenticated || reasonOf(err) != commonv1.ErrorReason_ERROR_REASON_SESSION_ENDED {
		t.Fatalf("CheckHandleAvailability with the old session = %v, want UNAUTHENTICATED + SESSION_ENDED", err)
	}
	if reached.Load() != 0 {
		t.Fatalf("a refused call reached the handler %d times", reached.Load())
	}
	if spent := rl.DailyCaps[commit].Cap.Spent(uid); spent != 0 {
		t.Fatalf("messages_commits_daily spent %d by refused calls, want 0 (the cut must run before the rate limiter)", spent)
	}
	// The fresh session (signed in at the cut) has its whole bucket.
	for i := range perMinute {
		if err := invoke("fresh"); err != nil {
			t.Fatalf("fresh call %d = %v, want a pass (the bucket must be untouched)", i+1, err)
		}
	}
	if spent := rl.DailyCaps[commit].Cap.Spent(uid); spent != perMinute {
		t.Errorf("daily spent %d after %d fresh calls, want %d", spent, perMinute, perMinute)
	}

	// The 0-read verified-identity gate still runs first: a refused provider costs no cut lookup.
	before := cuts.calls.Load()
	if err := invoke("phone"); connect.CodeOf(err) != connect.CodeFailedPrecondition {
		t.Fatalf("phone provider = %v, want the gate's FAILED_PRECONDITION", err)
	}
	if cuts.calls.Load() != before {
		t.Error("the gate let a refused provider reach the cut lookup")
	}

	// Globally off: the cut is not read, and the cut account's old session passes (CR N5: the account WITH a cut; on the
	// exempt procedure, whose bucket the fresh calls above did not spend).
	cutOn.Store(false)
	before = cuts.calls.Load()
	if err := invokeAt(exempt, "old"); err != nil {
		t.Fatalf("flag globally off: the cut account's old session = %v, want a pass", err)
	}
	if cuts.calls.Load() != before {
		t.Error("globally off still read the cut")
	}
}

type chainBaselines struct {
	cut   map[string]time.Time
	base  map[string]*identity.AuthBaseline
	calls atomic.Int64
}

func (b *chainBaselines) SignInCutAndBaseline(_ context.Context, uid string) (time.Time, *identity.AuthBaseline, error) {
	b.calls.Add(1)
	return b.cut[uid], b.base[uid], nil
}

// TestChain_SignInQuarantineOrder verifies through the real chainInterceptors that SignInMethodInterceptor runs
// AFTER SessionCutInterceptor (an old pre-cut session gets SESSION_ENDED without calling SignInCutAndBaseline) and
// BEFORE ratelimit.Interceptor (an unconfirmed post-cut session in enforce mode gets SIGN_IN_METHOD_UNCONFIRMED and
// spends 0 units of per-minute or daily caps).
func TestChain_SignInQuarantineOrder(t *testing.T) {
	const (
		uid       = "uid-chain-quarantine"
		perMinute = 2
		daily     = 4
	)
	cut := time.Date(2026, 11, 29, 9, 0, 0, 0, time.UTC)
	commit := messagingv1connect.MessagingServiceCommitConversationProcedure

	cfg := defaultRateLimitCfg()
	cfg.RateLimit.PerUserPerMinute = 1_000_000
	cfg.RateLimit.PerIPPerMinute = 1_000_000
	cfg.RateLimit.MessagesCommitPerUserPerMinute = perMinute
	cfg.RateLimit.MessagesCommitsPerDay = daily
	rl := RateLimitConfig(cfg)

	cuts := &chainCuts{cut: map[string]time.Time{uid: cut}}
	baselines := &chainBaselines{
		cut:  map[string]time.Time{uid: cut},
		base: map[string]*identity.AuthBaseline{uid: {V: identity.AuthBaselineVersionV2, Password: true}},
	}
	var qOn atomic.Bool
	qOn.Store(true)

	ics := chainInterceptors(chainDeps{
		log: slog.New(slog.NewTextHandler(io.Discard, nil)), projectID: "demo-dzeroth-local",
		appCheck: chainAppCheck{}, appCheckMode: authn.ModeMonitor,
		idVerifier: chainIDVerifier{
			"old-unconfirmed": {
				UID: uid, SignInProvider: authn.SignInProviderApple, EmailVerified: true,
				AuthTime:   cut.Add(-time.Hour),
				Identities: map[string][]string{authn.SignInProviderApple: {"thief-sub"}},
			},
			"fresh-unconfirmed": {
				UID: uid, SignInProvider: authn.SignInProviderApple, EmailVerified: true,
				AuthTime:   cut.Add(time.Minute),
				Identities: map[string][]string{authn.SignInProviderApple: {"thief-sub"}},
			},
			"fresh-confirmed": {
				UID: uid, SignInProvider: authn.SignInProviderPassword, EmailVerified: true,
				AuthTime: cut.Add(time.Minute),
			},
		},
		profileExempt:        profileExemptProcedures(),
		sessionCuts:          cuts,
		sessionCutOn:         func() bool { return true },
		signInBaselines:      baselines,
		signInQuarantineOn:   func(string) bool { return qOn.Load() },
		signInQuarantineMode: identity.SignInQuarantineEnforce,
		rateLimit:            rl,
		degradedMode:         config.DegradedMode(""),
		media:                degraded.ProcedureSet{},
		accountStatus:        chainActive{},
		publicIDs:            passThrough,
	})

	var reached atomic.Int64
	mux := http.NewServeMux()
	mux.Handle(commit, connect.NewUnaryHandler(commit,
		func(context.Context, *connect.Request[commonv1.ErrorDetail]) (*connect.Response[commonv1.ErrorDetail], error) {
			reached.Add(1)
			return connect.NewResponse(&commonv1.ErrorDetail{}), nil
		}, connect.WithInterceptors(ics...)))
	srv := httptest.NewServer(mux)
	t.Cleanup(srv.Close)

	invoke := func(tok string) error {
		c := connect.NewClient[commonv1.ErrorDetail, commonv1.ErrorDetail](srv.Client(), srv.URL+commit)
		req := connect.NewRequest(&commonv1.ErrorDetail{})
		req.Header().Set("Authorization", "Bearer "+tok)
		_, err := c.CallUnary(context.Background(), req)
		return err
	}
	reasonOf := func(err error) commonv1.ErrorReason {
		var ce *connect.Error
		if !errors.As(err, &ce) {
			return commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED
		}
		for _, d := range ce.Details() {
			if v, verr := d.Value(); verr == nil {
				if ed, ok := v.(*commonv1.ErrorDetail); ok {
					return ed.GetReason()
				}
			}
		}
		return commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED
	}

	// 1. Pre-cut session is stopped by SessionCutInterceptor BEFORE SignInMethodInterceptor runs.
	if err := invoke("old-unconfirmed"); connect.CodeOf(err) != connect.CodeUnauthenticated || reasonOf(err) != commonv1.ErrorReason_ERROR_REASON_SESSION_ENDED {
		t.Fatalf("old-unconfirmed = %v, want UNAUTHENTICATED + SESSION_ENDED", err)
	}
	if baselines.calls.Load() != 0 {
		t.Errorf("SignInMethodInterceptor ran before SessionCutInterceptor (%d calls)", baselines.calls.Load())
	}

	// 2. Post-cut unconfirmed session in enforce mode is refused BEFORE the rate limiter (0 cap spent).
	for i := range 2 * daily {
		err := invoke("fresh-unconfirmed")
		if connect.CodeOf(err) != connect.CodeFailedPrecondition || reasonOf(err) != commonv1.ErrorReason_ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED {
			t.Fatalf("call %d fresh-unconfirmed = %v, want FAILED_PRECONDITION + SIGN_IN_METHOD_UNCONFIRMED", i+1, err)
		}
	}
	if reached.Load() != 0 {
		t.Fatalf("quarantined call reached handler %d times", reached.Load())
	}
	if spent := rl.DailyCaps[commit].Cap.Spent(uid); spent != 0 {
		t.Fatalf("daily cap spent %d by quarantined calls, want 0", spent)
	}

	// 3. Confirmed post-cut session passes and still has its full per-minute bucket.
	for i := range perMinute {
		if err := invoke("fresh-confirmed"); err != nil {
			t.Fatalf("fresh-confirmed call %d = %v, want pass", i+1, err)
		}
	}
	if spent := rl.DailyCaps[commit].Cap.Spent(uid); spent != perMinute {
		t.Errorf("daily cap spent %d after %d confirmed calls, want %d", spent, perMinute, perMinute)
	}

	// 4. Flag off: SignInMethodInterceptor does not call SignInCutAndBaseline.
	qOn.Store(false)
	beforeCalls := baselines.calls.Load()
	// Use a fresh rate-limit bucket by calling with a fresh uid? Or just verify baselines.calls didn't increment
	// even if rate-limited afterwards.
	_ = invoke("fresh-unconfirmed")
	if baselines.calls.Load() != beforeCalls {
		t.Error("flag off still called SignInCutAndBaseline")
	}
}
