package apiserver

import (
	"log/slog"
	"net/http"
	"net/url"
	"strings"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/waitlist"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// Waitlist limits. A person submits once or twice; these only stop a script, and stay loose enough for many people
// behind one carrier-grade NAT address. The global cap keeps a distributed
// flood well inside the Firestore free tier's 20,000 writes a day (per instance; Cloud Run max-instances bounds it).
const (
	waitlistPerIPPer10Min = 10
	waitlistPerIPPerDay   = 60
	waitlistGlobalPerHour = 600
)

// registerWaitlist mounts POST /waitlist (public; listed in publicRoutes). Through Firebase Hosting it is reached as
// /api/waitlist, same-origin with the landing page, so the site CSP's connect-src 'self' already covers it.
func registerWaitlist(routes *routeTable, cfg config.Config, log *slog.Logger, fs *firestore.Client) {
	h := waitlist.NewHandler(waitlist.HandlerDeps{
		Store:          waitlist.NewFirestoreStore(fs),
		AllowedOrigins: waitlistOrigins(cfg),
		ClientKey: func(r *http.Request) (string, bool) {
			return ratelimit.IPBudgetKey(ratelimit.ResolveClientIP(r.Header, cfg.TrustedProxyHops).IP)
		},
		PerIP:      ratelimit.NewLimiterWindow(waitlistPerIPPer10Min, 10*time.Minute, 10*time.Minute),
		PerIPDaily: ratelimit.NewLimiterWindow(waitlistPerIPPerDay, 24*time.Hour, 24*time.Hour),
		Global:     ratelimit.NewLimiterWindow(waitlistGlobalPerHour, time.Hour, time.Hour),
		Log:        log,
	})
	routes.public("/waitlist", h)
}

// waitlistOrigins are the site origins a signup may come from: the public web origin and its www twin, the
// project's two Firebase Hosting domains, and the CORS origins (local dev).
func waitlistOrigins(cfg config.Config) []string {
	var out []string
	if o := strings.TrimRight(cfg.PublicWebOrigin, "/"); o != "" {
		out = append(out, o)
		if u, err := url.Parse(o); err == nil && u.Host != "" && !strings.HasPrefix(u.Host, "www.") && strings.Count(u.Hostname(), ".") == 1 {
			out = append(out, u.Scheme+"://www."+u.Host)
		}
	}
	if cfg.ProjectID != "" {
		out = append(out, "https://"+cfg.ProjectID+".web.app", "https://"+cfg.ProjectID+".firebaseapp.com")
	}
	return append(out, cfg.CORSAllowedOrigins...)
}
