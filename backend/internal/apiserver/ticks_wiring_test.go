package apiserver

import (
	"context"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"slices"
	"sync"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	timelinev1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/timeline/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/timeline/v1/timelinev1connect"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/degraded"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ticks"
)

// recordingTicks is a ticks.Lookup that records every uid it is asked about and answers from a fixed table.
type recordingTicks struct {
	mu    sync.Mutex
	asked []string
	ticks map[string]ticks.Tick
}

func (r *recordingTicks) TicksFor(_ context.Context, uids []string) (map[string]ticks.Tick, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.asked = append(r.asked, uids...)
	out := make(map[string]ticks.Tick, len(uids))
	for _, u := range uids {
		if t, ok := r.ticks[u]; ok {
			out[u] = t
		}
	}
	return out, nil
}

func (r *recordingTicks) seen() []string {
	r.mu.Lock()
	defer r.mu.Unlock()
	return slices.Clone(r.asked)
}

func verifiedTicksRegistry(mode flags.Mode, allow ...string) *flags.Registry {
	s := flags.Spec{Name: verifiedTicksFlag, Mode: mode, Allowlist: map[string]struct{}{}}
	for _, u := range allow {
		s.Allowlist[u] = struct{}{}
	}
	return flags.NewRegistry(s)
}

// TestTicks_InterceptorRunsInsideThePublicIDTranslator: through the chain Build wires (chainWithTicks over the real
// chainInterceptors) with FEATURE_PUBLIC_IDS on for the caller, the tick lookup is asked about the Firebase uid (it runs
// inside the public-id translation), and the client receives the public id with its tick. A client that does not send
// the capability header gets the public id with no tick, and the lookup is never asked.
func TestTicks_InterceptorRunsInsideThePublicIDTranslator(t *testing.T) {
	t.Run("capable", func(t *testing.T) { testTicksInsidePublicIDs(t, true) })
	t.Run("no capability header", func(t *testing.T) { testTicksInsidePublicIDs(t, false) })
}

func testTicksInsidePublicIDs(t *testing.T, capable bool) {
	const tok = "tok"
	caller, author := pidUID(1), pidUID(2)
	pub, err := publicIDsInterceptor(publicIDsRegistry(flags.On), &fakePublicIDs{}, time.Now)
	if err != nil {
		t.Fatal(err)
	}
	lookup := &recordingTicks{ticks: map[string]ticks.Tick{author: ticks.TickPerson}}
	log := slog.New(slog.NewTextHandler(io.Discard, nil))
	cfg := defaultRateLimitCfg()
	cfg.RateLimit.PerUserPerMinute = 1_000_000
	cfg.RateLimit.PerIPPerMinute = 1_000_000
	ics := chainWithTicks(chainDeps{
		log: log, projectID: "demo-dzeroth-local",
		appCheck: chainAppCheck{}, appCheckMode: authn.ModeMonitor,
		idVerifier: chainIDVerifier{
			tok: {UID: caller, SignInProvider: authn.SignInProviderGoogle, EmailVerified: true, AuthTime: time.Now().Add(-time.Hour)},
		},
		profileExempt: profileExemptProcedures(),
		sessionCuts:   &chainCuts{}, sessionCutOn: func() bool { return false },
		rateLimit: RateLimitConfig(cfg), degradedMode: config.DegradedMode(""), media: degraded.ProcedureSet{},
		accountStatus: chainActive{}, publicIDs: pub,
	}, ticksInterceptor(verifiedTicksRegistry(flags.On), lookup, log))

	proc := timelinev1connect.TimelineServiceGetUserTimelineProcedure
	mux := http.NewServeMux()
	mux.Handle(proc, connect.NewUnaryHandler(proc,
		func(context.Context, *connect.Request[timelinev1.GetUserTimelineRequest]) (*connect.Response[timelinev1.GetUserTimelineResponse], error) {
			return connect.NewResponse(&timelinev1.GetUserTimelineResponse{Posts: []*postsv1.PostView{
				{Post: &postsv1.Post{PostId: "1", Author: &commonv1.AuthorSnapshot{UserId: author, Handle: "h"}}},
			}}), nil
		}, connect.WithInterceptors(ics...)))
	srv := httptest.NewServer(mux)
	t.Cleanup(srv.Close)

	c := connect.NewClient[timelinev1.GetUserTimelineRequest, timelinev1.GetUserTimelineResponse](srv.Client(), srv.URL+proc)
	req := connect.NewRequest(&timelinev1.GetUserTimelineRequest{UserId: pidPub(2)})
	req.Header().Set("Authorization", "Bearer "+tok)
	if capable {
		req.Header().Set("x-dz-ticks", "1") // as the app sends it
	}
	resp, err := c.CallUnary(context.Background(), req)
	if err != nil {
		t.Fatalf("call: %v", err)
	}
	a := resp.Msg.GetPosts()[0].GetPost().GetAuthor()
	if a.GetUserId() != pidPub(2) {
		t.Errorf("client saw user_id %q, want the public id %q", a.GetUserId(), pidPub(2))
	}
	if !capable {
		if got := lookup.seen(); len(got) != 0 {
			t.Errorf("lookup asked about %q without the capability header, want never asked", got)
		}
		if a.GetSubscriptionVerified() || a.GetVerified() {
			t.Errorf("client saw verified=%v subscription_verified=%v without the capability header, want no tick", a.GetVerified(), a.GetSubscriptionVerified())
		}
		return
	}
	if got := lookup.seen(); !slices.Equal(got, []string{author}) {
		t.Errorf("lookup asked about %q, want only the Firebase uid %q", got, author)
	}
	if !a.GetSubscriptionVerified() || a.GetVerified() {
		t.Errorf("client saw verified=%v subscription_verified=%v, want the blue tick only", a.GetVerified(), a.GetSubscriptionVerified())
	}
}

