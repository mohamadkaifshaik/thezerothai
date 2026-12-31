package apiserver

import (
	"fmt"
	"log/slog"
	"net/http"
	"strings"

	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/internal/billing"
	"github.com/dzeroth/dzeroth/backend/internal/realtime"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/httpcors"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// Secure by default: every route this process serves is registered through a routeTable, and the table offers only
// four ways in, one per protection class. Authenticated external callbacks have a
// fixed path and a constructor that always installs signature verification.
//
//	connect   a generated Connect service. The full interceptor chain (logging, recover, App Check, ID
//	          token, verified identity, rate limit, degraded mode, account status, error mapping, then the public id
//	          translation: error mapping is the innermost error layer, the translation a codec step that behaves as
//	          part of the handler) and the decompressed read cap are applied by the table, so a new service cannot be
//	          registered without them.
//	internal  a Pub/Sub push or Scheduler endpoint behind the OIDC verifier (outside ENV=local the verifier is always
//	          configured: config.Load fails closed, M8).
//	public    served with no authentication. Only the patterns in publicRoutes are accepted; any other pattern panics at
//	          startup, so adding a public route means editing this file and getting it reviewed.
//
// routes_guard_test.go keeps it that way: no file in this package except this one may create a ServeMux or call the
// net/http registration functions, so there is no side door around the table.

// publicRoutes is the complete list of routes served without authentication, each with the reason it is safe.
var publicRoutes = map[string]string{
	"/health":       "Cloud Run startup/liveness probe; returns a fixed body and touches no data",
	"/healthz":      "alias of /health for tooling that expects it (*.run.app reserves paths ending in z, so only in-container callers use it)",
	"/og/":          "server-rendered 1200x630 PNG Open Graph cards for public plans, posts, and opted-in rankings; fail-closed, LRU-cached, never emits UID or PublicID",
	"/plans/":       "read-only SSR web preview and OG tags for public plans (community-scoped, hidden, and inactive organiser plans return 404; never emits UID or PublicID)",
	"/communities/": "read-only SSR web preview and OG tags for a community header (name, description, member count); 404 unless Communities is on for everyone, and for missing or SUSPENDED communities; never names owners, moderators or members",
	"/post/":        "read-only SSR web preview and OG tags for public posts and videos (protected, hidden, and inactive authors return 404; never emits UID or PublicID)",
	"/waitlist":     "POST-only pre-launch signup from the landing page (internal/waitlist): exact-origin check, 2 KB JSON body, honeypot, per-IP and per-instance limits; writes one waitlist doc keyed by an email hash, returns no stored data",
	"/rankings/":    "read-only SSR web preview and OG tags for opted-in regional Top-10 leaderboards and handle-addressed creator ranks (DPDP fail-closed; never emits UID or PublicID)",
	"/articles/":    "read-only SSR web preview and OG tags for published public articles (draft, private/protected/inactive author, and hidden/private-community root posts return 404; never emits UID or PublicID)",
	"/profile/":     "read-only SSR web preview and OG tags for public handle-addressed user profiles (private, protected, and non-ACTIVE accounts return 404; never emits UID or PublicID)",
}

// routeClass is how a registered route is protected.
type routeClass string

const (
	routeConnect        routeClass = "connect"
	routeInternal       routeClass = "internal"
	routePublic         routeClass = "public"
	routeBillingWebhook routeClass = "billing_webhook"
	routeRealtimeWS     routeClass = "realtime_ws"
)

// routeRecord is one registered route, kept so tests can assert on the whole table.
type routeRecord struct {
	pattern string
	class   routeClass
}

// routeTable owns the process's ServeMux. Nothing outside this file holds the mux, so every registration goes
// through one of the protection methods below.
type routeTable struct {
	mux             *http.ServeMux
	connectOpts     []connect.HandlerOption
	protectInternal func(http.Handler) http.Handler
	log             *slog.Logger
	projectID       string
	records         []routeRecord
}

// newRouteTable builds the table. interceptors is the one interceptor chain every Connect service gets;
// protectInternal wraps /internal/* handlers (the OIDC verifier, or the identity function only in ENV=local). log and
// projectID are for the panics of the routes outside the chain.
func newRouteTable(interceptors connect.HandlerOption, protectInternal func(http.Handler) http.Handler, log *slog.Logger, projectID string) *routeTable {
	return &routeTable{
		mux: http.NewServeMux(),
		// connect.WithReadMaxBytes caps the *decompressed* body at the codec layer (a gzip-bomb guard);
		// http.MaxBytesHandler in build caps the raw bytes before it.
		connectOpts:     []connect.HandlerOption{interceptors, connect.WithReadMaxBytes(limits.MaxRequestBytes)},
		protectInternal: protectInternal,
		log:             log,
		projectID:       projectID,
	}
}

// connect registers a generated Connect service. newHandler is the generated constructor with its service bound, for
// example:
//
//	rt.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
//		return postsv1connect.NewPostServiceHandler(server, o...)
//	})
func (t *routeTable) connect(newHandler func(opts ...connect.HandlerOption) (string, http.Handler)) {
	path, h := newHandler(t.connectOpts...)
	t.add(path, h, routeConnect)
}

// internal registers an /internal/* endpoint behind the OIDC verifier.
func (t *routeTable) internal(pattern string, h http.Handler) {
	t.add(pattern, t.protectInternal(h), routeInternal)
}

// public registers an unauthenticated route. The pattern must be in publicRoutes.
func (t *routeTable) public(pattern string, h http.Handler) {
	if _, ok := publicRoutes[pattern]; !ok {
		panic(fmt.Sprintf("apiserver: %q is not an allowed public route (see publicRoutes)", pattern))
	}
	t.add(pattern, h, routePublic)
}

// revenuecat has a fixed path and constructs its own authentication wrapper.
// Callers cannot mount a bare handler or choose an unauthenticated fallback.
func (t *routeTable) revenuecat(inbox billing.EventInbox, authorization, signingSecret string, appIDs []string, environments ...billing.Environment) error {
	environment := billing.Production
	if len(environments) > 1 {
		return billing.ErrInvalidInput
	}
	if len(environments) == 1 {
		environment = environments[0]
	}
	h, err := billing.NewSignedWebhookHandler(inbox, authorization, signingSecret, environment, appIDs, nil)
	if err != nil {
		return err
	}
	t.add("/webhooks/revenuecat", withBillingWebhookLog(h, slog.Default()), routeBillingWebhook)
	return nil
}

// realtimeWS registers the messaging WebSocket endpoint at a fixed path with ticket verification.
// Callers cannot mount a bare handler without a verifier.
func (t *routeTable) realtimeWS(hub *realtime.Hub, verify realtime.TicketVerifier) {
	if hub == nil || verify == nil {
		panic("apiserver: realtimeWS requires non-nil hub and ticket verifier")
	}
	t.add("/ws/messaging", hub.WSHandler(verify), routeRealtimeWS)
}

// add mounts h. A Connect service recovers from panics in its interceptor chain; every other route does here.
func (t *routeTable) add(pattern string, h http.Handler, class routeClass) {
	if class != routeConnect {
		h = mw.RecoverHTTP(t.log, t.projectID, "http"+pattern, h)
	}
	t.mux.Handle(pattern, h)
	t.records = append(t.records, routeRecord{pattern: pattern, class: class})
}

// apiRoot serves protected at both "/" and "/api/": Firebase Hosting's /api/** rewrite forwards the path unchanged
// (B1), and http.StripPrefix hands the same handler the stripped path, so every route answers under both.
func apiRoot(protected http.Handler) http.Handler {
	root := http.NewServeMux()
	root.Handle("/", protected)
	root.Handle("/api/", http.StripPrefix("/api", protected))
	return root
}

// internalPreAuthMultiplier sizes the pre-auth per-IP bucket of /internal/* against the public one (audit M3).
const internalPreAuthMultiplier = 10

// signedInPreAuthMultiplier sizes the pre-auth per-IP bucket of calls that carry a sign-in against the public one.
const signedInPreAuthMultiplier = 10

// preAuthIPLimit is the pre-auth per-IP flood limit (M1) in front of next. /internal/* (Pub/Sub push and Scheduler, OIDC-verified
// inside) gets its own bucket, internalPreAuthMultiplier times the public one: push deliveries arrive from a few shared Google
// addresses, so on the public bucket a fan-out burst was answered 429 and could be dead-lettered after its delivery attempts,
// and public traffic from the same address could spend the push budget (audit M3). Every path still has a per-IP bucket, so a
// flood of junk tokens at /internal/* is still cut off before the OIDC verifier's work. The health probe stays exempt.
//
// A POST with a bearer token gets its own bucket too, signedInPreAuthMultiplier times the public one: one IPv4 address is
// often a mobile carrier's whole NAT pool or an office, and a signed-in person makes a dozen calls a minute. Each of them has
// their own limits behind the token check. Pages and calls without a token, which read Firestore for anyone, keep the small one.
func preAuthIPLimit(cfg config.Config, next http.Handler) http.Handler {
	public := ratelimit.PreAuthIPMiddleware(ratelimit.NewLimiter(cfg.RateLimit.PreAuthIPPerMinute, idleBucketTTL), cfg.TrustedProxyHops, healthPaths)(next)
	internal := ratelimit.PreAuthIPMiddleware(ratelimit.NewLimiter(cfg.RateLimit.PreAuthIPPerMinute*internalPreAuthMultiplier, idleBucketTTL), cfg.TrustedProxyHops, nil)(next)
	signedIn := ratelimit.PreAuthIPMiddleware(ratelimit.NewLimiter(cfg.RateLimit.PreAuthIPPerMinute*signedInPreAuthMultiplier, idleBucketTTL), cfg.TrustedProxyHops, nil)(next)
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch {
		case strings.HasPrefix(r.URL.Path, "/internal/"):
			internal.ServeHTTP(w, r)
		case r.Method == http.MethodPost && strings.HasPrefix(r.Header.Get("Authorization"), "Bearer "):
			signedIn.ServeHTTP(w, r)
		default:
			public.ServeHTTP(w, r)
		}
	})
}

