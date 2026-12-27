// Package mw holds the cross-cutting Connect interceptors that are not specific to one platform
// concern: panic recovery, request logging, and the final error-to-Connect-code mapping.
// Wire order in apiserver.Build must match the order below (as amended,
// M1: rate limit moved before account status so a profile-less caller cannot bypass the limiter and burn
// unauthenticated Firestore reads; degraded mode moved with it since it is also a free, in-memory check;
// N5: logging moved outermost, ahead of recover, so a panicking request still gets its one log line):
//
//	logging -> recover -> deadline -> App Check -> ID token -> verified identity -> rate limit -> degraded mode -> account status
//	  -> errorMapping -> publicIDs -> handler
//
// errorMapping is the innermost ERROR layer. publicIDs (pkg/platform/publicid, FEATURE_PUBLIC_IDS) sits inside it as a
// codec step that behaves as part of the handler: it rewrites user ids in the request and response messages for a
// flagged caller, its Firestore lookups run behind the rate limiter and account status, and its errors (VALIDATION
// for a malformed id, Internal for a failed lookup) are shaped and reported by errorMapping like a handler's. No
// interceptor above it reads the request or response body (they key on procedure, headers, the verified uid and the
// client IP), so none of them ever sees the wire form of an id. Globally off it is the identity.
//
// N5/M3: Logging must be outermost. Every other interceptor either calls next() and passes errors through
// unchanged, or short-circuits without ever reaching ErrorMapping (which sits innermost, next to the
// handler) — authn.AccountStatusInterceptor's failed-Firestore-read case is the concrete example. That
// means ErrorMapping's reportError call (below) never runs for those short-circuited errors, and Recover's
// defer never gets a chance to run for a panic if something above it (like the old logging-second order)
// doesn't itself use a defer. Logging, as the true outermost interceptor, is the only frame guaranteed to
// see every request's final (resp, err) exactly once — panic-recovered or not, short-circuited or not — so
// it is the single fallback place that shapes an as-yet-unshaped error into a *connect.Error and reports it
// to Error Reporting if the mapped code is Internal, without ever duplicating a report ErrorMapping or
// Recover already made (see Logging's doc comment).
package mw

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"runtime/debug"
	"time"

	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// reportedErrorType shapes a log entry so Cloud Error Reporting recognizes it as a
// google.devtools.clouderrorreporting.v1beta1.ReportedErrorEvent even though we log via plain slog JSON
// rather than calling the Error Reporting API directly ("Errors: Error Reporting
// picks up severity=ERROR logs with stack traces automatically" — the explicit @type plus stack_trace
// makes that pickup reliable instead of best-effort message sniffing).
const reportedErrorType = "type.googleapis.com/google.devtools.clouderrorreporting.v1beta1.ReportedErrorEvent"

// reportError logs err plus a stack trace as an Error-Reporting-shaped ERROR entry (M3). The stack trace is captured here, at
// the interceptor, not at the original panic/error site — Go errors don't carry their origin's frames — so it points at this
// interceptor rather than the failing repo/service call; still enough for Error Reporting to group and alert on the exception
// message, and strictly better than the cause being dropped entirely.
//
// The message is err's full errors.Unwrap chain (logger.CauseChain). Most wrapped errors (fmt.Errorf's %w) already fold their
// cause into Error()'s own string, but *apierr.Error deliberately does not — its Error() returns only the client-safe Message,
// with the cause reachable solely via Unwrap/errors.Is/As (apierr's doc comment: "wrapped for logs only") — and Error Reporting
// groups/alerts on the message text, so the walk appends any cause not already present.
//
// The message goes through logger.ScrubErr as a safety net under callers that forgot to redact: a Firestore document path
// ("documents/...") becomes "<redacted>", as do a composite "<uid>_<uid>" edge id and a 64-hex export id, so a raw uid in an
// unredacted Internal error never reaches the ERROR line. Ids a caller already replaced with their hash (logger.RedactErr) are
// short and survive outside a document path.
//
// The entry carries ctx's trace id, so it joins the call's request line. ReportError leaves that to its callers.
func reportError(ctx context.Context, log *slog.Logger, rpc string, err error) {
	ReportError(ctx, log.With(logger.TraceAttrs(ctx)...), rpc, err)
}

