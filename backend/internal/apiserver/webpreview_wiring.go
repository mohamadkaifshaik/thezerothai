package apiserver

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"strings"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/articles"
	"github.com/dzeroth/dzeroth/backend/internal/beacons"
	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/rankings"
	"github.com/dzeroth/dzeroth/backend/internal/webpreview"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// webPreviewCommunityAdapter serves the public header of a community (name, description, member count, archived) and
// nothing about its people. It fails closed with the one ErrNotFound unless Communities is on for every caller (a staged
// rollout stays private), and for a missing or SUSPENDED community.
type webPreviewCommunityAdapter struct {
	reader communities.Reader
	flags  *flags.Registry
}

func (a webPreviewCommunityAdapter) GetPublicCommunity(ctx context.Context, communityID string) (*webpreview.CommunityPreview, error) {
	if a.reader == nil || !a.flags.GloballyOn(communities.FlagName) {
		return nil, webpreview.ErrNotFound
	}
	if communities.ValidateCommunityID(communityID) != nil {
		return nil, webpreview.ErrNotFound
	}
	c, err := a.reader.Get(ctx, communityID)
	if err != nil {
		if errors.Is(err, communities.ErrNotFound) {
			return nil, webpreview.ErrNotFound
		}
		return nil, err
	}
	// A private community is named only inside the app: nothing of it goes to crawlers and logged-out visitors.
	if c.Private() {
		return nil, webpreview.ErrNotFound
	}
	if c.Status != communities.StatusActive && c.Status != communities.StatusArchived {
		return nil, webpreview.ErrNotFound
	}
	return &webpreview.CommunityPreview{
		CommunityID: c.ID,
		Name:        c.Name,
		Description: c.Description,
		MemberCount: max(c.MemberCount, 0),
		Archived:    c.Status == communities.StatusArchived,
	}, nil
}

type webPreviewPlanAdapter struct {
	reader beacons.PublicReader
	media  previewMedia
}

func (a webPreviewPlanAdapter) GetPublicPlan(ctx context.Context, beaconID string) (*webpreview.PlanPreview, error) {
	if a.reader == nil {
		return nil, webpreview.ErrNotFound
	}
	v, err := a.reader.GetPublicBeacon(ctx, beaconID)
	if err != nil {
		if errors.Is(err, beacons.ErrNotFound) {
			return nil, webpreview.ErrNotFound
		}
		return nil, err
	}
	return &webpreview.PlanPreview{
		BeaconID:      v.BeaconID,
		Title:         v.Title,
		Details:       v.Details,
		Activity:      string(v.Activity),
		Venue:         v.Venue,
		AreaLabel:     v.AreaLabel,
		StartAt:       v.StartAt,
		EndAt:         v.EndAt,
		DurationMin:   v.DurationMin,
		OpenSpots:     v.OpenSpots,
		AcceptedCount: v.AcceptedCount,
		Cost:          string(v.Cost),
		ChatPref:      string(v.ChatPref),
		Status:        string(v.Status),
		Organiser: webpreview.AuthorInfo{
			Handle:               v.OrganiserHandle,
			DisplayName:          v.OrganiserDisplayName,
			AvatarURL:            a.media.signed(ctx, v.OrganiserAvatarURL),
			Verified:             v.OrganiserVerified,
			SubscriptionVerified: v.OrganiserSubscriptionVerified,
		},
	}, nil
}

type webPreviewPostAdapter struct {
	media          previewMedia
	posts          posts.Reader
	directory      identity.Directory
	protected      *identity.ProtectedSetLoader
	plans          beacons.PublicReader
	flags          *flags.Registry
	viewsThreshold int64
	now            func() time.Time
}

