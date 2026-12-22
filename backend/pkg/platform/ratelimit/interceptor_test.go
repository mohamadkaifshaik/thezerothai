package ratelimit_test

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

const procedure = "/test.Service/Method"

// authInject is a tiny interceptor that stands in for authn.IDTokenInterceptor, since ratelimit.Interceptor
// must run after a uid has been attached to the context.
func authInject(uid string) connect.UnaryInterceptorFunc {
	return connect.UnaryInterceptorFunc(func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			if uid != "" {
				ctx = authn.WithClaims(ctx, authn.Claims{UID: uid, SignInProvider: authn.SignInProviderGoogle})
			}
			return next(ctx, req)
		}
	})
}

// requestInfoInject stands in for mw.Logging's ctx.WithValue setup, since ratelimit.Interceptor writes
// xff_hops/via_hosting onto the same logger.RequestInfo pointer mw.Logging reads from for its one line per
// request (M2) — without this, logger.RequestInfoFromContext(ctx) would be nil inside the interceptor,
// exactly like a real request that reached ratelimit.Interceptor without mw.Logging ever running.
func requestInfoInject(info **logger.RequestInfo) connect.UnaryInterceptorFunc {
	return connect.UnaryInterceptorFunc(func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			ctx, ri := logger.WithRequestInfo(ctx)
			*info = ri
			return next(ctx, req)
		}
	})
}

func okHandler(context.Context, *connect.Request[commonv1.ErrorDetail]) (*connect.Response[commonv1.ErrorDetail], error) {
	return connect.NewResponse(&commonv1.ErrorDetail{}), nil
}

func newServer(t *testing.T, uid string, cfg ratelimit.Config) *httptest.Server {
	t.Helper()
	h := connect.NewUnaryHandler(procedure, okHandler,
		connect.WithInterceptors(authInject(uid), ratelimit.Interceptor(cfg)),
	)
	mux := http.NewServeMux()
	mux.Handle(procedure, h)
	srv := httptest.NewServer(mux)
	t.Cleanup(srv.Close)
	return srv
}

// newServerWithRequestInfo is newServer plus requestInfoInject, for tests that need to inspect what
// ratelimit.Interceptor wrote to logger.RequestInfo (M2). info is populated once the request completes.
func newServerWithRequestInfo(t *testing.T, uid string, cfg ratelimit.Config) (srv *httptest.Server, info **logger.RequestInfo) {
	t.Helper()
	info = new(*logger.RequestInfo)
	h := connect.NewUnaryHandler(procedure, okHandler,
		connect.WithInterceptors(requestInfoInject(info), authInject(uid), ratelimit.Interceptor(cfg)),
	)
	mux := http.NewServeMux()
	mux.Handle(procedure, h)
	srv = httptest.NewServer(mux)
	t.Cleanup(srv.Close)
	return srv, info
}

func call(t *testing.T, srv *httptest.Server, xff string) error {
	t.Helper()
	client := connect.NewClient[commonv1.ErrorDetail, commonv1.ErrorDetail](srv.Client(), srv.URL+procedure)
	req := connect.NewRequest(&commonv1.ErrorDetail{})
	if xff != "" {
		req.Header().Set("X-Forwarded-For", xff)
	}
	_, err := client.CallUnary(context.Background(), req)
	return err
}

func TestInterceptor_PerUIDLimit(t *testing.T) {
	srv := newServer(t, "uid-1", ratelimit.Config{Default: ratelimit.NewLimiter(1, time.Minute)})
	if err := call(t, srv, ""); err != nil {
		t.Fatalf("first request should be allowed: %v", err)
	}
	err := call(t, srv, "")
	if err == nil {
		t.Fatal("second immediate request should be rate limited")
	}
	assertResourceExhausted(t, err)
}

