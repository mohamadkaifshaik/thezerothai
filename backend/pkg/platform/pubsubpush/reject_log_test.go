package pubsubpush

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"google.golang.org/api/idtoken"
)

// Not parallel: it swaps the default logger.
func TestMiddleware_LogsWhyACallIsRefused(t *testing.T) {
	const caller = "stranger@x.iam.gserviceaccount.com"
	verified := func(ok bool) func(context.Context, string, string) (*idtoken.Payload, error) {
		return func(context.Context, string, string) (*idtoken.Payload, error) {
			return &idtoken.Payload{Claims: map[string]any{"email": caller, "email_verified": ok}}, nil
		}
	}
	for _, tc := range []struct {
		reason, authz string
		validate      func(context.Context, string, string) (*idtoken.Payload, error)
		status        int
	}{
		{"no_bearer_token", "", nil, http.StatusUnauthorized},
		{"invalid_token", "Bearer FAKE", func(context.Context, string, string) (*idtoken.Payload, error) { return nil, errors.New("bad") }, http.StatusUnauthorized},
		{"email_not_verified", "Bearer FAKE", verified(false), http.StatusForbidden},
		{"caller_not_allowed", "Bearer FAKE", verified(true), http.StatusForbidden},
	} {
		t.Run(tc.reason, func(t *testing.T) {
			var buf bytes.Buffer
			prev := slog.Default()
			slog.SetDefault(slog.New(slog.NewTextHandler(&buf, nil)))
			t.Cleanup(func() { slog.SetDefault(prev) })
			v := NewVerifier("https://api.example.com", "push@x.iam.gserviceaccount.com")
			v.validate = tc.validate
			r := httptest.NewRequest(http.MethodPost, "/internal/pubsub/jobs", nil)
			if tc.authz != "" {
				r.Header.Set("Authorization", tc.authz)
			}
			w := httptest.NewRecorder()
			v.Middleware(okHandler()).ServeHTTP(w, r)
			if w.Code != tc.status || !strings.Contains(buf.String(), "reason="+tc.reason) {
				t.Errorf("status %d, log %q; want %d and reason %s", w.Code, buf.String(), tc.status, tc.reason)
			}
			if strings.Contains(buf.String(), "FAKE") || strings.Contains(buf.String(), caller) {
				t.Errorf("the log names the token or the caller: %s", buf.String())
			}
		})
	}
}