func (a webPreviewPostAdapter) GetPublicPost(ctx context.Context, postID string) (*webpreview.PostPreview, error) {
	if a.posts == nil || a.directory == nil {
		return nil, webpreview.ErrNotFound
	}
	if a.flags != nil && a.flags.GloballyOff(posts.FlagName) {
		return nil, webpreview.ErrNotFound
	}
	p, err := a.posts.Get(ctx, postID)
	if err != nil {
		if errors.Is(err, posts.ErrNotFound) {
			return nil, webpreview.ErrNotFound
		}
		return nil, err
	}
	if p == nil || !p.Visible() || p.CommunityHidden {
		return nil, webpreview.ErrNotFound
	}
	// If someone shared a REPOST row id directly, follow once to the original post.
	if p.Kind == posts.KindRepost && p.RepostOfID != "" {
		orig, origErr := a.posts.Get(ctx, p.RepostOfID)
		if origErr != nil || orig == nil || !orig.Visible() || orig.CommunityHidden {
			return nil, webpreview.ErrNotFound
		}
		p = orig
	}
	// A private community's post is for its members only: the public preview never renders it (the same NOT_FOUND page
	// as a missing post).
	if p.PrivateCommunityID != "" || p.HeldByCommunity() { // a held post (post approval) too
		return nil, webpreview.ErrNotFound
	}

	// Fail closed on protected authors and non-ACTIVE accounts.
	var protectedSet identity.ProtectedSet
	if a.protected != nil {
		set, pErr := a.protected.Current(ctx)
		if pErr != nil {
			return nil, pErr
		}
		protectedSet = set
		if protectedSet.Has(p.AuthorID) {
			return nil, webpreview.ErrNotFound
		}
	}

	profileUIDs := []string{p.AuthorID}
	embAuthorID := ""
	if p.Kind == posts.KindQuote && p.Embedded != nil && !p.Embedded.Unavailable {
		embAuthorID = p.EmbeddedAuthor()
		if embAuthorID != "" && embAuthorID != p.AuthorID {
			profileUIDs = append(profileUIDs, embAuthorID)
		}
	}
	profiles, err := a.directory.GetProfiles(ctx, profileUIDs)
	if err != nil {
		return nil, err
	}
	author, ok := profiles[p.AuthorID]
	if !ok || author.Status != identity.AccountStatusActive || author.IsPrivate {
		return nil, webpreview.ErrNotFound
	}
	avatarURL := author.AvatarThumbURL
	if avatarURL == "" {
		avatarURL = author.AvatarURL
	}

	refs := []string{avatarURL}
	if p.Embedded != nil {
		refs = append(refs, p.Embedded.Author.AvatarURL)
	}
	for _, m := range p.Media {
		refs = append(refs, m.URL, m.ThumbURL)
	}
	signed := a.media.signAll(ctx, refs...)

	media := make([]webpreview.MediaPreview, 0, len(p.Media))
	for _, m := range p.Media {
		media = append(media, webpreview.MediaPreview{
			URL:         signed[m.URL],
			ThumbURL:    signed[m.ThumbURL],
			Width:       m.Width,
			Height:      m.Height,
			AltText:     m.AltText,
			ContentType: m.ContentType,
			Sensitive:   (m.VideoLabels & 0x7) != 0,
			AIGenerated: m.IsAIGenerated || (m.VideoLabels&0x8) != 0,
		})
	}

	var pollPreview *webpreview.PollPreview
	if p.Poll != nil && (a.flags == nil || !a.flags.GloballyOff(posts.PollsFlagName)) {
		now := time.Now()
		if a.now != nil {
			now = a.now()
		}
		closed := !now.Before(p.Poll.ClosesAt)
		total := p.Poll.Total
		choices := make([]webpreview.PollChoicePreview, 0, len(p.Poll.Options))
		for i, label := range p.Poll.Options {
			pct := 0
			votes := int64(0)
			if closed && total > 0 && i < len(p.Poll.Counts) {
				votes = p.Poll.Counts[i]
				pct = int((votes * 100) / total)
			}
			choices = append(choices, webpreview.PollChoicePreview{
				Label:   label,
				Votes:   votes,
				Percent: pct,
			})
		}
		pollPreview = &webpreview.PollPreview{
			Choices:        choices,
			TotalVotes:     total,
			ClosesAt:       p.Poll.ClosesAt,
			Closed:         closed,
			ResultsVisible: closed,
		}
	}

	var embedded *webpreview.EmbeddedPostPreview
	if p.Kind == posts.KindQuote && p.Embedded != nil {
		embUnavailable := p.Embedded.Unavailable || embAuthorID == "" || (protectedSet != nil && protectedSet.Has(embAuthorID))
		if !embUnavailable {
			embAuthor, ok := profiles[embAuthorID]
			if !ok || embAuthor.Status != identity.AccountStatusActive || embAuthor.IsPrivate {
				embUnavailable = true
			}
		}
		if embUnavailable {
			embedded = &webpreview.EmbeddedPostPreview{Unavailable: true}
		} else {
			embedded = &webpreview.EmbeddedPostPreview{
				PostID: p.Embedded.PostID,
				Author: webpreview.AuthorInfo{
					Handle:      p.Embedded.Author.Handle,
					DisplayName: p.Embedded.Author.DisplayName,
					AvatarURL:   signed[p.Embedded.Author.AvatarURL],
					Verified:    p.Embedded.Author.Verified,
				},
				Text:      p.Embedded.Text,
				CreatedAt: p.Embedded.CreatedAt,
			}
		}
	}

	var embeddedPlan *webpreview.EmbeddedPlanPreview
	if p.BeaconID != "" && a.plans != nil && (a.flags == nil || !a.flags.GloballyOff(posts.PostBeaconFlagName)) {
		if b, bErr := a.plans.GetPublicBeacon(ctx, p.BeaconID); bErr == nil {
			embeddedPlan = &webpreview.EmbeddedPlanPreview{
				BeaconID: b.BeaconID,
				Title:    b.Title,
				Activity: string(b.Activity),
				Venue:    b.Venue,
				StartAt:  b.StartAt,
				Status:   string(b.Status),
			}
		}
	}

	var viewCount *int64
	if a.flags == nil || !a.flags.GloballyOff(posts.ViewsFlagName) {
		if p.ViewCount >= a.viewsThreshold && a.viewsThreshold > 0 {
			vc := p.ViewCount
			viewCount = &vc
		}
	}

	communityName := ""
	if p.Community != nil && !p.CommunityHidden {
		communityName = p.Community.Name
	}

	return &webpreview.PostPreview{
		PostID: p.ID,
		Author: webpreview.AuthorInfo{
			Handle:               author.Handle,
			DisplayName:          author.DisplayName,
			AvatarURL:            signed[avatarURL],
			Verified:             author.Verified,
			SubscriptionVerified: author.SubscriptionVerified,
		},
		Text:            p.Text,
		Media:           media,
		CreatedAt:       p.CreatedAt,
		LikeCount:       p.LikeCount,
		ReplyCount:      p.ReplyCount,
		RepostCount:     p.RepostCount,
		QuoteCount:      p.QuoteCount,
		ViewCount:       viewCount,
		CommunityName:   communityName,
		PaidPartnership: p.PaidPartnership,
		MadeWithAI:      p.MadeWithAI,
		Poll:            pollPreview,
		Embedded:        embedded,
		EmbeddedPlan:    embeddedPlan,
	}, nil
}

