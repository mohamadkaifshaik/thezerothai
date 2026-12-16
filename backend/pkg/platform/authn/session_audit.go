package authn

import (
	"context"
	"log/slog"
	"sync"
	"time"

	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// AuditEventSessionStarted is the auth_event value of SessionAuditInterceptor's line.
const AuditEventSessionStarted = "session_started"

// Session audit memory: per uid, the newest auth_time this instance has logged. Bounded; an evicted or expired uid is
// logged again on its next request, which only repeats a line.
const (
	sessionAuditCacheSize = 20_000
	sessionAuditCacheTTL  = 24 * time.Hour
)

// SessionAuditInterceptor writes one PII-safe NOTICE line (auth audit P2-5), auth_event=session_started with uid_hash,
// provider and auth_time, the first time this instance accepts a request from a sign-in (a uid with an auth_time newer
// than any it logged for that uid). Sign-ins themselves happen between the app and Firebase, so this is the API's own
// record of when a new session started using it. At least once per instance per session: up to one line per instance.
// Place it after every check that can refuse the session (session cut, revocation, rate limit), so only accepted
// sessions are logged. No reads, no writes; nil log means slog.Default.
func SessionAuditInterceptor(log *slog.Logger) connect.UnaryInterceptorFunc {
	if log == nil {
		log = slog.Default()
	}
	seen := cache.New[string, time.Time](sessionAuditCacheSize, sessionAuditCacheTTL)
	var mu sync.Mutex
	interceptor := func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			claims, ok := ClaimsFromContext(ctx)
			if ok && claims.UID != "" && !claims.AuthTime.IsZero() {
				mu.Lock()
				last, had := seen.Get(claims.UID)
				fresh := !had || claims.AuthTime.After(last)
				if fresh {
					seen.Set(claims.UID, claims.AuthTime)
				}
				mu.Unlock()
				if fresh {
					log.Log(ctx, logger.LevelNotice, "auth_event", append([]any{
						"auth_event", AuditEventSessionStarted, "uid_hash", logger.HashUID(claims.UID),
						"provider", truncateBytes(claims.SignInProvider, 32), "auth_time", claims.AuthTime.UTC(),
					}, logger.TraceAttrs(ctx)...)...)
				}
			}
			return next(ctx, req)
		}
	}
	return connect.UnaryInterceptorFunc(interceptor)
}
