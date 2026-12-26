package ratelimit

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func TestPreAuthIP_RPCGetsRateLimitedError(t *testing.T) {
	h := PreAuthIPMiddleware(NewLimiter(1, time.Minute), 1, nil)(http.HandlerFunc(func(http.ResponseWriter, *http.Request) {}))
	do := func(method, ct string) *httptest.ResponseRecorder {
		r := httptest.NewRequest(method, "/dzeroth.identity.v1.IdentityService/GetMe", nil)
		r.Header.Set("X-Forwarded-For", "203.0.113.9")
		if ct != "" {
			r.Header.Set("Content-Type", ct)
		}
		w := httptest.NewRecorder()
		h.ServeHTTP(w, r)
		return w
	}
	do(http.MethodPost, "application/proto")
	w := do(http.MethodPost, "application/proto")
	if w.Code != http.StatusTooManyRequests || w.Header().Get("Retry-After") == "" || !strings.Contains(w.Body.String(), `"code":"resource_exhausted"`) {
		t.Errorf("rpc = %d %q %s", w.Code, w.Header().Get("Retry-After"), w.Body)
	}
	if w := do(http.MethodGet, ""); w.Code != http.StatusTooManyRequests || strings.Contains(w.Body.String(), "resource_exhausted") {
		t.Errorf("page = %d %s", w.Code, w.Body)
	}
}
