package apiserver

import (
	"context"
	"log/slog"
	"strings"
	"sync"
	"time"

	"golang.org/x/sync/errgroup"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
)

// Public previews (webpreview) are served to crawlers and logged-out browsers, outside the Connect interceptor that signs
// media for the app (media_delivery.go). The media bucket refuses unsigned reads, so every serving-bucket reference a
// preview adapter hands to webpreview goes through previewMedia.signAll first.
//
// A preview's signed URL must outlive every cache in front of it: the HTML page (s-maxage 300 s) and the /og/media/
// redirect (webpreview.ogMediaRedirectMaxAge, 10 min). Each URL is signed for webPreviewSignedURLTTL and reused for at
// most webPreviewSignCacheTTL, so whatever is served still has at least 30 minutes to run.
const (
	webPreviewSignedURLTTL  = time.Hour
	webPreviewSignCacheTTL  = 30 * time.Minute
	webPreviewSignCacheSize = 1024
	// webPreviewSignBudget is the most time a page waits for the URLs it signs together.
	webPreviewSignBudget = 3 * time.Second
)

type previewMedia struct {
	// prefix is MEDIA_PUBLIC_BASE_URL with a trailing slash; sign is nil where references are served as they are (local,
	// against the Storage emulator, like the app interceptor).
	prefix string
	sign   func(context.Context, string, time.Duration) (string, error)
	cache  *cache.LRU[string, string]
	log    *slog.Logger
	budget time.Duration // webPreviewSignBudget; tests shorten it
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
		budget: webPreviewSignBudget,
	}
}

// signed is signAll for one reference.
func (p previewMedia) signed(ctx context.Context, raw string) string { return p.signAll(ctx, raw)[raw] }

// signAll maps each reference of a page to what the page shows for it: a signed URL when it is a serving-bucket reference,
// the reference unchanged when it is anything else (empty, or not a media object), and "" when it cannot be signed within
// the page's budget: the templates then show their fallback, and the unsigned reference (403) is never emitted.
func (p previewMedia) signAll(ctx context.Context, raws ...string) map[string]string {
	out := make(map[string]string, len(raws))
	names := map[string]string{} // reference -> object still to sign
	for _, raw := range raws {
		name, found := strings.CutPrefix(raw, p.prefix)
		if p.sign == nil || !found || !servingName.MatchString(name) {
			out[raw] = raw
			continue
		}
		u, ok := p.cache.Get(name)
		if out[raw] = u; !ok {
			names[raw] = name
		}
	}
	if len(names) == 0 {
		return out
	}
	ctx, cancel := context.WithTimeout(ctx, p.budget)
	defer cancel()
	var (
		mu sync.Mutex
		g  errgroup.Group
	)
	g.SetLimit(mediaSignConcurrency)
	for raw, name := range names {
		g.Go(mw.RecoverGo(ctx, p.log, "webpreview/media_sign", func() error {
			if ctx.Err() != nil {
				return nil
			}
			u, err := p.sign(ctx, name, webPreviewSignedURLTTL)
			if err != nil {
				p.log.WarnContext(ctx, "webpreview_media_sign_failed", "error", logger.ScrubErr(err).Error())
				return nil
			}
			p.cache.Set(name, u)
			mu.Lock()
			defer mu.Unlock()
			out[raw] = u
			return nil
		}))
	}
	_ = g.Wait()
	return out
}

// previewMediaSigner is the signer previews use: the serving bucket's, wherever the app's responses are signed too (dev
// and prod, interceptors_wiring.go); nil elsewhere.
func previewMediaSigner(cfg config.Config, m *mediaModule) func(context.Context, string, time.Duration) (string, error) {
	if m == nil || m.delivery == nil || (cfg.Env != "prod" && cfg.Env != "dev") {
		return nil
	}
	return m.delivery.sign
}
