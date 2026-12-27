package apiserver

import (
	"context"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"slices"
	"sync/atomic"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1/identityv1connect"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/degraded"
)

// TestRevocationCheckedProcedures pins the procedures whose every call is checked against Firebase Auth's revocation
// state (auth audit P1-2). Removing one reopens the window in which a revoked token can still do it; adding one adds an
// Auth read to each of its calls. Either is a reviewed change to this list.
func TestRevocationCheckedProcedures(t *testing.T) {
	want := []string{
		"/dzeroth.identity.v1.IdentityService/ChangeHandle",
		"/dzeroth.identity.v1.IdentityService/ConfirmSignInMethods",
		"/dzeroth.identity.v1.IdentityService/DeleteAccount",
		"/dzeroth.identity.v1.IdentityService/EndOtherSessions",
		"/dzeroth.identity.v1.IdentityService/EndSession",
		"/dzeroth.identity.v1.IdentityService/GetAccountExport",
		"/dzeroth.identity.v1.IdentityService/RemoveSignInMethod",
		"/dzeroth.identity.v1.IdentityService/RequestAccountExport",
		"/dzeroth.keys.v1.KeyService/ApproveKeyDevice",
		"/dzeroth.keys.v1.KeyService/RegisterKeyDevice",
		"/dzeroth.keys.v1.KeyService/RemoveKeyDevice",
		"/dzeroth.keys.v1.KeyService/UploadKeyPackages",
		"/dzeroth.moderation.v1.ModerationAdminService/EnforceAccount",
		"/dzeroth.moderation.v1.ModerationAdminService/ResolveAppeal",
		"/dzeroth.moderation.v1.ModerationAdminService/ResolveCase",
		"/dzeroth.moderation.v1.ModerationAdminService/SetContentLockdown",
	}
	var got []string
	for p := range revocationCheckedProcedures() {
		got = append(got, p)
	}
	slices.Sort(got)
	if !slices.Equal(got, want) {
		t.Fatalf("revocationCheckedProcedures =\n%v\nwant\n%v", got, want)
	}
}

// TestMaxCutToRevoke: the API's own revokes follow their cut by at most the longest reauth window; the bound must cover
// it, and stay small enough that an unrelated revoke (a password change later) is not mistaken for one.
func TestMaxCutToRevoke(t *testing.T) {
	if maxCutToRevoke < config.MaxAccountDeleteReauthMaxAge {
		t.Fatalf("maxCutToRevoke = %v, below the longest reauth window %v", maxCutToRevoke, config.MaxAccountDeleteReauthMaxAge)
	}
	if maxCutToRevoke > 15*time.Minute {
		t.Fatalf("maxCutToRevoke = %v, want at most 15m", maxCutToRevoke)
	}
}

type chainValidity struct {
	v     authn.TokenValidity
	calls atomic.Int64
}

func (c *chainValidity) TokenValidity(context.Context, string, bool) (authn.TokenValidity, error) {
	c.calls.Add(1)
	return c.v, nil
}

// TestChain_RevocationOrder: through the real chainInterceptors, the revocation check runs AFTER the rate limit (a
// limited call causes no Auth read) and BEFORE account status (a revoked token gets SESSION_ENDED without a status
// read), and only on the procedures it checks.
func TestChain_RevocationOrder(t *testing.T) {
	const uid = "uid-chain-revocation"
	signedIn := time.Now().Add(-time.Minute)
	sensitive := identityv1connect.IdentityServiceEndOtherSessionsProcedure
	other := identityv1connect.IdentityServiceGetMeProcedure

	cfg := defaultRateLimitCfg()
	cfg.RateLimit.PerUserPerMinute = 1
	cfg.RateLimit.PerIPPerMinute = 1_000_000
	validity := &chainValidity{}
	revocation, err := authn.NewRevocationInterceptor(validity, revocationCheckedProcedures(), func() bool { return false }, maxCutToRevoke)
	if err != nil {
		t.Fatal(err)
	}
	status := &countingActive{}
	ics := chainInterceptors(chainDeps{
		log: slog.New(slog.NewTextHandler(io.Discard, nil)), projectID: "demo-dzeroth-local",
		appCheck: chainAppCheck{}, appCheckMode: authn.ModeMonitor,
		idVerifier: chainIDVerifier{
			"tok": {UID: uid, SignInProvider: authn.SignInProviderGoogle, EmailVerified: true, AuthTime: signedIn, IssuedAt: signedIn},
		},
		profileExempt: profileExemptProcedures(),
		sessionCuts:   &chainCuts{cut: map[string]time.Time{}}, sessionCutOn: func() bool { return true },
		rateLimit: RateLimitConfig(cfg), degradedMode: config.DegradedMode(""), media: degraded.ProcedureSet{},
		revocation:    revocation,
		accountStatus: status, publicIDs: passThrough,
	})
	mux := http.NewServeMux()
	for _, proc := range []string{sensitive, other} {
		mux.Handle(proc, connect.NewUnaryHandler(proc,
			func(context.Context, *connect.Request[commonv1.ErrorDetail]) (*connect.Response[commonv1.ErrorDetail], error) {
				return connect.NewResponse(&commonv1.ErrorDetail{}), nil
			}, connect.WithInterceptors(ics...)))
	}
	srv := httptest.NewServer(mux)
	t.Cleanup(srv.Close)
	invoke := func(proc string) error {
		c := connect.NewClient[commonv1.ErrorDetail, commonv1.ErrorDetail](srv.Client(), srv.URL+proc)
		req := connect.NewRequest(&commonv1.ErrorDetail{})
		req.Header().Set("Authorization", "Bearer tok")
		_, err := c.CallUnary(context.Background(), req)
		return err
	}

	// A procedure outside the list: no Auth read.
	if err := invoke(other); err != nil {
		t.Fatalf("GetMe: %v", err)
	}
	if n := validity.calls.Load(); n != 0 {
		t.Fatalf("GetMe caused %d validity reads, want 0", n)
	}
	// Revoked on a checked procedure: SESSION_ENDED, no account status read.
	validity.v = authn.TokenValidity{ValidAfter: time.Now().Add(time.Second)}
	statusBefore := status.calls.Load()
	err = invoke(sensitive)
	if connect.CodeOf(err) != connect.CodeUnauthenticated {
		t.Fatalf("revoked EndOtherSessions = %v, want UNAUTHENTICATED", err)
	}
	if status.calls.Load() != statusBefore {
		t.Fatal("account status was read for a revoked token")
	}
	if n := validity.calls.Load(); n != 1 {
		t.Fatalf("validity reads = %d, want 1", n)
	}
	// The bucket of the account changes holds 10 a minute, one spent above; past it a call is limited before any Auth
	// read.
	for range 9 {
		_ = invoke(sensitive)
	}
	if err := invoke(sensitive); connect.CodeOf(err) != connect.CodeResourceExhausted {
		t.Fatalf("call 11 = %v, want RESOURCE_EXHAUSTED", err)
	}
	if n := validity.calls.Load(); n != 10 {
		t.Fatalf("a rate-limited call read token validity (%d reads, want 10)", n)
	}
}