// TestTicks_EnabledPerCaller: for a capable request, the interceptor reads verified_ticks for the verified caller uid,
// and an unauthenticated caller is evaluated with the empty uid like every other flag (on: ticks; allowlist: none).
func TestTicks_EnabledPerCaller(t *testing.T) {
	for _, tc := range []struct {
		name   string
		reg    *flags.Registry
		caller string
		want   bool
	}{
		{"unset", flags.NewRegistry(), "uid-a", false},
		{"off", verifiedTicksRegistry(flags.Off), "uid-a", false},
		{"allowlist, listed", verifiedTicksRegistry(flags.Allowlist, "uid-a"), "uid-a", true},
		{"allowlist, not listed", verifiedTicksRegistry(flags.Allowlist, "uid-a"), "uid-z", false},
		{"allowlist, unauthenticated", verifiedTicksRegistry(flags.Allowlist, "uid-a"), "", false},
		{"on", verifiedTicksRegistry(flags.On), "uid-z", true},
		{"on, unauthenticated", verifiedTicksRegistry(flags.On), "", true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			lookup := &recordingTicks{ticks: map[string]ticks.Tick{"u-brand": ticks.TickBrand}}
			ic := ticksInterceptor(tc.reg, lookup, slog.New(slog.NewTextHandler(io.Discard, nil)))
			resp := &timelinev1.GetUserTimelineResponse{Posts: []*postsv1.PostView{
				{Post: &postsv1.Post{PostId: "1", Author: &commonv1.AuthorSnapshot{UserId: "u-brand"}}},
			}}
			h := ic.WrapUnary(func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
				return connect.NewResponse(resp), nil
			})
			req := connect.NewRequest(&timelinev1.GetUserTimelineRequest{})
			req.Header().Set(ticks.CapabilityHeader, "1")
			if _, err := h(callerCtx(tc.caller), req); err != nil {
				t.Fatal(err)
			}
			if got := resp.GetPosts()[0].GetPost().GetAuthor().GetVerified(); got != tc.want {
				t.Errorf("verified = %v, want %v", got, tc.want)
			}
			if asked := len(lookup.seen()) > 0; asked != tc.want {
				t.Errorf("lookup asked = %v, want %v", asked, tc.want)
			}
		})
	}
}

// TestFeatureRegistry_IncludesVerifiedTicks: FEATURE_VERIFIED_TICKS reaches the registry Build wires under the name the
// tick interceptor reads, and unset is off for everyone.
func TestFeatureRegistry_IncludesVerifiedTicks(t *testing.T) {
	for _, k := range []string{"FEATURE_VERIFIED_TICKS", "FEATURE_VERIFIED_TICKS_ALLOWLIST", "FEATURE_VERIFIED_TICKS_PERCENT"} {
		t.Setenv(k, "")
	}
	cfg, err := config.Load()
	if err != nil {
		t.Fatalf("config.Load: %v", err)
	}
	if cfg.FeatureVerifiedTicks.Name != verifiedTicksFlag {
		t.Fatalf("config flag name %q != verifiedTicksFlag %q", cfg.FeatureVerifiedTicks.Name, verifiedTicksFlag)
	}
	if reg := featureRegistry(cfg); reg.Enabled("uid-a", verifiedTicksFlag) || !reg.GloballyOff(verifiedTicksFlag) {
		t.Error("verified_ticks must be off for everyone while unset")
	}
	t.Setenv("FEATURE_VERIFIED_TICKS", "allowlist")
	t.Setenv("FEATURE_VERIFIED_TICKS_ALLOWLIST", "uid-a")
	if cfg, err = config.Load(); err != nil {
		t.Fatalf("config.Load: %v", err)
	}
	reg := featureRegistry(cfg)
	if !reg.Enabled("uid-a", verifiedTicksFlag) || reg.Enabled("uid-z", verifiedTicksFlag) {
		t.Error("verified_ticks should be on for uid-a only")
	}
}
