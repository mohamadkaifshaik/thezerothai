// Package httpcors provides the browser CORS wrapper for the Connect mux (M10). CORS is plain net/http
// middleware around the whole mux, not a Connect interceptor: preflight OPTIONS requests never carry a
// Connect procedure and would never reach a Connect handler or its interceptor chain.
//
// Firebase Hosting's `/api/**` rewrite means dev/prod web traffic to the API is
// always same-origin, so CORS is off by default outside local dev — this package only ever does anything
// when config.Config.CORSAllowedOrigins is non-empty (local dev's Flutter web client, or an explicit
// CORS_ALLOWED_ORIGINS override for the rare case web needs to call the Cloud Run URL directly).
package httpcors

import (
	"net/http"

	connectcors "connectrpc.com/cors"
	"github.com/rs/cors"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/clientinfo"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ticks"
)

// maxAgeSeconds bounds how long a browser caches a preflight response (2h): long enough to avoid a
// preflight round trip on every call, short enough that a Terraform origin-allowlist change takes effect
// quickly.
const maxAgeSeconds = 2 * 60 * 60

// Wrap returns next unchanged if origins is empty (CORS off, the default outside local — see the package
// doc comment); otherwise it wraps next with a CORS handler allowing exactly those origins for Connect's
// unary protocols (Connect JSON/binary, gRPC-web).
func Wrap(origins []string, next http.Handler) http.Handler {
	if len(origins) == 0 {
		return next
	}
	c := cors.New(cors.Options{
		AllowedOrigins: origins,
		AllowedMethods: connectcors.AllowedMethods(),
		// The app's own request headers: the ID token, App Check, the per-call X-Request-Id (sent since Phase 0), the
		// X-Dz-Client capability header (plan 6 section 3.1), X-Dz-Ticks (the app draws verified ticks; no user data) and
		// X-Dz-Refresh (a manual refresh of creator insights, identity.InsightsRefreshHeader) and X-Dz-Device-Proof (a
		// device's signature over a key upload or sign-out, keys.DeviceProofHeader) and X-Dz-Session-Was (the session a
		// confirmed sign-in continues, identity.SessionWasHeader).
		// Only local web development calls cross-origin; production web is same-origin through Firebase Hosting and
		// never preflights.
		AllowedHeaders: append(connectcors.AllowedHeaders(), "Authorization", authn.AppCheckHeader, "X-Request-Id", clientinfo.Header, ticks.CapabilityHeader, "X-Dz-Refresh", "X-Dz-Scheduled", "X-Dz-Device-Proof", "X-Dz-Session-Was"),
		ExposedHeaders: append(connectcors.ExposedHeaders(), "X-Dz-Scheduled"),
		MaxAge:         maxAgeSeconds,
		// No cookies/credentials are used for auth (Firebase ID tokens go in the Authorization header), so
		// AllowCredentials stays false — the safer default, and it lets AllowedOrigins keep using "*"
		// wildcards (e.g. "http://localhost:*"), which CORS forbids once credentials are allowed.
		AllowCredentials: false,
	})
	return c.Handler(next)
}
