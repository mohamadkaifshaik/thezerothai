package logger

import (
	"bytes"
	"context"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

const testTrace = "projects/p/traces/0af7651916cd43dd8448eb211c80319c"

func TestTraceHandler_AddsTheTraceOnce(t *testing.T) {
	ctx := WithTrace(context.Background(), testTrace)
	for _, tc := range []struct {
		name string
		log  func(*slog.Logger)
		want int
	}{
		{"from the context", func(l *slog.Logger) { l.WarnContext(ctx, "m", "k", "v") }, 1},
		{"already on the line", func(l *slog.Logger) { l.WarnContext(ctx, "m", TraceAttrs(ctx)...) }, 1},
		{"already on the logger", func(l *slog.Logger) { l.With(TraceAttrs(ctx)...).WarnContext(ctx, "m") }, 1},
		{"no trace in the context", func(l *slog.Logger) { l.WarnContext(context.Background(), "m") }, 0},
		{"inside a group", func(l *slog.Logger) { l.WithGroup("g").WarnContext(ctx, "m", "k", "v") }, 0},
	} {
		t.Run(tc.name, func(t *testing.T) {
			var buf bytes.Buffer
			tc.log(slog.New(traceHandler{Handler: slog.NewJSONHandler(&buf, nil)}).With("project_id", "p"))
			if got := strings.Count(buf.String(), testTrace); got != tc.want {
				t.Errorf("trace appears %d times, want %d: %s", got, tc.want, buf.String())
			}
		})
	}
}

// The trace of a request reaches the logs of the service it calls.
func TestTraceHeaderRoundTrip(t *testing.T) {
	r := httptest.NewRequest(http.MethodPost, "/sheet", nil)
	SetTraceHeader(WithTrace(context.Background(), testTrace), r.Header)
	var got string
	TraceMiddleware("p", http.HandlerFunc(func(_ http.ResponseWriter, r *http.Request) { got = TraceFromContext(r.Context()) })).
		ServeHTTP(httptest.NewRecorder(), r)
	if got != testTrace {
		t.Errorf("trace = %q, want %q", got, testTrace)
	}
	h := http.Header{}
	SetTraceHeader(context.Background(), h)
	if len(h) != 0 {
		t.Errorf("a context without a trace set %v", h)
	}
}
