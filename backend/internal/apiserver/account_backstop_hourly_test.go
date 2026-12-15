package apiserver

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

// TestWithAccountBackstop (audit P2-4): the hourly backstop runs after the refresh on the refresh's leftover time,
// never changes the route's response, and is skipped with a WARN when too little is left.
func TestWithAccountBackstop(t *testing.T) {
	tests := []struct {
		name      string
		took      time.Duration
		status    int
		runErr    error
		wantRun   bool
		maxBudget time.Duration
	}{
		{"fast refresh: up to 5 s", time.Second, http.StatusNoContent, nil, true, accountBackstopHourlyMax},
		{"slow refresh: only what is left", 20 * time.Second, http.StatusNoContent, nil, true, 4 * time.Second},
		{"refresh used it all: skipped", 23 * time.Second, http.StatusNoContent, nil, false, 0},
		{"refresh failed: 500 kept", time.Second, http.StatusInternalServerError, nil, true, accountBackstopHourlyMax},
		{"backstop fails: 204 kept", time.Second, http.StatusNoContent, errors.New("firestore down"), true, accountBackstopHourlyMax},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			var buf bytes.Buffer
			log := slog.New(slog.NewJSONHandler(&buf, nil))
			clock := newRouteClock(sweepClock)
			refreshed := false
			inner := http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
				refreshed = true
				clock.advance(tt.took)
				w.WriteHeader(tt.status)
				_, _ = w.Write([]byte("refresh body"))
			})
			ran := false
			var budget time.Duration
			run := func(ctx context.Context) error {
				if !refreshed {
					t.Error("the backstop started before the refresh finished")
				}
				ran = true
				if dl, ok := ctx.Deadline(); ok {
					budget = time.Until(dl)
				}
				return tt.runErr
			}
			rec := httptest.NewRecorder()
			withAccountBackstop(inner, run, log, "p", clock.now).ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/internal/cron/trends-refresh", nil))
			if rec.Code != tt.status || rec.Body.String() != "refresh body" {
				t.Fatalf("response %d %q, want the refresh's own", rec.Code, rec.Body.String())
			}
			if ran != tt.wantRun {
				t.Fatalf("ran = %v, want %v", ran, tt.wantRun)
			}
			if ran && (budget <= 0 || budget > tt.maxBudget) {
				t.Errorf("the backstop got %v, want at most %v", budget, tt.maxBudget)
			}
			if !tt.wantRun && !strings.Contains(buf.String(), `"outcome":"skipped_deadline"`) {
				t.Errorf("no skipped_deadline line: %s", buf.String())
			}
		})
	}
	// A GET goes to the refresh alone and never starts the backstop.
	ran := false
	inner := http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(http.StatusMethodNotAllowed) })
	rec := httptest.NewRecorder()
	withAccountBackstop(inner, func(context.Context) error { ran = true; return nil }, slog.New(slog.NewJSONHandler(&bytes.Buffer{}, nil)), "p", time.Now).
		ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/internal/cron/trends-refresh", nil))
	if rec.Code != http.StatusMethodNotAllowed || ran {
		t.Fatalf("GET: %d, ran %v", rec.Code, ran)
	}
}