type webPreviewRankingsAdapter struct {
	svc   *rankings.Service
	media previewMedia
}

func (a webPreviewRankingsAdapter) GetPublicLeaderboard(ctx context.Context, scopeRaw, geoCode, windowRaw, categoryRaw string) (*webpreview.LeaderboardPreview, error) {
	if a.svc == nil {
		return nil, webpreview.ErrNotFound
	}
	scope, ok := rankings.ParseScope(scopeRaw)
	if !ok {
		return nil, webpreview.ErrNotFound
	}
	win, ok := rankings.ParseWindow(windowRaw)
	if !ok {
		return nil, webpreview.ErrNotFound
	}
	cat, ok := rankings.ParseCategory(categoryRaw)
	if !ok {
		return nil, webpreview.ErrNotFound
	}
	lb, err := a.svc.GetPublicLeaderboard(ctx, scope, geoCode, win, cat)
	if err != nil {
		if errors.Is(err, rankings.ErrPreviewNotFound) {
			return nil, webpreview.ErrNotFound
		}
		return nil, err
	}
	avatars := make([]string, 0, len(lb.Entries))
	for _, e := range lb.Entries {
		avatars = append(avatars, e.AvatarURL)
	}
	signed := a.media.signAll(ctx, avatars...)
	entries := make([]webpreview.LeaderboardEntryPreview, 0, len(lb.Entries))
	for _, e := range lb.Entries {
		var ap *webpreview.ActivePlanTeaser
		if e.ActivePlan != nil {
			ap = &webpreview.ActivePlanTeaser{
				BeaconID: e.ActivePlan.BeaconID,
				Title:    e.ActivePlan.Title,
				Venue:    e.ActivePlan.Venue,
				StartAt:  e.ActivePlan.StartAt,
			}
		}
		entries = append(entries, webpreview.LeaderboardEntryPreview{
			Rank:         e.Rank,
			PreviousRank: e.PreviousRank,
			Creator: webpreview.AuthorInfo{
				Handle:               e.Handle,
				DisplayName:          e.DisplayName,
				AvatarURL:            signed[e.AvatarURL],
				Verified:             e.Verified,
				SubscriptionVerified: e.SubscriptionVerified,
			},
			PrimaryStrength: e.PrimaryStrength,
			TotalPoints:     e.TotalPoints,
			Breakdown: webpreview.ScoreBreakdown{
				PlansPoints:    e.Breakdown.PlansPoints,
				VideosPoints:   e.Breakdown.VideosPoints,
				ArticlesPoints: e.Breakdown.ArticlesPoints,
				PostsPoints:    e.Breakdown.PostsPoints,
				TotalPoints:    e.Breakdown.TotalPoints,
			},
			ActivePlan: ap,
		})
	}
	return &webpreview.LeaderboardPreview{
		Scope:       string(lb.Scope),
		GeoCode:     lb.GeoCode,
		RegionLabel: lb.RegionLabel,
		Window:      string(lb.Window),
		Category:    string(lb.Category),
		Entries:     entries,
		UpdatedAt:   lb.UpdatedAt,
	}, nil
}