// ReportError is reportError for code that runs outside the Connect chain (the /internal/* job handlers, which
// have no interceptors): an Error-Reporting-shaped ERROR entry with err's full cause chain and a stack trace.
// op names the failing operation in the entry's rpc field (for example "jobs/account_delete"). Callers must pass
// errors already free of raw uids (logger.RedactErr), exactly as for the interceptors, and attach the trace id
// themselves (log.With(logger.TraceAttrs(ctx)...)): most already log with it, and a key written twice is ambiguous.
func ReportError(ctx context.Context, log *slog.Logger, op string, err error) {
	log.ErrorContext(ctx, logger.ScrubErr(err).Error(),
		"@type", reportedErrorType,
		"rpc", op,
		"stack_trace", string(debug.Stack()),
	)
}

// shape is apierr.ToConnect for an error of a call with ctx, and whether the error belongs in Error Reporting. An unknown
// error of a call whose own context ended is that ending, not a bug: CANCELED when the caller hung up, DEADLINE_EXCEEDED
// when the call ran out of time (Deadline), which is still ours to look at. A storage timeout inside a call that is alive
// stays INTERNAL on purpose: the app tries a DEADLINE_EXCEEDED read again, which would multiply the reads of a Firestore
// that is already slow (messaging's failure).
func shape(ctx context.Context, err error) (cerr *connect.Error, report bool) {
	cerr = apierr.ToConnect(err)
	if cerr.Code() != connect.CodeInternal {
		return cerr, false
	}
	var chosen *connect.Error
	if errors.As(err, &chosen) {
		return cerr, true
	}
	switch ended := ctx.Err(); {
	case errors.Is(ended, context.Canceled):
		return connect.NewError(connect.CodeCanceled, errors.New("the request was canceled")), false
	case errors.Is(ended, context.DeadlineExceeded):
		return connect.NewError(connect.CodeDeadlineExceeded, errors.New("the request took too long, please try again")), true
	}
	return cerr, true
}

// Recover converts a panic inside the handler chain into connect.CodeInternal instead of crashing the
// process (project rule: "no panics on request paths"). It logs the panic and stack as an Error
// Reporting-shaped entry (M3) so it is never silently lost; the client only ever sees a generic message.
func Recover(log *slog.Logger) connect.UnaryInterceptorFunc {
	interceptor := func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (resp connect.AnyResponse, err error) {
			defer func() {
				if r := recover(); r != nil {
					// The panic's type only, as RecoverGo and RecoverHTTP log: its value can carry a uid (audit L2).
					reportError(ctx, log, req.Spec().Procedure, fmt.Errorf("panic: %T", r))
					err = connect.NewError(connect.CodeInternal, errors.New("internal error"))
				}
			}()
			return next(ctx, req)
		}
	}
	return connect.UnaryInterceptorFunc(interceptor)
}