func TestInterceptor_PerProcedureOverride(t *testing.T) {
	strict := ratelimit.NewLimiter(1, time.Minute)
	generous := ratelimit.NewLimiter(1000, time.Minute)
	cfg := ratelimit.Config{
		Default:      generous,
		PerProcedure: map[string]*ratelimit.Limiter{procedure: strict},
	}
	srv := newServer(t, "uid-1", cfg)
	if err := call(t, srv, ""); err != nil {
		t.Fatalf("first request should be allowed: %v", err)
	}
	if err := call(t, srv, ""); err == nil {
		t.Fatal("expected the stricter per-procedure limiter to apply, not the generous default")
	}
}

func TestInterceptor_PerIPLimit(t *testing.T) {
	cfg := ratelimit.Config{IP: ratelimit.NewLimiter(1, time.Minute)}
	// No uid in context at all (e.g. before auth) still gets IP-limited.
	srv := newServer(t, "", cfg)
	if err := call(t, srv, "1.2.3.4"); err != nil {
		t.Fatalf("first request should be allowed: %v", err)
	}
	if err := call(t, srv, "1.2.3.4"); err == nil {
		t.Fatal("second request from the same IP should be limited")
	}
	if err := call(t, srv, "5.6.7.8"); err != nil {
		t.Fatalf("a different IP should have its own bucket: %v", err)
	}
}

// TestInterceptor_TrustedProxyHopsAffectsIPBucket: with TrustedProxyHops=2, the interceptor must key the
// per-IP bucket off the second entry from the right, not the rightmost — the concrete behavior change an
// operator gets from raising TRUSTED_PROXY_HOPS as an explicit override (ResolveClientIP's doc comment).
func TestInterceptor_TrustedProxyHopsAffectsIPBucket(t *testing.T) {
	cfg := ratelimit.Config{IP: ratelimit.NewLimiter(1, time.Minute), TrustedProxyHops: 2}
	srv := newServer(t, "", cfg)

	// Same second-from-right entry ("5.6.7.8") in both calls, different rightmost (Google front-end) hop -
	// with hops=1 these would land in different buckets; with hops=2 they must share one.
	if err := call(t, srv, "1.2.3.4, 5.6.7.8, 9.10.11.12"); err != nil {
		t.Fatalf("first request should be allowed: %v", err)
	}
	if err := call(t, srv, "1.2.3.4, 5.6.7.8, 9.10.11.13"); err == nil {
		t.Fatal("second request sharing the hops=2 client IP should be rate limited")
	}
}

// TestInterceptor_SetsXFFHopsAndViaHostingOnRequestInfo (M2): the interceptor must surface xff_hops/
// via_hosting on logger.RequestInfo so mw.Logging's one-line-per-request INFO log can carry them — the
// fix for the old defect where this was only ever logged at Debug (dropped in prod, which defaults to
// Info). Never the IP itself: RequestInfo has no field for one, by design.
func TestInterceptor_SetsXFFHopsAndViaHostingOnRequestInfo(t *testing.T) {
	cfg := ratelimit.Config{}
	srv, info := newServerWithRequestInfo(t, "", cfg)

	if err := call(t, srv, "1.2.3.4, 5.6.7.8, 66.249.64.10"); err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if (*info).XFFHops != 3 {
		t.Errorf("XFFHops = %d, want 3", (*info).XFFHops)
	}
	if !(*info).ViaHosting {
		t.Error("ViaHosting = false, want true: rightmost entry is a recognized Google egress IP")
	}
}

func TestInterceptor_SetsViaHostingFalseOnDirectPath(t *testing.T) {
	cfg := ratelimit.Config{}
	srv, info := newServerWithRequestInfo(t, "", cfg)

	if err := call(t, srv, "203.0.113.7"); err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if (*info).ViaHosting {
		t.Error("ViaHosting = true, want false: rightmost entry is an ordinary (non-Google) address")
	}
	if (*info).XFFHops != 1 {
		t.Errorf("XFFHops = %d, want 1", (*info).XFFHops)
	}
}

