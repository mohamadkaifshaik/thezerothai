// Package logger provides a single slog JSON logger, shaped for Cloud Logging: "severity" and
// "message" keys, a Cloud Trace correlation field, and a per-request line with rpc/uid_hash/
// latency_ms/code. No request/response bodies, no PII,
// tokens or post text are ever logged.
package logger

import (
	"context"
	"log/slog"
	"net/http"
	"os"
	"strings"
	"sync"
)

// TraceKey is the Cloud Logging structured-log field that correlates a log line with a Cloud Trace span.
const TraceKey = "logging.googleapis.com/trace"

// LevelNotice is Cloud Logging's NOTICE severity (between INFO and WARNING) for audit lines that are normal but
// must stay greppable and alertable, such as the identity module's one-line-per-Firebase-Auth-mutation record
// New renders it as severity "NOTICE"; slog.Level(2) would otherwise print "INFO+2".
const LevelNotice = slog.LevelInfo + 2

// New builds the process-wide slog.Logger. Cheap: no I/O, safe to call before ListenAndServe. A line logged with a context carries
// that context's trace id (traceHandler).
func New(projectID string) *slog.Logger {
	h := slog.NewJSONHandler(os.Stdout, &slog.HandlerOptions{
		Level:       slog.LevelInfo,
		AddSource:   false,
		ReplaceAttr: replaceAttr,
	})
	return slog.New(traceHandler{Handler: h}).With("project_id", projectID)
}

// replaceAttr renames slog's level and message keys to Cloud Logging's and renders the two levels whose names differ from its
// LogSeverity (NOTICE and WARNING; slog says "WARN"). An entry with an unknown severity counts as DEFAULT, below every
// `severity>=WARNING` filter of the log-based metrics.
func replaceAttr(_ []string, a slog.Attr) slog.Attr {
	switch a.Key {
	case slog.LevelKey:
		a.Key = "severity"
		switch lvl, _ := a.Value.Any().(slog.Level); lvl {
		case LevelNotice:
			a.Value = slog.StringValue("NOTICE")
		case slog.LevelWarn:
			a.Value = slog.StringValue("WARNING")
		}
	case slog.MessageKey:
		a.Key = "message"
	}
	return a
}

type traceCtxKey struct{}

// WithTrace attaches the Cloud Trace resource name to ctx so handlers/loggers downstream can include it.
func WithTrace(ctx context.Context, trace string) context.Context {
	if trace == "" {
		return ctx
	}
	return context.WithValue(ctx, traceCtxKey{}, trace)
}

// TraceFromContext returns the trace resource name attached by WithTrace, or "".
func TraceFromContext(ctx context.Context) string {
	v, _ := ctx.Value(traceCtxKey{}).(string)
	return v
}

// TraceAttrs returns the slog key/value pair that correlates a log line with ctx's Cloud Trace span (see
// WithTrace), or nil when ctx has none, so callers can append it to an attribute list unconditionally:
// `append(attrs, logger.TraceAttrs(ctx)...)`.
func TraceAttrs(ctx context.Context) []any {
	if trace := TraceFromContext(ctx); trace != "" {
		return []any{TraceKey, trace}
	}
	return nil
}

// TraceFromRequest extracts a Cloud Trace resource name ("projects/{p}/traces/{id}") from the standard
// W3C `traceparent` header, falling back to Google's `X-Cloud-Trace-Context`. Returns "" if neither holds a trace id
// (anyone can send these headers, and the id goes on every log line of the request).
func TraceFromRequest(r *http.Request, projectID string) string {
	return TraceFromRequestHeader(r.Header, projectID)
}

// TraceFromRequestHeader is TraceFromRequest for callers that only have http.Header (e.g. Connect's
// connect.AnyRequest.Header(), which is not backed by a full *http.Request).
func TraceFromRequestHeader(h http.Header, projectID string) string {
	if tp := h.Get("traceparent"); tp != "" {
		// 00-<32 hex trace id>-<16 hex span id>-<2 hex flags>
		parts := strings.Split(tp, "-")
		if len(parts) == 4 && len(parts[1]) == 32 && isTraceID(parts[1]) {
			return "projects/" + projectID + "/traces/" + parts[1]
		}
	}
	if xct := h.Get("X-Cloud-Trace-Context"); xct != "" {
		id := xct
		if i := strings.IndexByte(xct, '/'); i >= 0 {
			id = xct[:i]
		}
		if isTraceID(id) {
			return "projects/" + projectID + "/traces/" + id
		}
	}
	return ""
}

