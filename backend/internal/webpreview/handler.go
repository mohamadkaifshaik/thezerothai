package webpreview

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"net/http"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"

	"golang.org/x/sync/singleflight"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

var (
	validArticleIDRe = regexp.MustCompile(`^[A-Za-z0-9_-]{16,64}$`)
	validHandleRe    = regexp.MustCompile(`^[A-Za-z0-9_]{1,30}$`)
)

// Deps wires the webpreview Handler.
type Deps struct {
	Origin      string
	Plans       PlanReader
	Posts       PostReader
	Communities CommunityReader
	Rankings    RankingsReader
	Articles    ArticleReader
	Profiles    ProfileReader
	Flags       FlagChecker
	Log         *slog.Logger
	CacheTTL    time.Duration
}

var defaultBrandCard = sync.OnceValue(func() []byte {
	b, _ := RenderBrandCard()
	return b
})

// Handler serves unauthenticated SSR preview pages and dynamic Open Graph PNG cards.
type Handler struct {
	origin   string
	plans    PlanReader
	posts    PostReader
	comms    CommunityReader
	rankings RankingsReader
	articles ArticleReader
	profiles ProfileReader
	flags    FlagChecker
	log      *slog.Logger
	ogCache  *cache.LRU[string, []byte]
	// ogFlight renders one card once for all the requests that arrive while it is not cached.
	ogFlight singleflight.Group
}

// ogRenderTimeout bounds one card's lookups and drawing.
const ogRenderTimeout = 10 * time.Second

// NewHandler constructs a Handler with an in-memory LRU cache for rendered OG PNG images.
func NewHandler(d Deps) *Handler {
	ttl := d.CacheTTL
	if ttl <= 0 {
		ttl = 5 * time.Minute
	}
	origin := strings.TrimRight(strings.TrimSpace(d.Origin), "/")
	if origin == "" {
		origin = "https://dzeroth.com"
	}
	log := d.Log
	if log == nil {
		log = slog.Default()
	}
	return &Handler{
		origin:   origin,
		plans:    d.Plans,
		posts:    d.Posts,
		comms:    d.Communities,
		rankings: d.Rankings,
		articles: d.Articles,
		profiles: d.Profiles,
		flags:    d.Flags,
		log:      log,
		ogCache:  cache.New[string, []byte](256, ttl),
	}
}

func (h *Handler) enabled() bool {
	return h.flags != nil && !h.flags.GloballyOff(FlagName)
}

// appSessionCookie is what the web app sets while somebody is signed in to it (app/lib/core/platform/
// app_session_marker.dart). It names nobody and grants nothing. Firebase Hosting passes on only a cookie of this name,
// and keeps the pages it caches apart by its value.
const (
	appSessionCookie = "__session"
	appSessionValue  = "app"
)

// appSession sends a request from a browser that is signed in to the web app back into it, at the same place: reloading
// a page of the app asks this server for it. The app checks the path again (AppRouter.deepLinkTarget).
func appSession(w http.ResponseWriter, r *http.Request) bool {
	if c, err := r.Cookie(appSessionCookie); err != nil || c.Value != appSessionValue {
		return false
	}
	w.Header().Set("Cache-Control", "private, no-store")
	http.Redirect(w, r, "/welcome?next="+url.QueryEscape(r.URL.Path), http.StatusFound)
	return true
}

// ServePlan handles GET /plans/<19-digit-beacon-id>.
func (h *Handler) ServePlan(w http.ResponseWriter, r *http.Request) {
	h.serveByID(w, r, "/plans/", "webpreview_plan_error", h.plans != nil, func(ctx context.Context, id string) (pageData, error) {
		plan, err := h.plans.GetPublicPlan(ctx, id)
		if err != nil {
			return pageData{}, err
		}
		if plan == nil {
			return pageData{}, ErrNotFound
		}
		return pageData{
			Kind: "plan",
			Meta: buildPlanMeta(h.origin, plan),
			Plan: plan,
		}, nil
	})
}

// ServePost handles GET /post/<19-digit-post-id>.
func (h *Handler) ServePost(w http.ResponseWriter, r *http.Request) {
	h.serveByID(w, r, "/post/", "webpreview_post_error", h.posts != nil, func(ctx context.Context, id string) (pageData, error) {
		post, err := h.posts.GetPublicPost(ctx, id)
		if err != nil {
			return pageData{}, err
		}
		if post == nil {
			return pageData{}, ErrNotFound
		}
		return pageData{
			Kind: "post",
			Meta: buildPostMeta(h.origin, post),
			Post: post,
		}, nil
	})
}

