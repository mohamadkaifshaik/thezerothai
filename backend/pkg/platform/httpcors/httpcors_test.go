package httpcors_test

import (
	"net/http"
	"net/http/httptest"
	"slices"
	"strings"
	"testing"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/httpcors"
)

func okHandler() http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusOK)
	})
}

func TestWrap_EmptyOriginsIsNoOp(t *testing.T) {
	h := httpcors.Wrap(nil, okHandler())
	req := httptest.NewRequest(http.MethodGet, "/healthz", nil)
	req.Header.Set("Origin", "http://localhost:12345")
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)

	if got := rec.Header().Get("Access-Control-Allow-Origin"); got != "" {
		t.Errorf("Access-Control-Allow-Origin = %q, want empty (CORS off)", got)
	}
}

func TestWrap_AllowsMatchingLocalhostWildcard(t *testing.T) {
	h := httpcors.Wrap([]string{"http://localhost:*"}, okHandler())
	req := httptest.NewRequest(http.MethodGet, "/healthz", nil)
	req.Header.Set("Origin", "http://localhost:54321")
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)

	if got := rec.Header().Get("Access-Control-Allow-Origin"); got != "http://localhost:54321" {
		t.Errorf("Access-Control-Allow-Origin = %q, want http://localhost:54321", got)
	}
}

func TestWrap_RejectsUnknownOrigin(t *testing.T) {
	h := httpcors.Wrap([]string{"https://app.example.com"}, okHandler())
	req := httptest.NewRequest(http.MethodGet, "/healthz", nil)
	req.Header.Set("Origin", "https://evil.example.com")
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)

	if got := rec.Header().Get("Access-Control-Allow-Origin"); got != "" {
		t.Errorf("Access-Control-Allow-Origin = %q, want empty for an unlisted origin", got)
	}
}

func TestWrap_PreflightAllowsAuthorizationAndAppCheckHeaders(t *testing.T) {
	h := httpcors.Wrap([]string{"https://app.example.com"}, okHandler())
	req := httptest.NewRequest(http.MethodOptions, "/dzeroth.identity.v1.IdentityService/GetMe", nil)
	req.Header.Set("Origin", "https://app.example.com")
	req.Header.Set("Access-Control-Request-Method", http.MethodPost)
	// Browsers send this list normalized to lowercase and sorted lexicographically (Fetch spec) before the
	// server ever sees it; rs/cors validates that ordering, so the test must replicate it.
	// The app also sends x-request-id (every call since Phase 0) and x-dz-client (the capability header, plan 6 section
	// 3.1): a local web build calling the API cross-origin must not be refused at the preflight.
	req.Header.Set("Access-Control-Request-Headers", "authorization,content-type,x-dz-client,x-firebase-appcheck,x-request-id")
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)

	if rec.Code != http.StatusOK && rec.Code != http.StatusNoContent {
		t.Fatalf("preflight status = %d, want 200/204", rec.Code)
	}
	if got := rec.Header().Get("Access-Control-Allow-Origin"); got != "https://app.example.com" {
		t.Errorf("Access-Control-Allow-Origin = %q, want the origin (a refused preflight sets none)", got)
	}
	if got := rec.Header().Get("Access-Control-Allow-Headers"); got == "" {
		t.Error("expected Access-Control-Allow-Headers to be set on the preflight response")
	}
}

// The app sends x-dz-ticks (it understands verified ticks) on every call: a local web build calling the API
// cross-origin must not be refused at the preflight.
func TestWrap_PreflightAllowsTheTicksCapabilityHeader(t *testing.T) {
	h := httpcors.Wrap([]string{"https://app.example.com"}, okHandler())
	req := httptest.NewRequest(http.MethodOptions, "/dzeroth.timeline.v1.TimelineService/GetHomeTimeline", nil)
	req.Header.Set("Origin", "https://app.example.com")
	req.Header.Set("Access-Control-Request-Method", http.MethodPost)
	req.Header.Set("Access-Control-Request-Headers", "x-dz-ticks")
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)

	if rec.Code != http.StatusOK && rec.Code != http.StatusNoContent {
		t.Fatalf("preflight status = %d, want 200/204", rec.Code)
	}
	if got := rec.Header().Get("Access-Control-Allow-Origin"); got != "https://app.example.com" {
		t.Errorf("Access-Control-Allow-Origin = %q, want the origin (a refused preflight sets none)", got)
	}
	allowed := strings.ToLower(strings.Join(rec.Header().Values("Access-Control-Allow-Headers"), ","))
	if !slices.Contains(strings.Split(strings.ReplaceAll(allowed, " ", ""), ","), "x-dz-ticks") {
		t.Errorf("Access-Control-Allow-Headers = %q, want it to contain x-dz-ticks", allowed)
	}
}