// outerHandler wraps the route table in the layers every request crosses before any route: the pre-auth per-IP
// flood limit, the raw body cap, the /api prefix mount and CORS. Extracted from build (review 2026-12-09).
func outerHandler(cfg config.Config, routes *routeTable) http.Handler {
	// M1: a coarse, pre-auth per-IP token bucket wraps the whole mux â€” /health,
	// /internal/* and every module's Connect handler â€” as plain net/http middleware, so an unauthenticated
	// flood is rejected before it costs any App Check / ID token JWT-verify CPU (that verification happens
	// only once a request reaches a Connect handler's own interceptor chain inside mux, below this layer).
	// This is a *different* Limiter instance from the one ratelimit.Interceptor uses above (rlIP): a
	// request is never counted twice against the same bucket for the two layers.
	//
	// Hardening: http.MaxBytesHandler caps the raw request-body bytes read off the socket (before any
	// decompression) for every route on mux, using the same limits.MaxRequestBytes as
	// connect.WithReadMaxBytes above.
	//
	// Both wrap mux itself, *before* it is mounted twice below â€” so exemptPaths (healthPaths) and every
	// route see the same normalized path regardless of whether the request arrived at "/health" directly or
	// "/api/health" via Firebase Hosting's rewrite (http.StripPrefix runs first on that path, then this
	// same wrapped handler runs against the already-stripped "/health").
	protectedMux := preAuthIPLimit(cfg, http.MaxBytesHandler(routes.mux, limits.MaxRequestBytes))

	// B1: Firebase Hosting's `/api/**` rewrite (firebase.json) forwards the path unchanged, so every route
	// above must also answer under that prefix: apiRoot (routes.go) mounts the same protected mux at "/" and,
	// through http.StripPrefix, at "/api/", so this stays correct as new modules are added.
	// M10: CORS is off unless cfg.CORSAllowedOrigins is non-empty (local dev by default, or an explicit
	// CORS_ALLOWED_ORIGINS elsewhere) â€” see pkg/platform/httpcors's doc comment.
	// Outermost: the trace id is on the context of every route, so the lines of the routes that are not Connect calls join it too.
	return logger.TraceMiddleware(cfg.ProjectID, httpcors.Wrap(cfg.CORSAllowedOrigins, apiRoot(protectedMux)))
}