// ServeCommunity handles GET /communities/<19-digit-community-id>.
func (h *Handler) ServeCommunity(w http.ResponseWriter, r *http.Request) {
	h.serveByID(w, r, "/communities/", "webpreview_community_error", h.comms != nil, func(ctx context.Context, id string) (pageData, error) {
		c, err := h.comms.GetPublicCommunity(ctx, id)
		if err != nil {
			return pageData{}, err
		}
		if c == nil {
			return pageData{}, ErrNotFound
		}
		return pageData{
			Kind:      "community",
			Meta:      buildCommunityMeta(h.origin, c),
			Community: c,
		}, nil
	})
}

// ServeArticle handles GET /articles/<article-id>.
func (h *Handler) ServeArticle(w http.ResponseWriter, r *http.Request) {
	serveTyped(h, w, r, "/articles/", "webpreview_article_error", h.articles != nil, validArticleIDRe.MatchString,
		func(ctx context.Context, id string) (*ArticlePreview, error) {
			return h.articles.GetPublicArticle(ctx, id)
		},
		func(a *ArticlePreview) pageData {
			return pageData{Kind: "article", Meta: buildArticleMeta(h.origin, a), Article: a}
		},
	)
}

// ServeProfile handles GET /profile/<handle>.
func (h *Handler) ServeProfile(w http.ResponseWriter, r *http.Request) {
	serveTyped(h, w, r, "/profile/", "webpreview_profile_error", h.profiles != nil, validHandleRe.MatchString,
		func(ctx context.Context, handle string) (*ProfilePreview, error) {
			return h.profiles.GetPublicProfile(ctx, handle)
		},
		func(p *ProfilePreview) pageData {
			return pageData{Kind: "profile", Meta: buildProfileMeta(h.origin, p), Profile: p}
		},
	)
}

func serveTyped[T any](
	h *Handler,
	w http.ResponseWriter,
	r *http.Request,
	prefix, logEvent string,
	ready bool,
	valid func(string) bool,
	get func(context.Context, string) (*T, error),
	build func(*T) pageData,
) {
	h.serveByKey(w, r, prefix, logEvent, ready, valid, func(ctx context.Context, key string) (pageData, error) {
		v, err := get(ctx, key)
		if err != nil {
			return pageData{}, err
		}
		if v == nil {
			return pageData{}, ErrNotFound
		}
		return build(v), nil
	})
}

func (h *Handler) serveByID(
	w http.ResponseWriter,
	r *http.Request,
	prefix string,
	logEvent string,
	ready bool,
	fetch func(context.Context, string) (pageData, error),
) {
	h.serveByKey(w, r, prefix, logEvent, ready, ids.ValidPostID, fetch)
}

