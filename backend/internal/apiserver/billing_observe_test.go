package apiserver

import (
	"bytes"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
)

func TestBillingWebhookLogNamesEachOutcome(t *testing.T) {
	for _, tc := range []struct {
		status  int
		outcome string
		level   string
	}{
		{http.StatusOK, "accepted", "INFO"},
		{http.StatusUnauthorized, "unauthorized", "WARN"},
		{http.StatusBadRequest, "rejected", "WARN"},
		{http.StatusRequestEntityTooLarge, "too_large", "WARN"},
		{http.StatusMethodNotAllowed, "method_not_allowed", "WARN"},
		{http.StatusServiceUnavailable, "unavailable", "WARN"},
		{http.StatusTeapot, "other", "WARN"},
	} {
		var buf bytes.Buffer
		log := slog.New(slog.NewJSONHandler(&buf, nil))
		h := withBillingWebhookLog(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
			w.Header().Set("X-Kept", "1")
			w.WriteHeader(tc.status)
		}), log)
		w := httptest.NewRecorder()
		h.ServeHTTP(w, httptest.NewRequest(http.MethodPost, "/webhooks/revenuecat", strings.NewReader(`{"event":{"id":"secret-event","app_user_id":"dzb_x"}}`)))
		if w.Code != tc.status || w.Header().Get("X-Kept") != "1" {
			t.Fatalf("status %d: response not passed through (got %d)", tc.status, w.Code)
		}
		out := buf.String()
		for _, want := range []string{`"msg":"billing_webhook"`, `"outcome":"` + tc.outcome + `"`, `"level":"` + tc.level + `"`} {
			if !strings.Contains(out, want) {
				t.Fatalf("status %d: log %q lacks %s", tc.status, out, want)
			}
		}
		if strings.Contains(out, "secret-event") || strings.Contains(out, "dzb_") {
			t.Fatalf("status %d: log leaks the event: %q", tc.status, out)
		}
	}
}

func TestBillingWebhookLogDefaultsToProcessLogger(t *testing.T) {
	h := withBillingWebhookLog(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {}), nil)
	w := httptest.NewRecorder()
	h.ServeHTTP(w, httptest.NewRequest(http.MethodPost, "/webhooks/revenuecat", nil))
	if w.Code != http.StatusOK {
		t.Fatalf("status %d", w.Code)
	}
}

// The billing_webhook_failed log metric (infra/terraform/modules/monitoring, Premium audit P1-2) matches lines by
// message and outcome. A renamed line or outcome would silently stop counting, so each must still be written here.
func TestBillingWebhookMetricNamesAreLogged(t *testing.T) {
	tf, err := os.ReadFile(filepath.Join("..", "..", "..", "infra", "terraform", "modules", "monitoring", "main.tf"))
	if err != nil {
		t.Skipf("monitoring module not in this checkout: %v", err)
	}
	m := regexp.MustCompile(`(?s)resource "google_logging_metric" "billing_webhook_failed" \{.*?filter\s*=\s*"([^\r\n]*)"\r?\n`).FindSubmatch(tf)
	if m == nil {
		t.Fatal("billing_webhook_failed metric or its filter not found")
	}
	filter := strings.ReplaceAll(string(m[1]), `\"`, `"`)
	var src strings.Builder
	for _, f := range []string{"billing_observe.go", "billing_wiring.go"} {
		b, err := os.ReadFile(f)
		if err != nil {
			t.Fatal(err)
		}
		src.Write(b)
	}
	for _, name := range []string{"billing_webhook", "billing_webhook_recovery", "unauthorized", "rejected", "unavailable", "other", "retry_pending", "panic"} {
		if !strings.Contains(filter, `"`+name+`"`) {
			t.Errorf("the metric filter no longer counts %q", name)
		}
		if !strings.Contains(src.String(), `"`+name+`"`) {
			t.Errorf("the metric counts %q but no source logs it", name)
		}
	}
	if strings.Contains(filter, `"accepted"`) || strings.Contains(filter, `"method_not_allowed"`) {
		t.Error("the metric must not count accepted deliveries or crawler requests")
	}
}