func (a webPreviewRankingsAdapter) GetPublicCreatorRank(ctx context.Context, handle, windowRaw string) (*webpreview.CreatorRankPreview, error) {
	if a.svc == nil {
		return nil, webpreview.ErrNotFound
	}
	win, ok := rankings.ParseWindow(windowRaw)
	if !ok {
		return nil, webpreview.ErrNotFound
	}
	cr, err := a.svc.GetPublicCreatorRank(ctx, handle, win)
	if err != nil {
		if errors.Is(err, rankings.ErrPreviewNotFound) {
			return nil, webpreview.ErrNotFound
		}
		return nil, err
	}
	toScope := func(s *rankings.PublicScopeRank) *webpreview.ScopeRankPreview {
		if s == nil {
			return nil
		}
		return &webpreview.ScopeRankPreview{
			Scope:       string(s.Scope),
			GeoCode:     s.GeoCode,
			RegionLabel: s.RegionLabel,
			Rank:        s.Rank,
			TotalPoints: s.TotalPoints,
		}
	}
	var ap *webpreview.ActivePlanTeaser
	if cr.ActivePlan != nil {
		ap = &webpreview.ActivePlanTeaser{
			BeaconID: cr.ActivePlan.BeaconID,
			Title:    cr.ActivePlan.Title,
			Venue:    cr.ActivePlan.Venue,
			StartAt:  cr.ActivePlan.StartAt,
		}
	}
	return &webpreview.CreatorRankPreview{
		Creator: webpreview.AuthorInfo{
			Handle:               cr.Handle,
			DisplayName:          cr.DisplayName,
			AvatarURL:            a.media.signed(ctx, cr.AvatarURL),
			Verified:             cr.Verified,
			SubscriptionVerified: cr.SubscriptionVerified,
		},
		Window:          string(cr.Window),
		PrimaryStrength: cr.PrimaryStrength,
		Breakdown: webpreview.ScoreBreakdown{
			PlansPoints:    cr.Breakdown.PlansPoints,
			VideosPoints:   cr.Breakdown.VideosPoints,
			ArticlesPoints: cr.Breakdown.ArticlesPoints,
			PostsPoints:    cr.Breakdown.PostsPoints,
			TotalPoints:    cr.Breakdown.TotalPoints,
		},
		CityRank:    toScope(cr.CityRank),
		StateRank:   toScope(cr.StateRank),
		CountryRank: toScope(cr.CountryRank),
		ActivePlan:  ap,
	}, nil
}

// webPreviewArticleAdapter serves a published article preview after checking posts visibility,
// community privacy, protected authors, and author ACTIVE / non-private status.
type webPreviewArticleAdapter struct {
	articles     articles.PublicReader
	posts        posts.Reader
	directory    identity.Directory
	protected    *identity.ProtectedSetLoader
	flags        *flags.Registry
	media        previewMedia
	resolveCover func(context.Context, string, string) (string, error)
}

