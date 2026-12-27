// Package pubsubpush verifies the Google-signed OIDC tokens Pub/Sub push subscriptions and Cloud
// Scheduler attach to requests against /internal/*. These endpoints are never
// reachable through the public Connect handlers; they're plain http.Handlers behind this middleware.
package pubsubpush

import (
	"context"
	"log/slog"
	"net/http"
	"strings"

	"google.golang.org/api/idtoken"
)

// Verifier checks that an incoming request carries a valid OIDC token whose audience matches this
// service's URL and whose verified `email` claim is one of the allowed push/scheduler service accounts.
type Verifier struct {
	audience      string
	allowedEmails map[string]struct{}
	validate      func(ctx context.Context, idToken, audience string) (*idtoken.Payload, error)
}

// NewVerifier builds a Verifier. audience is normally the Cloud Run service URL (the value configured
// on the Pub/Sub push subscription / Scheduler job's OIDC token audience).
func NewVerifier(audience string, allowedEmails ...string) *Verifier {
	set := make(map[string]struct{}, len(allowedEmails))
	for _, e := range allowedEmails {
		if e != "" {
			set[e] = struct{}{}
		}
	}
	return &Verifier{audience: audience, allowedEmails: set, validate: idtoken.Validate}
}

// reject answers a refused call and logs why: a wrong audience or caller after a deploy otherwise shows only as Pub/Sub retries.
// Never the token or the caller's address.
func reject(w http.ResponseWriter, r *http.Request, status int, reason string) {
	slog.WarnContext(r.Context(), "internal_auth_rejected", "reason", reason, "status", status)
	text := "unauthorized"
	if status == http.StatusForbidden {
		text = "forbidden"
	}
	http.Error(w, text, status)
}

// Middleware wraps an internal handler, rejecting any request without a valid, authorized OIDC token.
func (v *Verifier) Middleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if v == nil || v.audience == "" || len(v.allowedEmails) == 0 {
			reject(w, r, http.StatusUnauthorized, "not_configured")
			return
		}
		authz := r.Header.Get("Authorization")
		const prefix = "Bearer "
		if !strings.HasPrefix(authz, prefix) {
			reject(w, r, http.StatusUnauthorized, "no_bearer_token")
			return
		}
		token := strings.TrimPrefix(authz, prefix)
		validate := v.validate
		if validate == nil {
			validate = idtoken.Validate
		}
		payload, err := validate(r.Context(), token, v.audience)
		if err != nil {
			reject(w, r, http.StatusUnauthorized, "invalid_token")
			return
		}
		verified, _ := payload.Claims["email_verified"].(bool)
		email, _ := payload.Claims["email"].(string)
		if !verified {
			reject(w, r, http.StatusForbidden, "email_not_verified")
			return
		}
		if _, ok := v.allowedEmails[email]; !ok {
			reject(w, r, http.StatusForbidden, "caller_not_allowed")
			return
		}
		next.ServeHTTP(w, r)
	})
}
