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

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1/identityv1connect"
	messagingv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1/messagingv1connect"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/degraded"
)

// Onboarding audit P1-1: the app's GetMe right after CreateProfile can land on an instance whose 10 s "no profile yet"
// cache predates the create. AccountStatusInterceptor runs before GetMe, so the recheck has to happen there.

// staleNegative is a provider whose cached lookup still says "no profile" while the fresh lookup sees the profile a
// create on another instance just wrote.
type staleNegative struct {
	freshCalls atomic.Int64
	freshFound bool
}

func (*staleNegative) AccountStatus(context.Context, string) (bool, authn.AccountStatus, error) {
	return false, authn.AccountStatusUnknown, nil
}

func (s *staleNegative) FreshAccountStatus(context.Context, string) (bool, authn.AccountStatus, error) {
	s.freshCalls.Add(1)
	if !s.freshFound {
		return false, authn.AccountStatusUnknown, nil
	}
	return true, authn.AccountStatusActive, nil
}

// The wired adapter must offer the fresh lookup, or RecheckWhenMissing silently does nothing.
var _ authn.FreshAccountStatusProvider = accountStatusAdapter{}

func TestRecheckMissingProcedures_IsGetMeOnly(t *testing.T) {
	got := recheckMissingProcedures()
	if len(got) != 1 || got[0] != identityv1connect.IdentityServiceGetMeProcedure {
		t.Fatalf("recheckMissingProcedures() = %v, want [GetMe]", got)
	}
}

func TestChain_GetMeRechecksPastTheNegativeProfileCache(t *testing.T) {
	const uid = "uid-chain-signup"
	getMe := identityv1connect.IdentityServiceGetMeProcedure
	commit := messagingv1connect.MessagingServiceCommitConversationProcedure

	for _, tc := range []struct {
		name        string
		freshFound  bool
		wantGetMe   bool
		wantRecheck int64
	}{
		{name: "profile created on another instance", freshFound: true, wantGetMe: true, wantRecheck: 1},
		{name: "still no profile", freshFound: false, wantGetMe: false, wantRecheck: 1},
	} {
		t.Run(tc.name, func(t *testing.T) {
			provider := &staleNegative{freshFound: tc.freshFound}
			cfg := defaultRateLimitCfg()
			cfg.RateLimit.PerUserPerMinute = 1_000_000
			cfg.RateLimit.PerIPPerMinute = 1_000_000
			ics := chainInterceptors(chainDeps{
				log: slog.New(slog.NewTextHandler(io.Discard, nil)), projectID: "demo-dzeroth-local",
				appCheck: chainAppCheck{}, appCheckMode: authn.ModeMonitor,
				idVerifier: chainIDVerifier{
					"tok": {UID: uid, SignInProvider: authn.SignInProviderGoogle, EmailVerified: true},
				},
				profileExempt: profileExemptProcedures(),
				sessionCuts:   &chainCuts{}, sessionCutOn: func() bool { return false },
				rateLimit: RateLimitConfig(cfg), degradedMode: config.DegradedMode(""), media: degraded.ProcedureSet{},
				accountStatus: provider, recheckMissing: recheckMissingProcedures(), publicIDs: passThrough,
			})
			reached := map[string]*atomic.Int64{getMe: {}, commit: {}}
			mux := http.NewServeMux()
			for _, proc := range []string{getMe, commit} {
				mux.Handle(proc, connect.NewUnaryHandler(proc,
					func(context.Context, *connect.Request[commonv1.ErrorDetail]) (*connect.Response[commonv1.ErrorDetail], error) {
						reached[proc].Add(1)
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

			err := invoke(getMe)
			if tc.wantGetMe {
				if err != nil || reached[getMe].Load() != 1 {
					t.Fatalf("GetMe = %v (reached %d), want the handler to answer", err, reached[getMe].Load())
				}
			} else if !isProfileRequired(err) || reached[getMe].Load() != 0 {
				t.Fatalf("GetMe = %v (reached %d), want PROFILE_REQUIRED", err, reached[getMe].Load())
			}
			if got := provider.freshCalls.Load(); got != tc.wantRecheck {
				t.Errorf("fresh lookups = %d, want %d", got, tc.wantRecheck)
			}

			// Every other procedure keeps the cached answer: no fresh read.
			if err := invoke(commit); !isProfileRequired(err) || reached[commit].Load() != 0 {
				t.Fatalf("CommitConversation = %v, want PROFILE_REQUIRED from the cached lookup", err)
			}
			if got := provider.freshCalls.Load(); got != tc.wantRecheck {
				t.Errorf("a non-GetMe call made a fresh lookup (%d, want %d)", got, tc.wantRecheck)
			}
		})
	}
}

func isProfileRequired(err error) bool {
	var ce *connect.Error
	if !errors.As(err, &ce) || ce.Code() != connect.CodeFailedPrecondition {
		return false
	}
	for _, d := range ce.Details() {
		if v, verr := d.Value(); verr == nil {
			if ed, ok := v.(*commonv1.ErrorDetail); ok {
				return ed.GetReason() == commonv1.ErrorReason_ERROR_REASON_PROFILE_REQUIRED
			}
		}
	}
	return false
}