func (a webPreviewArticleAdapter) GetPublicArticle(ctx context.Context, articleID string) (*webpreview.ArticlePreview, error) {
	if a.articles == nil || a.posts == nil || a.directory == nil {
		return nil, webpreview.ErrNotFound
	}
	if a.flags != nil && a.flags.GloballyOff(posts.FlagName) {
		return nil, webpreview.ErrNotFound
	}
	art, err := a.articles.GetPublished(ctx, articleID)
	if err != nil {
		if errors.Is(err, articles.ErrNotFound) {
			return nil, webpreview.ErrNotFound
		}
		return nil, err
	}
	root, err := a.posts.Get(ctx, art.PostID)
	if err != nil {
		if errors.Is(err, posts.ErrNotFound) {
			return nil, webpreview.ErrNotFound
		}
		return nil, err
	}
	if root == nil || !root.Visible() || root.CommunityHidden || root.PrivateCommunityID != "" || root.HeldByCommunity() {
		return nil, webpreview.ErrNotFound
	}
	if a.protected != nil {
		set, pErr := a.protected.Current(ctx)
		if pErr != nil {
			return nil, pErr
		}
		if set.Has(art.AuthorID) {
			return nil, webpreview.ErrNotFound
		}
	}
	profiles, err := a.directory.GetProfiles(ctx, []string{art.AuthorID})
	if err != nil {
		return nil, err
	}
	author, ok := profiles[art.AuthorID]
	if !ok || author.Status != identity.AccountStatusActive || author.IsPrivate {
		return nil, webpreview.ErrNotFound
	}
	avatarURL := author.AvatarThumbURL
	if avatarURL == "" {
		avatarURL = author.AvatarURL
	}
	coverURL := ""
	if art.CoverMediaID != "" && a.resolveCover != nil && (a.flags == nil || !a.flags.GloballyOff("media")) {
		if raw, cErr := a.resolveCover(ctx, art.AuthorID, art.CoverMediaID); cErr == nil && raw != "" {
			coverURL = a.media.signed(ctx, raw)
		}
	}
	return &webpreview.ArticlePreview{
		ArticleID:   art.ArticleID,
		PostID:      art.PostID,
		Title:       art.Title,
		Excerpt:     art.Excerpt,
		CoverURL:    coverURL,
		PublishedAt: art.PublishedAt,
		ReadTimeMin: art.ReadTimeMin,
		Author: webpreview.AuthorInfo{
			Handle:               author.Handle,
			DisplayName:          author.DisplayName,
			AvatarURL:            a.media.signed(ctx, avatarURL),
			Verified:             author.Verified,
			SubscriptionVerified: author.SubscriptionVerified,
		},
	}, nil
}

// webPreviewProfileAdapter serves public profile previews by handle for ACTIVE, non-private, non-protected users.
type webPreviewProfileAdapter struct {
	directory identity.Directory
	protected *identity.ProtectedSetLoader
	media     previewMedia
}

func (a webPreviewProfileAdapter) GetPublicProfile(ctx context.Context, handle string) (*webpreview.ProfilePreview, error) {
	if a.directory == nil || handle == "" {
		return nil, webpreview.ErrNotFound
	}
	lower := strings.ToLower(handle)
	resolved, err := a.directory.ResolveHandles(ctx, []string{lower})
	if err != nil {
		return nil, err
	}
	uid, ok := resolved[lower]
	if !ok || uid == "" {
		return nil, webpreview.ErrNotFound
	}
	if a.protected != nil {
		set, pErr := a.protected.Current(ctx)
		if pErr != nil {
			return nil, pErr
		}
		if set.Has(uid) {
			return nil, webpreview.ErrNotFound
		}
	}
	profiles, err := a.directory.GetProfiles(ctx, []string{uid})
	if err != nil {
		return nil, err
	}
	prof, ok := profiles[uid]
	if !ok || prof.Status != identity.AccountStatusActive || prof.IsPrivate {
		return nil, webpreview.ErrNotFound
	}
	avatarURL := prof.AvatarThumbURL
	if avatarURL == "" {
		avatarURL = prof.AvatarURL
	}
	return &webpreview.ProfilePreview{
		User: webpreview.AuthorInfo{
			Handle:               prof.Handle,
			DisplayName:          prof.DisplayName,
			AvatarURL:            a.media.signed(ctx, avatarURL),
			Verified:             prof.Verified,
			SubscriptionVerified: prof.SubscriptionVerified,
		},
		Bio:            prof.Bio,
		Location:       prof.Location,
		Website:        prof.Website,
		FollowersCount: max(prof.FollowersCount, 0),
		FollowingCount: max(prof.FollowingCount, 0),
		PostsCount:     max(prof.PostsCount, 0),
		JoinedAt:       prof.CreatedAt,
	}, nil
}