func (h *Handler) serveByKey(
	w http.ResponseWriter,
	r *http.Request,
	prefix string,
	logEvent string,
	ready bool,
	valid func(string) bool,
	fetch func(context.Context, string) (pageData, error),
) {
	if r.Method != http.MethodGet && r.Method != http.MethodHead {
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	if appSession(w, r) {
		return
	}
	if !h.enabled() || !ready {
		h.renderNotFound(w, r)
		return
	}
	key := strings.TrimPrefix(r.URL.Path, prefix)
	if key == "" || strings.Contains(key, "/") || !valid(key) {
		h.renderNotFound(w, r)
		return
	}
	data, err := fetch(r.Context(), key)
	if err != nil {
		h.renderFailure(w, r, logEvent, err)
		return
	}
	h.renderHTML(w, r, http.StatusOK, data)
}

// ServeRankings handles:
//   - GET /rankings/creator/<handle>
//   - GET /rankings/creator/<handle>/<window>
//   - GET /rankings/<scope>/<geo>/<window>/<category>
func (h *Handler) ServeRankings(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet && r.Method != http.MethodHead {
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	if appSession(w, r) {
		return
	}
	if !h.enabled() || h.rankings == nil {
		h.renderNotFound(w, r)
		return
	}
	tail := strings.Trim(strings.TrimPrefix(r.URL.Path, "/rankings/"), "/")
	parts := strings.Split(tail, "/")

	// Individual creator rank: /rankings/creator/<handle>[/<window>]
	if len(parts) >= 2 && parts[0] == "creator" && len(parts) <= 3 {
		handle := parts[1]
		win := "week"
		if len(parts) == 3 {
			if parts[2] != "week" && parts[2] != "month" {
				h.renderNotFound(w, r)
				return
			}
			win = parts[2]
		}
		cr, err := h.rankings.GetPublicCreatorRank(r.Context(), handle, win)
		if err == nil && cr == nil {
			err = ErrNotFound
		}
		if err != nil {
			h.renderFailure(w, r, "webpreview_creator_rank_error", err)
			return
		}
		h.renderHTML(w, r, http.StatusOK, pageData{
			Kind:        "creator_rank",
			Meta:        buildCreatorRankMeta(h.origin, cr),
			CreatorRank: cr,
		})
		return
	}

	// Regional Top-10 leaderboard: /rankings/<scope>/<geo>/<window>/<category>
	if len(parts) == 4 {
		scope, geo, win, cat := parts[0], parts[1], parts[2], parts[3]
		if scope == "district" { // the City tier's old name: links shared before the rename
			http.Redirect(w, r, "/rankings/city/"+url.PathEscape(geo)+"/"+url.PathEscape(win)+"/"+url.PathEscape(cat), http.StatusMovedPermanently)
			return
		}
		lb, err := h.rankings.GetPublicLeaderboard(r.Context(), scope, geo, win, cat)
		if err == nil && lb == nil {
			err = ErrNotFound
		}
		if err != nil {
			h.renderFailure(w, r, "webpreview_rankings_error", err)
			return
		}
		h.renderHTML(w, r, http.StatusOK, pageData{
			Kind:        "rankings",
			Meta:        buildLeaderboardMeta(h.origin, lb),
			Leaderboard: lb,
		})
		return
	}

	h.renderNotFound(w, r)
}

// ServeOGImage handles dynamic 1200x630 PNG OG cards under /og/:
//   - /og/default.png
//   - /og/plan/<19-digit-id>.png
//   - /og/post/<19-digit-id>.png
//   - /og/community/<19-digit-id>.png
//   - /og/rankings/<scope>/<geo>/<window>/<category>.png
//   - /og/creator/<handle>/<window>.png
//   - /og/media/<19-digit-post-id>/<index>-thumb and -video (serveOGMedia: a redirect to a signed media URL)
func (h *Handler) ServeOGImage(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet && r.Method != http.MethodHead {
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	if !h.enabled() {
		h.writePNG(w, r, defaultBrandCard(), false)
		return
	}

	tail := strings.TrimPrefix(r.URL.Path, "/og/")
	if rest, ok := strings.CutPrefix(tail, "media/"); ok {
		h.serveOGMedia(w, r, rest)
		return
	}
	if tail == "default.png" {
		h.writePNG(w, r, defaultBrandCard(), true)
		return
	}
	if !strings.HasSuffix(tail, ".png") {
		h.writePNG(w, r, defaultBrandCard(), false)
		return
	}
	key := "og:" + tail
	if cached, ok := h.ogCache.Get(key); ok {
		h.writePNG(w, r, cached, true)
		return
	}

	// Detached: the request that renders may hang up while others wait for the card.
	ctx := context.WithoutCancel(r.Context())
	v, err, _ := h.ogFlight.Do(key, func() (any, error) {
		png, err := h.renderOG(ctx, strings.TrimSuffix(tail, ".png"))
		if err == nil && len(png) > 0 {
			h.ogCache.Set(key, png)
		}
		return png, err
	})
	pngBytes, _ := v.([]byte)
	if err != nil || len(pngBytes) == 0 {
		h.writePNG(w, r, defaultBrandCard(), false)
		return
	}
	h.writePNG(w, r, pngBytes, true)
}

// renderOG draws the card of one /og/ path (without .png); nil when there is nothing public there.
func (h *Handler) renderOG(ctx context.Context, path string) ([]byte, error) {
	ctx, cancel := context.WithTimeout(ctx, ogRenderTimeout)
	defer cancel()
	parts := strings.Split(path, "/")

	var (
		pngBytes []byte
		err      error
	)
	switch {
	case len(parts) == 2 && parts[0] == "plan" && ids.ValidPostID(parts[1]) && h.plans != nil:
		plan, pErr := h.plans.GetPublicPlan(ctx, parts[1])
		if pErr == nil && plan != nil {
			pngBytes, err = RenderPlanCard(plan)
		}
	case len(parts) == 2 && parts[0] == "post" && ids.ValidPostID(parts[1]) && h.posts != nil:
		post, pErr := h.posts.GetPublicPost(ctx, parts[1])
		if pErr == nil && post != nil {
			pngBytes, err = RenderPostCard(post)
		}
	case len(parts) == 2 && parts[0] == "community" && ids.ValidPostID(parts[1]) && h.comms != nil:
		c, cErr := h.comms.GetPublicCommunity(ctx, parts[1])
		if cErr == nil && c != nil {
			pngBytes, err = RenderCommunityCard(c)
		}
	case len(parts) == 5 && parts[0] == "rankings" && h.rankings != nil:
		lb, lErr := h.rankings.GetPublicLeaderboard(ctx, parts[1], parts[2], parts[3], parts[4])
		if lErr == nil && lb != nil {
			pngBytes, err = RenderLeaderboardCard(lb)
		}
	case len(parts) == 3 && parts[0] == "creator" && h.rankings != nil:
		cr, cErr := h.rankings.GetPublicCreatorRank(ctx, parts[1], parts[2])
		if cErr == nil && cr != nil {
			pngBytes, err = RenderCreatorRankCard(cr)
		}
	case len(parts) == 2 && parts[0] == "article" && validArticleIDRe.MatchString(parts[1]) && h.articles != nil:
		a, aErr := h.articles.GetPublicArticle(ctx, parts[1])
		if aErr == nil && a != nil {
			pngBytes, err = RenderArticleCard(a)
		}
	case len(parts) == 2 && parts[0] == "profile" && validHandleRe.MatchString(parts[1]) && h.profiles != nil:
		p, pErr := h.profiles.GetPublicProfile(ctx, parts[1])
		if pErr == nil && p != nil {
			pngBytes, err = RenderProfileCard(p)
		}
	}
	return pngBytes, err
}

func (h *Handler) renderNotFound(w http.ResponseWriter, r *http.Request) {
	h.renderHTML(w, r, http.StatusNotFound, pageData{
		Kind: "not_found",
		Meta: buildNotFoundMeta(h.origin, r.URL.Path),
	})
}

// failureRetryAfter is what a browser or crawler is told to wait after a failed read, in seconds.
const failureRetryAfter = "60"

// renderFailure answers a page that could not be read. Only ErrNotFound is the not-public page: any other failure is ours and
// temporary, so it is a 503 a crawler retries. A 404 with noindex would drop a live page from search results.
func (h *Handler) renderFailure(w http.ResponseWriter, r *http.Request, logEvent string, err error) {
	if errors.Is(err, ErrNotFound) {
		h.renderNotFound(w, r)
		return
	}
	h.log.WarnContext(r.Context(), logEvent, "err", logger.ScrubErr(err).Error())
	meta := buildNotFoundMeta(h.origin, r.URL.Path)
	meta.NoIndex = false
	w.Header().Set("Retry-After", failureRetryAfter)
	h.renderHTML(w, r, http.StatusServiceUnavailable, pageData{Kind: "not_found", Meta: meta, RetryPath: r.URL.EscapedPath()})
}

func (h *Handler) renderHTML(w http.ResponseWriter, r *http.Request, status int, data pageData) {
	var buf bytes.Buffer
	if err := pageTemplates.ExecuteTemplate(&buf, "layout", data); err != nil {
		h.log.ErrorContext(r.Context(), "webpreview_template_error", "err", logger.ScrubErr(err).Error())
		http.Error(w, "internal error", http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("X-Content-Type-Options", "nosniff")
	w.Header().Set("X-Frame-Options", "DENY")
	w.Header().Set("Referrer-Policy", "strict-origin-when-cross-origin")
	w.Header().Set("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; font-src 'self'; img-src 'self' https:; media-src 'self' https://storage.googleapis.com; base-uri 'none'; frame-ancestors 'none'")
	if status == http.StatusOK {
		w.Header().Set("Cache-Control", "public, max-age=60, s-maxage=300")
		// Signed in, the same address answers with a redirect into the app (appSession): the browser's own copy of the
		// logged-out page must not outlive the sign-in.
		w.Header().Set("Vary", "Cookie")
	} else {
		w.Header().Set("Cache-Control", "no-store")
	}
	w.WriteHeader(status)
	if r.Method != http.MethodHead {
		_, _ = w.Write(buf.Bytes())
	}
}

func (h *Handler) writePNG(w http.ResponseWriter, r *http.Request, data []byte, cacheable bool) {
	w.Header().Set("Content-Type", "image/png")
	w.Header().Set("X-Content-Type-Options", "nosniff")
	if cacheable {
		w.Header().Set("Cache-Control", "public, max-age=300, s-maxage=600")
	} else {
		w.Header().Set("Cache-Control", "public, max-age=60")
	}
	w.WriteHeader(http.StatusOK)
	if r.Method != http.MethodHead {
		_, _ = w.Write(data) //nolint:gosec // G705: server-encoded PNG bytes served with image/png and nosniff
	}
}

// ogMediaRedirectMaxAge is how long a crawler or shared cache may keep an /og/media/ redirect. Keep it well under the
// lifetime of the signed URLs the PostReader returns (apiserver's webPreviewSignedURLTTL), so a cached redirect never
// points at an expired URL.
const ogMediaRedirectMaxAge = 10 * time.Minute

// serveOGMedia handles /og/media/<post-id>/<index>-thumb and /og/media/<post-id>/<index>-video: the preview image and
// video of a public post. Link unfurlers (WhatsApp, X, Telegram, iMessage) cache the og:image URL far longer than a
// signed URL lives, so the tag names this stable route; each fetch reads the post again through the PostReader (which
// refuses posts that are gone, private or protected and returns signed media URLs) and redirects to the fresh URL.
// Sensitive media and a URL the reader could not sign (empty) fall back to the generated cards.
func (h *Handler) serveOGMedia(w http.ResponseWriter, r *http.Request, rest string) {
	postID, item, ok := strings.Cut(rest, "/")
	idxText, kind, ok2 := strings.Cut(item, "-")
	idx, err := strconv.Atoi(idxText)
	if !ok || !ok2 || err != nil || idx < 0 || idx >= 20 || (kind != "thumb" && kind != "video") || !ids.ValidPostID(postID) || h.posts == nil {
		h.mediaNotFound(w)
		return
	}
	post, err := h.posts.GetPublicPost(r.Context(), postID)
	if err != nil || post == nil || idx >= len(post.Media) {
		if err != nil && !errors.Is(err, ErrNotFound) {
			h.log.WarnContext(r.Context(), "webpreview_og_media_error", "err", logger.ScrubErr(err).Error())
		}
		h.mediaNotFound(w)
		return
	}
	m := post.Media[idx]
	target := m.ThumbURL
	switch {
	case m.Sensitive:
		h.redirect(w, r, h.origin+"/og/default.png")
		return
	case kind == "video" && !m.IsVideo():
		h.mediaNotFound(w)
		return
	case kind == "video":
		target = m.URL
	case target == "" && !m.IsVideo():
		target = m.URL
	}
	if target == "" {
		h.redirect(w, r, h.origin+"/og/post/"+postID+".png")
		return
	}
	h.redirect(w, r, target)
}

// ogMediaHost is the only host besides the preview origin that /og/media/ redirects to: Cloud Storage, where the media
// bucket's signed URLs point.
const ogMediaHost = "https://storage.googleapis.com/"

// redirect sends a 302 to an /og/ card on this origin or to a signed Cloud Storage URL, and nowhere else: the target
// comes from the PostReader, never from the request, and anything outside those two prefixes is answered with the
// post-less default card instead of followed.
func (h *Handler) redirect(w http.ResponseWriter, r *http.Request, to string) {
	if !strings.HasPrefix(to, h.origin+"/og/") && !strings.HasPrefix(to, ogMediaHost) {
		h.log.Warn("webpreview_og_media_unexpected_target")
		to = h.origin + "/og/default.png"
	}
	w.Header().Set("Cache-Control", "public, max-age="+strconv.Itoa(int(ogMediaRedirectMaxAge.Seconds())))
	w.Header().Set("Referrer-Policy", "no-referrer")
	http.Redirect(w, r, to, http.StatusFound) //nolint:gosec // G710: target is limited to this origin's /og/ cards or Cloud Storage just above
}

func (h *Handler) mediaNotFound(w http.ResponseWriter) {
	w.Header().Set("Cache-Control", "no-store")
	http.Error(w, "not found", http.StatusNotFound)
}
