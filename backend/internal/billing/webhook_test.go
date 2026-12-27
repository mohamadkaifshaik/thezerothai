package billing

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

type inboxFunc func(context.Context, InboxEvent) error

func (f inboxFunc) AcceptEvent(c context.Context, e InboxEvent) error { return f(c, e) }

func TestWebhookRequiresAuthenticationAndDurableCommit(t *testing.T) {
	const auth = "test-only-authorization-value-0123456789"
	const body = `{"event":{"id":"event-1","app_id":"app-test","app_user_id":"private-customer","environment":"SANDBOX","type":"INITIAL_PURCHASE"}}`
	for _, tc := range []struct {
		name, auth, body string
		fail             error
		code, calls      int
	}{
		{"valid", auth, body, nil, 200, 1},
		{"forged", "wrong", body, nil, 401, 0},
		{"invalid json", auth, "{", nil, 400, 0},
		{"wrong environment", auth, strings.Replace(body, "SANDBOX", "PRODUCTION", 1), nil, 400, 0},
		{"wrong app", auth, strings.Replace(body, "app-test", "foreign", 1), nil, 400, 0},
		{"commit failed", auth, body, errors.New("storage failure"), 503, 1},
		{"event id reused for another body", auth, body, ErrInvalidInput, 400, 1},
		{"oversized", auth, strings.Repeat("x", 256*1024+1), nil, 413, 0},
	} {
		t.Run(tc.name, func(t *testing.T) {
			calls := 0
			h, err := NewWebhookHandler(inboxFunc(func(_ context.Context, e InboxEvent) error {
				calls++
				if len(e.BodyHash) != 64 {
					t.Fatal("missing payload hash")
				}
				return tc.fail
			}), auth, Sandbox, []string{"app-test"})
			if err != nil {
				t.Fatal(err)
			}
			r := httptest.NewRequest(http.MethodPost, "/webhooks/revenuecat", strings.NewReader(tc.body))
			r.Header.Set("Authorization", tc.auth)
			w := httptest.NewRecorder()
			h.ServeHTTP(w, r)
			if w.Code != tc.code || calls != tc.calls {
				t.Fatalf("status=%d calls=%d", w.Code, calls)
			}
		})
	}
}