// Logging emits exactly one JSON log line per request, always at INFO ("One log line
// per request, INFO"): rpc, uid_hash, latency_ms, code, xff_hops,
// via_hosting; cache_hit is left to callers via context if needed. It also seeds the request's
// trace correlation field and logger.RequestInfo: uid_hash and app_check_failed are
// populated by authn's interceptors, xff_hops/via_hosting by ratelimit.Interceptor (M2) — all of which run
// *after* this one in the chain and can only hand data back up to this log line through the mutable
// logger.RequestInfo pointer, never through ctx.WithValue alone (a context value set downstream is
// invisible to an ancestor holding the original ctx). M2 (2026-09-27 security audit): xff_hops/via_hosting
// used to only be logged at Debug from inside the rate limiter, a level Cloud Run's default (Info) drops
// before it is ever written — folding them into this always-emitted line is what makes TRUSTED_PROXY_HOPS
// measurable from real traffic without adding a second log line (don't add custom log
// lines beyond what is needed).
//
// Logging is also the last-resort error shaper and Error-Reporting fallback (M3/N5 — see the package doc
// comment for why it must be outermost). If the error coming back from next() is already a *connect.Error,
// ErrorMapping or Recover further in have already shaped it and, if Internal, already called reportError
// with the original cause — Logging only reads its Code() for the "code" field and passes it through
// unchanged. If it is *not* yet a *connect.Error (an interceptor between here and ErrorMapping — e.g.
// authn.AccountStatusInterceptor — returned a raw *apierr.Error or other error and short-circuited before
// ever reaching ErrorMapping), Logging is the only frame that ever sees it: it shapes it with
// apierr.ToConnect and, if the result is Internal, calls reportError itself here so the cause still reaches
// Error Reporting instead of being silently dropped. Either way this fires reportError at most once per
// request (never both here and in ErrorMapping/Recover for the same error), fixing the double
// ERROR-severity logging that used to happen when this function also re-logged at ERROR itself.
func Logging(log *slog.Logger, projectID string) connect.UnaryInterceptorFunc {
	interceptor := func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			start := time.Now()

			trace := logger.TraceFromRequestHeader(req.Header(), projectID)
			ctx = logger.WithTrace(ctx, trace)
			ctx, info := logger.WithRequestInfo(ctx)

			resp, err := next(ctx, req)

			var cerr *connect.Error
			if err != nil {
				var alreadyShaped *connect.Error
				if errors.As(err, &alreadyShaped) {
					cerr = alreadyShaped
				} else {
					var report bool
					if cerr, report = shape(ctx, err); report {
						reportError(ctx, log, req.Spec().Procedure, err)
					}
				}
			}

			latencyMS := time.Since(start).Milliseconds()
			code := "ok"
			if cerr != nil {
				code = cerr.Code().String()
			}
			uidHash := ""
			if info.UID != "" {
				uidHash = logger.HashUID(info.UID)
			}

			attrs := []any{
				"rpc", req.Spec().Procedure,
				"uid_hash", uidHash,
				"latency_ms", latencyMS,
				"code", code,
				"app_check_failed", info.AppCheckFailed,
				"xff_hops", info.XFFHops,
				"via_hosting", info.ViaHosting,
			}
			if info.LimitName != "" {
				attrs = append(attrs, "limit_name", info.LimitName)
			}
			if reason := apierr.ReasonOf(cerr); reason != "" {
				// The ErrorReason of a refusal without its prefix (STALE_EPOCH, RATE_LIMITED): what the client was told,
				// an enum. Log-based metrics count by it (infra/terraform/modules/monitoring).
				attrs = append(attrs, "error_reason", reason)
			}
			if id := clientRequestID(req.Header()); id != "" {
				// The app's own id of the call, which its error reports carry.
				attrs = append(attrs, "client_request_id", id)
			}
			for _, a := range info.Fields() {
				attrs = append(attrs, a)
			}
			if trace != "" {
				attrs = append(attrs, logger.TraceKey, trace)
			}
			log.InfoContext(ctx, "request", attrs...)

			if cerr != nil {
				return nil, cerr
			}
			return resp, nil
		}
	}
	return connect.UnaryInterceptorFunc(interceptor)
}

// clientRequestID is the app's X-Request-Id when it is a UUID (what the app sends), else "". A caller controls the header, so
// nothing else of it is ever logged.
func clientRequestID(h http.Header) string {
	id := h.Get("X-Request-Id")
	if len(id) != 36 {
		return ""
	}
	for i, c := range []byte(id) {
		if dash := i == 8 || i == 13 || i == 18 || i == 23; dash != (c == '-') || (!dash && !isHex(c)) {
			return ""
		}
	}
	return id
}

func isHex(c byte) bool { return '0' <= c && c <= '9' || 'a' <= c && c <= 'f' || 'A' <= c && c <= 'F' }

// ErrorMapping is the place a service/handler error becomes a *connect.Error with an attached
// dzeroth.common.v1.ErrorDetail (project rule: map errors to Connect codes at the handler boundary only).
// It must be the innermost error layer (closest to the handler) so every interceptor above it — and the
// client — only ever sees fully-shaped Connect errors for anything that actually reaches the handler. The one
// interceptor inside it, publicid's edge translation, is a codec step that counts as part of the handler: it returns
// raw *apierr.Error values for this function to shape and report, exactly as a handler does.
// (An interceptor positioned *before* ErrorMapping that short-circuits without calling next — e.g.
// authn.AccountStatusInterceptor — never reaches this function at all; Logging's doc comment explains the
// fallback that covers that case.)
//
// Being innermost also means it is the only place with access to the raw, unsanitized error (with its
// full %w cause chain) before apierr.ToConnect collapses anything unrecognized to a generic "internal
// error" for the client (M3): when the mapped code is Internal, it logs that raw error here as an
// Error-Reporting-shaped entry so the cause is never silently lost, while the client still only ever sees
// the generic message.
func ErrorMapping(log *slog.Logger) connect.UnaryInterceptorFunc {
	interceptor := func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			resp, err := next(ctx, req)
			if err == nil {
				return resp, nil
			}
			cerr, report := shape(ctx, err)
			if report {
				reportError(ctx, log, req.Spec().Procedure, err)
			}
			return nil, cerr
		}
	}
	return connect.UnaryInterceptorFunc(interceptor)
}
