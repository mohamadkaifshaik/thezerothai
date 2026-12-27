package apiserver

import (
	"context"
	"log/slog"
	"strings"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// Public previews (webpreview) are served to crawlers and logged-out browsers, outside the Connect interceptor that signs
// media for the app (media_delivery.go). The media bucket refuses unsigned reads, so every serving-bucket reference a
// preview adapter hands to webpreview goes through previewMedia.sign first.
//
// A preview's signed URL must outlive every cache in front of it: the HTML page (s-maxage 300 s) and the /og/media/
// redirect (webpreview.ogMediaRedirectMaxAge, 10 min). Each URL is signed for webPreviewSignedURLTTL and reused for at
// most webPreviewSignCacheTTL, so whatever is served still has at least 30 minutes to run.
const (
	webPreviewSignedURLTTL  = time.Hour
	webPreviewSignCacheTTL  = 30 * time.Minute
	webPreviewSignCacheSize = 1024
)

type previewMedia struct {
	// prefix is MEDIA_PUBLIC_BASE_URL with a trailing slash; sign is nil where references are served as they are (local,
	// against the Storage emulator, like the app interceptor).
	prefix string
	sign   func(context.Context, string, time.Duration) (string, error)
	cache  *cache.LRU[string, string]
	log    *slog.Logger
}

func newPreviewMedia(base string, sign func(context.Context, string, time.Duration) (string, error), log *slog.Logger) previewMedia {
	if log == nil {
		log = slog.Default()
	}
	return previewMedia{
		prefix: strings.TrimRight(base, "/") + "/",
		sign:   sign,
		cache:  cache.New[string, string](webPreviewSignCacheSize, webPreviewSignCacheTTL),
		log:    log,
	}
}

// signed returns raw as a signed URL when it is a serving-bucket reference, raw unchanged when it is anything else (empty,
// or not a media object), and "" when a reference cannot be signed: the templates then show their fallback, and the
// unsigned reference (403) is never emitted.
func (p previewMedia) signed(ctx context.Context, raw string) string {
	if p.sign == nil || raw == "" {
		return raw
	}
	name, found := strings.CutPrefix(raw, p.prefix)
	if !found || !servingName.MatchString(name) {
		return raw
	}
	if u, ok := p.cache.Get(name); ok {
		return u
	}
	u, err := p.sign(ctx, name, webPreviewSignedURLTTL)
	if err != nil {
		p.log.WarnContext(ctx, "webpreview_media_sign_failed", "error", logger.ScrubErr(err).Error())
		return ""
	}
	p.cache.Set(name, u)
	return u
}

// previewMediaSigner is the signer previews use: the serving bucket's, wherever the app's responses are signed too (dev
// and prod, interceptors_wiring.go); nil elsewhere.
func previewMediaSigner(cfg config.Config, m *mediaModule) func(context.Context, string, time.Duration) (string, error) {
	if m == nil || m.delivery == nil || (cfg.Env != "prod" && cfg.Env != "dev") {
		return nil
	}
	return m.delivery.sign
}
