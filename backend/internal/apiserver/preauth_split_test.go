package apiserver

import (
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
)

// Audit M3: /internal/* (Pub/Sub push, Scheduler) has its own, larger pre-auth bucket, so a push burst from a shared
// Google address is not answered 429 and cannot spend, or be spent by, the public per-IP budget.
func TestPreAuthIPLimit_InternalHasItsOwnBucket(t *testing.T) {
	var cfg config.Config
	cfg.RateLimit.PreAuthIPPerMinute = 1
	h := preAuthIPLimit(cfg, http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(http.StatusNoContent) }))
	do := func(path string) int {
		r := httptest.NewRequest(http.MethodPost, path, nil)
		r.Header.Set("X-Forwarded-For", "203.0.113.55")
		w := httptest.NewRecorder()
		h.ServeHTTP(w, r)
		return w.Code
	}
	if got := do("/dzeroth.identity.v1.IdentityService/GetMe"); got != http.StatusNoContent {
		t.Fatalf("first public request = %d, want 204", got)
	}
	if got := do("/dzeroth.identity.v1.IdentityService/GetMe"); got != http.StatusTooManyRequests {
		t.Fatalf("second public request = %d, want 429", got)
	}
	for i := range internalPreAuthMultiplier {
		if got := do("/internal/pubsub/notifications"); got != http.StatusNoContent {
			t.Fatalf("internal request %d = %d, want 204 (own bucket of %d)", i+1, got, internalPreAuthMultiplier)
		}
	}
	if got := do("/internal/pubsub/notifications"); got != http.StatusTooManyRequests {
		t.Fatalf("internal request past its bucket = %d, want 429 (still flood-limited)", got)
	}
	if got := do("/health"); got != http.StatusNoContent {
		t.Fatalf("/health = %d, want 204 (exempt)", got)
	}
}