// isTraceID reports whether id is 1 to 32 hex digits.
func isTraceID(id string) bool {
	if id == "" || len(id) > 32 {
		return false
	}
	for _, c := range []byte(id) {
		if (c < '0' || c > '9') && (c < 'a' || c > 'f') && (c < 'A' || c > 'F') {
			return false
		}
	}
	return true
}

// HashUID is the log pseudonym of a Firebase uid (uid_hash on request lines, and the id inside redacted errors), so logs can
// be correlated per user without logging the uid: the first 8 bytes (16 hex characters) of HMAC-SHA256(key, "uid|" + uid), with
// the key from SetConversationKey (an HKDF derivation of CURSOR_HMAC_KEY; no new secret). It is keyed because a uid is effectively
// public: the plain SHA-256 it used to be let anyone holding a uid find that user's log lines. `opsctl community loghash --user UID`
// reproduces it. Before a key is installed (a test binary, a tool without CURSOR_HMAC_KEY, or a line written before apiserver
// installs it, which it does first thing) the key is a random per-process value: stable inside that process, never the plain hash,
// and not reproducible elsewhere. "" in, "" out.
func HashUID(uid string) string {
	if uid == "" {
		return ""
	}
	return hashKeyed("uid|" + uid)
}

// RequestInfo is a small mutable struct attached to the request context once, by the Logging interceptor
// (the interceptor closest to the top of the chain, so its one log line runs after every inner
// interceptor has had a chance to run) so inner interceptors — App Check, ID token — can surface fields
// that log line needs (uid_hash, app_check_failed) even though they only see a *derived* ctx and cannot
// hand mutations back up to an ancestor through a returned (resp, err) alone.
type RequestInfo struct {
	// UID is the verified caller, set by authn.IDTokenInterceptor on success. Empty until then.
	UID string
	// AppCheckFailed records whether App Check verification failed even though the request was allowed
	// through in APP_CHECK_MODE=monitor (set by authn.AppCheckInterceptor).
	AppCheckFailed bool
	// XFFHops is the number of comma-separated X-Forwarded-For entries seen, and ViaHosting records
	// whether the rightmost one was recognized as a Google Front End / Firebase Hosting egress address
	// rather than the real client (set by ratelimit.Interceptor; see ratelimit.ResolveClientIP). M2,
	// 2026-09-27 security audit: this is what makes TRUSTED_PROXY_HOPS measurable from real dev traffic —
	// the previous mechanism logged the same count at Debug, which Cloud Run's default Info level drops
	// before it is ever written. Deliberately a count and a bool, never an IP address (PII).
	XFFHops    int
	ViaHosting bool
	// LimitName identifies which in-memory limiter rejected the request (set by ratelimit.Interceptor,
	// e.g. "graph_mutation_daily" for the per-uid daily graph mutation cap), empty when nothing was rejected
	// or the rejection came from elsewhere (a Firestore quota). Every graph
	// RPC logs limit_name so `abuse-spike.md` can query rejections by limiter.
	LimitName string
	// mu guards fields: handlers may fan out under errgroup, and Logging reads after next() returns.
	mu     sync.Mutex
	fields []slog.Attr
	once   map[string]struct{} // keys already reported by FirstInRequest
}

// Set records a module-specific field (e.g. graph_op, outcome, txn_attempts) for the request's single
// log line. Setting the same key again replaces the earlier value. Values must never be PII.
func (i *RequestInfo) Set(key string, value any) {
	i.mu.Lock()
	defer i.mu.Unlock()
	for n := range i.fields {
		if i.fields[n].Key == key {
			i.fields[n].Value = slog.AnyValue(value)
			return
		}
	}
	i.fields = append(i.fields, slog.Any(key, value))
}