// webPreviewDeps is what the public web previews read from the modules build has already wired.
type webPreviewDeps struct {
	beaconsSvc          beacons.Service
	postsSvc            posts.Service
	identitySvc         identity.Service
	protectedAuthors    *identity.ProtectedSetLoader
	featureFlags        *flags.Registry
	rankingsSvc         *rankings.Service
	communities         communities.Reader
	articles            articles.PublicReader
	resolveArticleCover func(context.Context, string, string) (string, error)
	// mediaSign signs a serving-bucket object for previews (objstore SignedMediaURL); nil serves references as they are.
	mediaSign func(context.Context, string, time.Duration) (string, error)
}

// registerWebPreview mounts the public server-rendered previews (/plans/, /post/, /communities/, /rankings/, /articles/, /profile/, /og/). Extracted from
// build (review 2026-12-09); the routes are public, so each is listed in publicRoutes.
func registerWebPreview(routes *routeTable, cfg config.Config, log *slog.Logger, d webPreviewDeps) {
	beaconsSvc, postsSvc, identitySvc, protectedAuthors, featureFlags, rankingsSvc := d.beaconsSvc, d.postsSvc, d.identitySvc, d.protectedAuthors, d.featureFlags, d.rankingsSvc

	// Public SSR web previews and dynamic Open Graph PNG cards for shared Plans, Posts/Videos, Articles, Profiles, and Rankings.
	// Protected by PreAuthIPMiddleware and fail-closed on FEATURE_WEB_PREVIEW, private accounts, community plans,
	// and non-opted-in creators. Never emits UID or PublicID.
	var publicBeacons beacons.PublicReader
	if pr, ok := beaconsSvc.(beacons.PublicReader); ok {
		publicBeacons = pr
	}
	media := newPreviewMedia(cfg.MediaPublicBaseURL, d.mediaSign, log)
	dir := identitySvc.(identity.Directory)
	webPreviewHandler := webpreview.NewHandler(webpreview.Deps{
		Origin: cfg.PublicWebOrigin,
		Plans:  webPreviewPlanAdapter{reader: publicBeacons, media: media},
		Posts: webPreviewPostAdapter{
			media:          media,
			posts:          postsSvc,
			directory:      dir,
			protected:      protectedAuthors,
			plans:          publicBeacons,
			flags:          featureFlags,
			viewsThreshold: cfg.PostViewsPublicThreshold,
		},
		Communities: webPreviewCommunityAdapter{reader: d.communities, flags: featureFlags},
		Rankings:    webPreviewRankingsAdapter{svc: rankingsSvc, media: media},
		Articles: webPreviewArticleAdapter{
			articles:     d.articles,
			posts:        postsSvc,
			directory:    dir,
			protected:    protectedAuthors,
			flags:        featureFlags,
			media:        media,
			resolveCover: d.resolveArticleCover,
		},
		Profiles: webPreviewProfileAdapter{
			directory: dir,
			protected: protectedAuthors,
			media:     media,
		},
		Flags:    featureFlags,
		Log:      log,
		CacheTTL: 5 * time.Minute,
	})
	routes.public("/plans/", http.HandlerFunc(webPreviewHandler.ServePlan))
	routes.public("/post/", http.HandlerFunc(webPreviewHandler.ServePost))
	routes.public("/communities/", http.HandlerFunc(webPreviewHandler.ServeCommunity))
	routes.public("/rankings/", http.HandlerFunc(webPreviewHandler.ServeRankings))
	routes.public("/articles/", http.HandlerFunc(webPreviewHandler.ServeArticle))
	routes.public("/profile/", http.HandlerFunc(webPreviewHandler.ServeProfile))
	routes.public("/og/", http.HandlerFunc(webPreviewHandler.ServeOGImage))
}
