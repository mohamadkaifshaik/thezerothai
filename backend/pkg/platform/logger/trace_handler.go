package logger

import (
	"context"
	"log/slog"
	"net/http"
	"strings"
)

// traceHandler adds the Cloud Trace id of a record's context to the record, so every line logged with a ctx (InfoContext and the
// like) joins its request without the caller passing TraceAttrs. A line that already has the id keeps its own: the same key
// twice in one entry is ambiguous to Cloud Logging.
type traceHandler struct {
	slog.Handler
	done bool // the id is in the logger's own attributes, or an open group would nest it
}

func (h traceHandler) Handle(ctx context.Context, r slog.Record) error {
	trace := TraceFromContext(ctx)
	if h.done || trace == "" {
		return h.Handler.Handle(ctx, r)
	}
	has := false
	r.Attrs(func(a slog.Attr) bool {
		has = a.Key == TraceKey
		return !has
	})
	if !has {
		r = r.Clone()
		r.AddAttrs(slog.String(TraceKey, trace))
	}
	return h.Handler.Handle(ctx, r)
}

func (h traceHandler) WithAttrs(attrs []slog.Attr) slog.Handler {
	done := h.done
	for _, a := range attrs {
		done = done || a.Key == TraceKey
	}
	return traceHandler{Handler: h.Handler.WithAttrs(attrs), done: done}
}

func (h traceHandler) WithGroup(name string) slog.Handler {
	return traceHandler{Handler: h.Handler.WithGroup(name), done: h.done || name != ""}
}

// TraceMiddleware puts the request's Cloud Trace id on its context, for handlers that are not Connect calls (mw.Logging does it for
// those).
func TraceMiddleware(projectID string, next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if trace := TraceFromRequest(r, projectID); trace != "" {
			r = r.WithContext(WithTrace(r.Context(), trace))
		}
		next.ServeHTTP(w, r)
	})
}

// SetTraceHeader forwards ctx's trace id to another of our services, whose TraceMiddleware reads it. Does nothing without one.
func SetTraceHeader(ctx context.Context, h http.Header) {
	if id := TraceID(TraceFromContext(ctx)); id != "" {
		h.Set("X-Cloud-Trace-Context", id+"/1")
	}
}

// TraceID is the bare id of a trace resource name ("projects/{p}/traces/{id}"), or "" when it is not one.
func TraceID(resource string) string {
	_, id, _ := strings.Cut(resource, "/traces/")
	return id
}