// TestInterceptor_DailyCapKey: a NamedDailyCap without Key counts under the uid; with Key the counter is the key the
// call site builds, so a new key starts a fresh counter while the old one stays spent.
func TestInterceptor_DailyCapKey(t *testing.T) {
	t.Run("nil key counts under the uid", func(t *testing.T) {
		c := ratelimit.NewDailyCap(1)
		srv := newServer(t, "uid-1", ratelimit.Config{DailyCaps: map[string]ratelimit.NamedDailyCap{procedure: {Name: "x_daily", Cap: c}}})
		if err := call(t, srv, ""); err != nil {
			t.Fatalf("first call: %v", err)
		}
		if got := c.Spent("uid-1"); got != 1 {
			t.Fatalf("Spent(uid) = %d, want 1", got)
		}
		err := call(t, srv, "")
		assertResourceExhausted(t, err)
	})
	t.Run("key builds the counter", func(t *testing.T) {
		c := ratelimit.NewDailyCap(1)
		var suffix atomic.Value
		suffix.Store("a")
		named := ratelimit.NamedDailyCap{Name: "x_daily", Cap: c, Key: func(_ context.Context, uid string) string {
			return uid + "|" + suffix.Load().(string)
		}}
		srv := newServer(t, "uid-1", ratelimit.Config{DailyCaps: map[string]ratelimit.NamedDailyCap{procedure: named}})
		if err := call(t, srv, ""); err != nil {
			t.Fatalf("first call: %v", err)
		}
		assertResourceExhausted(t, call(t, srv, ""))
		if c.Spent("uid-1") != 0 || c.Spent("uid-1|a") != 1 {
			t.Fatalf("spent uid=%d key=%d, want 0 and 1", c.Spent("uid-1"), c.Spent("uid-1|a"))
		}
		suffix.Store("b")
		if err := call(t, srv, ""); err != nil {
			t.Fatalf("a new key must start a fresh counter: %v", err)
		}
	})
	t.Run("an empty key falls back to the uid", func(t *testing.T) {
		c := ratelimit.NewDailyCap(1)
		named := ratelimit.NamedDailyCap{Name: "x_daily", Cap: c, Key: func(context.Context, string) string { return "" }}
		srv := newServer(t, "uid-1", ratelimit.Config{DailyCaps: map[string]ratelimit.NamedDailyCap{procedure: named}})
		if err := call(t, srv, ""); err != nil {
			t.Fatalf("first call: %v", err)
		}
		if c.Spent("uid-1") != 1 || c.Spent("") != 0 {
			t.Fatalf("spent uid=%d empty=%d, want 1 and 0", c.Spent("uid-1"), c.Spent(""))
		}
	})
}

func assertResourceExhausted(t *testing.T, err error) {
	t.Helper()
	var cerr *connect.Error
	if !errors.As(err, &cerr) {
		t.Fatalf("error is %T, want *connect.Error", err)
	}
	if cerr.Code() != connect.CodeResourceExhausted {
		t.Fatalf("Code() = %v, want ResourceExhausted", cerr.Code())
	}
}

func TestResolveClientIP_MultipleXFFHeaders(t *testing.T) {
	h := http.Header{}
	h.Add("X-Forwarded-For", "1.2.3.4")
	h.Add("X-Forwarded-For", "5.6.7.8")
	got := ratelimit.ResolveClientIP(h, 0)
	if got.IP != "5.6.7.8" || got.Hops != 2 {
		t.Fatalf("ResolveClientIP = %+v, want IP=5.6.7.8 Hops=2", got)
	}
	if hops := ratelimit.XFFHopCount(h); hops != 2 {
		t.Fatalf("XFFHopCount = %d, want 2", hops)
	}
}

// sharedCount is a ratelimit.SharedCounter in memory, standing in for Firestore between two "instances".
type sharedCount struct {
	mu sync.Mutex
	n  map[string]int64
}

func (s *sharedCount) Reserve(_ context.Context, id string, n, limit int64, _ time.Time) (bool, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if n > limit-s.n[id] {
		return false, nil
	}
	s.n[id] += n
	return true, nil
}