// TestWrap_PreflightAllowsTheInsightsRefreshHeader: a manual refresh of creator insights from the web app sends
// X-Dz-Refresh; a local cross-origin call must not be refused at the preflight.
func TestWrap_PreflightAllowsTheInsightsRefreshHeader(t *testing.T) {
	h := httpcors.Wrap([]string{"https://app.example.com"}, okHandler())
	req := httptest.NewRequest(http.MethodOptions, "/dzeroth.identity.v1.IdentityService/GetCreatorInsights", nil)
	req.Header.Set("Origin", "https://app.example.com")
	req.Header.Set("Access-Control-Request-Method", http.MethodPost)
	req.Header.Set("Access-Control-Request-Headers", "x-dz-refresh")
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)

	if got := rec.Header().Get("Access-Control-Allow-Origin"); got != "https://app.example.com" {
		t.Errorf("Access-Control-Allow-Origin = %q, want the origin (a refused preflight sets none)", got)
	}
	allowed := strings.ToLower(strings.Join(rec.Header().Values("Access-Control-Allow-Headers"), ","))
	if !slices.Contains(strings.Split(strings.ReplaceAll(allowed, " ", ""), ","), "x-dz-refresh") {
		t.Errorf("Access-Control-Allow-Headers = %q, want it to contain x-dz-refresh", allowed)
	}
}

// TestWrap_PreflightAllowsTheSessionWasHeader: after the person confirmed it is them the web app sends X-Dz-Session-Was
// with GetMe; a local cross-origin call must not be refused at the preflight.
func TestWrap_PreflightAllowsTheSessionWasHeader(t *testing.T) {
	h := httpcors.Wrap([]string{"https://app.example.com"}, okHandler())
	req := httptest.NewRequest(http.MethodOptions, "/dzeroth.identity.v1.IdentityService/GetMe", nil)
	req.Header.Set("Origin", "https://app.example.com")
	req.Header.Set("Access-Control-Request-Method", http.MethodPost)
	req.Header.Set("Access-Control-Request-Headers", "x-dz-session-was")
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)

	allowed := strings.ToLower(strings.Join(rec.Header().Values("Access-Control-Allow-Headers"), ","))
	if !slices.Contains(strings.Split(strings.ReplaceAll(allowed, " ", ""), ","), "x-dz-session-was") {
		t.Errorf("Access-Control-Allow-Headers = %q, want it to contain x-dz-session-was", allowed)
	}
}

// TestWrap_PreflightAllowsTheDeviceProofHeader: the web app signs its key uploads and sign-outs in X-Dz-Device-Proof
// (Keys audit K-2); a local cross-origin call must not be refused at the preflight.
func TestWrap_PreflightAllowsTheDeviceProofHeader(t *testing.T) {
	h := httpcors.Wrap([]string{"https://app.example.com"}, okHandler())
	req := httptest.NewRequest(http.MethodOptions, "/dzeroth.keys.v1.KeyService/UploadKeyPackages", nil)
	req.Header.Set("Origin", "https://app.example.com")
	req.Header.Set("Access-Control-Request-Method", http.MethodPost)
	req.Header.Set("Access-Control-Request-Headers", "x-dz-device-proof")
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)

	if got := rec.Header().Get("Access-Control-Allow-Origin"); got != "https://app.example.com" {
		t.Errorf("Access-Control-Allow-Origin = %q, want the origin (a refused preflight sets none)", got)
	}
	allowed := strings.ToLower(strings.Join(rec.Header().Values("Access-Control-Allow-Headers"), ","))
	if !slices.Contains(strings.Split(strings.ReplaceAll(allowed, " ", ""), ","), "x-dz-device-proof") {
		t.Errorf("Access-Control-Allow-Headers = %q, want it to contain x-dz-device-proof", allowed)
	}
}
