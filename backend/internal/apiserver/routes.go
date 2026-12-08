package apiserver

import (
	"fmt"
	"net/http"

	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/internal/billing"
	"github.com/dzeroth/dzeroth/backend/internal/realtime"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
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
	"/health":    "Cloud Run startup/liveness probe; returns a fixed body and touches no data",
	"/healthz":   "alias of /health for tooling that expects it (*.run.app reserves paths ending in z, so only in-container callers use it)",
	"/og/":       "server-rendered 1200x630 PNG Open Graph cards for public plans, posts, and opted-in rankings; fail-closed, LRU-cached, never emits UID or PublicID",
	"/plans/":    "read-only SSR web preview and OG tags for public plans (community-scoped, hidden, and inactive organiser plans return 404; never emits UID or PublicID)",
	"/post/":     "read-only SSR web preview and OG tags for public posts and videos (protected, hidden, and inactive authors return 404; never emits UID or PublicID)",
	"/rankings/": "read-only SSR web preview and OG tags for opted-in regional Top-10 leaderboards and handle-addressed creator ranks (DPDP fail-closed; never emits UID or PublicID)",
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
	records         []routeRecord
}

// newRouteTable builds the table. interceptors is the one interceptor chain every Connect service gets;
// protectInternal wraps /internal/* handlers (the OIDC verifier, or the identity function only in ENV=local).
func newRouteTable(interceptors connect.HandlerOption, protectInternal func(http.Handler) http.Handler) *routeTable {
	return &routeTable{
		mux: http.NewServeMux(),
		// connect.WithReadMaxBytes caps the *decompressed* body at the codec layer (a gzip-bomb guard);
		// http.MaxBytesHandler in build caps the raw bytes before it.
		connectOpts:     []connect.HandlerOption{interceptors, connect.WithReadMaxBytes(limits.MaxRequestBytes)},
		protectInternal: protectInternal,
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
	t.add("/webhooks/revenuecat", h, routeBillingWebhook)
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

func (t *routeTable) add(pattern string, h http.Handler, class routeClass) {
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