func (s *sharedCount) Release(_ context.Context, id string, n int64) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.n[id] = max(s.n[id]-n, 0)
	return nil
}

// TestInterceptor_SharedDailyCap: two instances, each with its own in-memory cap of 2, share one counter; the uid gets
// 2 calls in all, not 4, and the refusal is the daily cap's RATE_LIMITED.
func TestInterceptor_SharedDailyCap(t *testing.T) {
	shared := &sharedCount{n: map[string]int64{}}
	instance := func() *httptest.Server {
		c := ratelimit.NewDailyCap(2).WithShared(shared, "x_daily")
		return newServer(t, "uid-1", ratelimit.Config{DailyCaps: map[string]ratelimit.NamedDailyCap{procedure: {Name: "x_daily", Cap: c}}})
	}
	a, b := instance(), instance()
	if err := call(t, a, ""); err != nil {
		t.Fatalf("call 1 on a: %v", err)
	}
	if err := call(t, b, ""); err != nil {
		t.Fatalf("call 2 on b: %v", err)
	}
	assertResourceExhausted(t, call(t, a, ""))
	assertResourceExhausted(t, call(t, b, ""))
}

func TestInterceptor_DailyCapRoute(t *testing.T) {
	main, alt := ratelimit.NewDailyCap(1), ratelimit.NewDailyCap(2)
	named := ratelimit.NamedDailyCap{Name: "x_daily", Cap: main, Route: func(req connect.AnyRequest) *ratelimit.NamedDailyCap {
		if req.Header().Get("X-Alt") != "" {
			return &ratelimit.NamedDailyCap{Name: "alt_daily", Cap: alt}
		}
		return nil
	}}
	srv := newServer(t, "uid-1", ratelimit.Config{DailyCaps: map[string]ratelimit.NamedDailyCap{procedure: named}})
	callAlt := func() error {
		client := connect.NewClient[commonv1.ErrorDetail, commonv1.ErrorDetail](srv.Client(), srv.URL+procedure)
		req := connect.NewRequest(&commonv1.ErrorDetail{})
		req.Header().Set("X-Alt", "1")
		_, err := client.CallUnary(context.Background(), req)
		return err
	}
	if err := call(t, srv, ""); err != nil {
		t.Fatalf("main call: %v", err)
	}
	assertResourceExhausted(t, call(t, srv, ""))
	// The routed requests draw on the other cap only: the spent main cap does not refuse them.
	for i := range 2 {
		if err := callAlt(); err != nil {
			t.Fatalf("routed call %d: %v", i+1, err)
		}
	}
	assertResourceExhausted(t, callAlt())
	if main.Spent("uid-1") != 1 || alt.Spent("uid-1") != 2 {
		t.Fatalf("spent main=%d alt=%d, want 1 and 2", main.Spent("uid-1"), alt.Spent("uid-1"))
	}
}

// The request line tells the caller's own limit from the address's (messages plan P0.6: the read-limit metric counts "user").
func TestInterceptor_SaysWhichRateLimitRefused(t *testing.T) {
	for want, cfg := range map[string]ratelimit.Config{
		"user": {Default: ratelimit.NewLimiter(1, time.Minute)},
		"ip":   {IP: ratelimit.NewLimiter(1, time.Minute)},
	} {
		srv, info := newServerWithRequestInfo(t, "uid-1", cfg)
		if err := call(t, srv, "1.2.3.4"); err != nil {
			t.Fatalf("%s: first call: %v", want, err)
		}
		if v, ok := (*info).Get(ratelimit.FieldRateLimit); ok {
			t.Errorf("%s: an allowed call says %v", want, v)
		}
		if err := call(t, srv, "1.2.3.4"); err == nil {
			t.Fatalf("%s: the second call should be refused", want)
		}
		if v, _ := (*info).Get(ratelimit.FieldRateLimit); v != want {
			t.Errorf("rate_limit = %v, want %s", v, want)
		}
	}
}