// AddCount adds n to the int64 counter recorded under key (creating it at n), for per-request totals such as
// cache hits that several calls within one request each contribute to. A key previously recorded by Set with a
// non-int64 value is replaced by the counter.
func (i *RequestInfo) AddCount(key string, n int64) {
	i.mu.Lock()
	defer i.mu.Unlock()
	for idx := range i.fields {
		if i.fields[idx].Key == key {
			cur := int64(0)
			if i.fields[idx].Value.Kind() == slog.KindInt64 {
				cur = i.fields[idx].Value.Int64()
			}
			i.fields[idx].Value = slog.Int64Value(cur + n)
			return
		}
	}
	i.fields = append(i.fields, slog.Int64(key, n))
}

// Get returns the value recorded by Set for key.
func (i *RequestInfo) Get(key string) (any, bool) {
	i.mu.Lock()
	defer i.mu.Unlock()
	for _, a := range i.fields {
		if a.Key == key {
			return a.Value.Any(), true
		}
	}
	return nil, false
}

// Fields returns a copy of the recorded fields in insertion order, for the Logging interceptor.
func (i *RequestInfo) Fields() []slog.Attr {
	i.mu.Lock()
	defer i.mu.Unlock()
	return append([]slog.Attr(nil), i.fields...)
}

// SetRequestField records key=value on the request's RequestInfo; a no-op when ctx carries none (unit
// tests, background jobs), so callers never need a nil check.
func SetRequestField(ctx context.Context, key string, value any) {
	if info := RequestInfoFromContext(ctx); info != nil {
		info.Set(key, value)
	}
}

// AddRequestCount adds n to a per-request counter field (see RequestInfo.AddCount); a no-op when ctx carries no
// RequestInfo. Use it, not SetRequestField, for totals that several calls in one request add to.
func AddRequestCount(ctx context.Context, key string, n int64) {
	if info := RequestInfoFromContext(ctx); info != nil {
		info.AddCount(key, n)
	}
}

// RequestField reads a field recorded by SetRequestField.
func RequestField(ctx context.Context, key string) (any, bool) {
	if info := RequestInfoFromContext(ctx); info != nil {
		return info.Get(key)
	}
	return nil, false
}

type requestInfoCtxKey struct{}

// WithRequestInfo attaches a fresh, zero-value RequestInfo to ctx, returning the new context and a
// pointer inner interceptors can mutate in place.
func WithRequestInfo(ctx context.Context) (context.Context, *RequestInfo) {
	info := &RequestInfo{}
	return context.WithValue(ctx, requestInfoCtxKey{}, info), info
}

// RequestInfoFromContext returns the RequestInfo attached by WithRequestInfo, or nil if none is attached
// (e.g. a test that exercises an inner interceptor directly, without Logging above it) — callers must
// nil-check before writing to the fields.
func RequestInfoFromContext(ctx context.Context) *RequestInfo {
	info, _ := ctx.Value(requestInfoCtxKey{}).(*RequestInfo)
	return info
}

// L returns the logger attached to ctx via WithLogger, or the fallback if none is attached. Use this in
// service/repo code that wants to add fields (rpc-scoped) without threading *slog.Logger through every call.
func L(ctx context.Context, fallback *slog.Logger) *slog.Logger {
	if v, ok := ctx.Value(loggerCtxKey{}).(*slog.Logger); ok && v != nil {
		return v
	}
	return fallback
}

type loggerCtxKey struct{}

// WithLogger attaches a (possibly request-scoped, field-enriched) logger to ctx.
func WithLogger(ctx context.Context, l *slog.Logger) context.Context {
	return context.WithValue(ctx, loggerCtxKey{}, l)
}

// FirstInRequest reports whether this is the first call with key in the request, so a condition that repeats per row
// (up to 50 per page) is reported once at ERROR and then at a lower level. With no RequestInfo on ctx (unit tests,
// background jobs) it always reports true: those callers keep their per-call behaviour.
func FirstInRequest(ctx context.Context, key string) bool {
	info := RequestInfoFromContext(ctx)
	if info == nil {
		return true
	}
	info.mu.Lock()
	defer info.mu.Unlock()
	if info.once == nil {
		info.once = map[string]struct{}{}
	}
	if _, seen := info.once[key]; seen {
		return false
	}
	info.once[key] = struct{}{}
	return true
}
