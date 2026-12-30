package webpreview

import (
	"fmt"
	"net/url"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"
)

const (
	ogImageWidth  = 1200
	ogImageHeight = 630
)

// istLocation is Asia/Kolkata (UTC+5:30), used for consistent server-rendered date/time strings.
var istLocation = time.FixedZone("IST", 5*3600+30*60)

// PageMeta holds all Open Graph, Twitter Card, and HTML <head> metadata for a preview page.
type PageMeta struct {
	Title         string
	Description   string
	CanonicalURL  string
	OpenAppPath   string
	OGType        string
	OGImageURL    string
	OGImageAlt    string
	OGImageWidth  int
	OGImageHeight int
	TwitterCard   string
	VideoURL      string
	VideoType     string
	VideoWidth    int
	VideoHeight   int
	NoIndex       bool
}

func buildPlanMeta(origin string, p *PlanPreview) PageMeta {
	actLabel := activityLabel(p.Activity)
	actEmoji := activityEmoji(p.Activity)
	title := fmt.Sprintf("%s %s: %s · Dzeroth Plan", actEmoji, actLabel, truncateRunes(p.Title, 64))

	parts := []string{statusLabel(p.Status)}
	switch p.Status {
	case "open":
		parts = append(parts, fmt.Sprintf("%d of %d spots left", p.SpotsLeft(), p.OpenSpots))
	case "full":
		parts = append(parts, fmt.Sprintf("%d/%d spots filled", p.AcceptedCount, p.OpenSpots))
	}
	if !p.StartAt.IsZero() {
		parts = append(parts, formatISTTime(p.StartAt)+fmt.Sprintf(" (%d min)", p.DurationMin))
	}
	loc := p.Venue
	if p.AreaLabel != "" {
		loc = loc + " · " + p.AreaLabel
	}
	if loc != "" {
		parts = append(parts, loc)
	}
	if p.Organiser.Handle != "" {
		parts = append(parts, "Hosted by @"+p.Organiser.Handle)
	}
	if c := costLabel(p.Cost); c != "" {
		parts = append(parts, c)
	}
	desc := truncateRunes(strings.Join(parts, " · "), 240)

	canonicalPath := "/plans/" + url.PathEscape(p.BeaconID)
	ogImg := origin + "/og/plan/" + url.PathEscape(p.BeaconID) + ".png"

	return PageMeta{
		Title:         title,
		Description:   desc,
		CanonicalURL:  origin + canonicalPath,
		OpenAppPath:   "/welcome?next=" + url.QueryEscape(canonicalPath),
		OGType:        "website",
		OGImageURL:    ogImg,
		OGImageAlt:    fmt.Sprintf("%s plan: %s at %s", actLabel, p.Title, p.Venue),
		OGImageWidth:  ogImageWidth,
		OGImageHeight: ogImageHeight,
		TwitterCard:   "summary_large_image",
	}
}

func buildPostMeta(origin string, p *PostPreview) PageMeta {
	canonicalPath := "/post/" + url.PathEscape(p.PostID)
	authorTitle := p.Author.DisplayOrHandle()
	if p.Author.DisplayName != "" && p.Author.Handle != "" {
		authorTitle = fmt.Sprintf("%s (@%s)", p.Author.DisplayName, p.Author.Handle)
	}

	video := p.PrimaryVideo()
	var title string
	if video != nil {
		if snippet := singleLine(p.Text); snippet != "" {
			title = fmt.Sprintf("Video: %s — %s on Dzeroth", truncateRunes(snippet, 56), authorTitle)
		} else {
			title = fmt.Sprintf("Video by %s on Dzeroth", authorTitle)
		}
	} else if p.Poll != nil {
		title = fmt.Sprintf("Poll by %s on Dzeroth", authorTitle)
	} else {
		title = fmt.Sprintf("%s on Dzeroth", authorTitle)
	}

	// Build rich description for WhatsApp & Telegram.
	var descParts []string
	if body := singleLine(p.Text); body != "" {
		descParts = append(descParts, truncateRunes(body, 170))
	}
	if video != nil {
		descParts = append(descParts, "Video")
	} else if len(p.Media) == 1 && p.Media[0].IsGIF() {
		descParts = append(descParts, "GIF")
	} else if len(p.Media) == 1 {
		descParts = append(descParts, "Photo")
	} else if len(p.Media) > 1 {
		descParts = append(descParts, fmt.Sprintf("%d photos", len(p.Media)))
	}
	if p.Poll != nil {
		descParts = append(descParts, fmt.Sprintf("Poll (%d choices · %s votes)", len(p.Poll.Choices), formatCompactCount(p.Poll.TotalVotes)))
	}
	if p.EmbeddedPlan != nil {
		descParts = append(descParts, "Plan: "+truncateRunes(p.EmbeddedPlan.Title, 40))
	}
	if p.CommunityName != "" {
		descParts = append(descParts, "in "+p.CommunityName)
	}
	var stats []string
	if p.LikeCount > 0 {
		stats = append(stats, formatCountOf(p.LikeCount, "like", "likes"))
	}
	if p.ReplyCount > 0 {
		stats = append(stats, formatCountOf(p.ReplyCount, "reply", "replies"))
	}
	if p.ViewCount != nil && *p.ViewCount > 0 {
		stats = append(stats, formatCountOf(*p.ViewCount, "view", "views"))
	}
	if len(stats) > 0 {
		descParts = append(descParts, strings.Join(stats, " · "))
	}
	desc := strings.Join(descParts, " · ")
	if desc == "" {
		desc = "View this post on Dzeroth."
	}

	meta := PageMeta{
		Title:        title,
		Description:  truncateRunes(desc, 240),
		CanonicalURL: origin + canonicalPath,
		OpenAppPath:  "/welcome?next=" + url.QueryEscape(canonicalPath),
		OGType:       "article",
		TwitterCard:  "summary_large_image",
	}

	if video != nil {
		meta.OGType = "video.other"
		if video.Sensitive {
			// Never leak sensitive video frames into WhatsApp/Telegram chat previews.
			meta.OGImageURL = origin + "/og/default.png"
			meta.OGImageAlt = "Sensitive video on Dzeroth"
			meta.OGImageWidth = ogImageWidth
			meta.OGImageHeight = ogImageHeight
		} else {
			if video.ThumbURL != "" {
				meta.OGImageURL = ogMediaURL(origin, p.PostID, videoIndex(p), "thumb")
				meta.OGImageAlt = fmt.Sprintf("Video by %s on Dzeroth", authorTitle)
				if video.Width > 0 && video.Height > 0 {
					meta.OGImageWidth = video.Width
					meta.OGImageHeight = video.Height
				}
			} else {
				meta.OGImageURL = origin + "/og/post/" + url.PathEscape(p.PostID) + ".png"
				meta.OGImageWidth = ogImageWidth
				meta.OGImageHeight = ogImageHeight
			}
			if video.URL != "" {
				meta.VideoURL = ogMediaURL(origin, p.PostID, videoIndex(p), "video")
				meta.VideoType = "video/mp4"
				meta.VideoWidth = video.Width
				meta.VideoHeight = video.Height
			}
		}
		return meta
	}

	// Non-video post: use first public photo if available, otherwise our generated 1200x630 quote card.
	if len(p.Media) > 0 && !p.Media[0].Sensitive && p.Media[0].URL != "" {
		meta.OGImageURL = ogMediaURL(origin, p.PostID, 0, "thumb")
		if p.Media[0].AltText != "" {
			meta.OGImageAlt = truncateRunes(p.Media[0].AltText, 120)
		} else {
			meta.OGImageAlt = fmt.Sprintf("Image posted by %s on Dzeroth", authorTitle)
		}
		if p.Media[0].Width > 0 && p.Media[0].Height > 0 {
			meta.OGImageWidth = p.Media[0].Width
			meta.OGImageHeight = p.Media[0].Height
		}
	} else {
		meta.OGImageURL = origin + "/og/post/" + url.PathEscape(p.PostID) + ".png"
		meta.OGImageAlt = fmt.Sprintf("Post by %s on Dzeroth", authorTitle)
		meta.OGImageWidth = ogImageWidth
		meta.OGImageHeight = ogImageHeight
	}
	return meta
}

func buildLeaderboardMeta(origin string, lb *LeaderboardPreview) PageMeta {
	catTitle := categoryTitle(lb.Category)
	winLabel := windowLabel(lb.Window)
	scopeLbl := scopeLabel(lb.Scope)

	title := fmt.Sprintf("Top 10 %s in %s (%s) · Dzeroth Rankings", catTitle, lb.RegionLabel, winLabel)

	var topParts []string
	for i := 0; i < len(lb.Entries) && i < 3; i++ {
		e := lb.Entries[i]
		topParts = append(topParts, fmt.Sprintf("#%d @%s (%s pts)", e.Rank, e.Creator.Handle, formatCompactCount(e.TotalPoints)))
	}
	var desc string
	if len(topParts) > 0 {
		desc = fmt.Sprintf("%s — %s Top 10 %s leaderboard on Dzeroth.", strings.Join(topParts, " · "), scopeLbl, strings.ToLower(catTitle))
	} else {
		desc = fmt.Sprintf("Explore the %s Top 10 %s leaderboard for %s (%s) on Dzeroth.", scopeLbl, strings.ToLower(catTitle), lb.RegionLabel, winLabel)
	}

	canonicalPath := fmt.Sprintf("/rankings/%s/%s/%s/%s",
		url.PathEscape(lb.Scope),
		url.PathEscape(lb.GeoCode),
		url.PathEscape(lb.Window),
		url.PathEscape(lb.Category),
	)
	ogImg := fmt.Sprintf("%s/og/rankings/%s/%s/%s/%s.png",
		origin,
		url.PathEscape(lb.Scope),
		url.PathEscape(lb.GeoCode),
		url.PathEscape(lb.Window),
		url.PathEscape(lb.Category),
	)

	return PageMeta{
		Title:         title,
		Description:   truncateRunes(desc, 240),
		CanonicalURL:  origin + canonicalPath,
		OpenAppPath:   "/welcome?next=" + url.QueryEscape(canonicalPath),
		OGType:        "website",
		OGImageURL:    ogImg,
		OGImageAlt:    fmt.Sprintf("Dzeroth Top 10 %s leaderboard for %s", catTitle, lb.RegionLabel),
		OGImageWidth:  ogImageWidth,
		OGImageHeight: ogImageHeight,
		TwitterCard:   "summary_large_image",
	}
}

func buildCreatorRankMeta(origin string, cr *CreatorRankPreview) PageMeta {
	winLabel := windowLabel(cr.Window)
	best := cr.BestScopeRank()

	var title string
	if best != nil && best.Rank > 0 {
		title = fmt.Sprintf("#%d in %s — %s (@%s) · Dzeroth Rankings", best.Rank, best.RegionLabel, cr.Creator.DisplayOrHandle(), cr.Creator.Handle)
	} else {
		title = fmt.Sprintf("%s (@%s) · Dzeroth Rankings (%s)", cr.Creator.DisplayOrHandle(), cr.Creator.Handle, winLabel)
	}

	var descParts []string
	if cr.PrimaryStrength != "" {
		descParts = append(descParts, cr.PrimaryStrength)
	}
	descParts = append(descParts, fmt.Sprintf("%s pts (%s)", formatCompactCount(cr.Breakdown.TotalPoints), winLabel))
	if cr.CityRank != nil && cr.CityRank.Rank > 0 {
		descParts = append(descParts, fmt.Sprintf("#%d %s", cr.CityRank.Rank, cr.CityRank.RegionLabel))
	}
	if cr.StateRank != nil && cr.StateRank.Rank > 0 {
		descParts = append(descParts, fmt.Sprintf("#%d %s", cr.StateRank.Rank, cr.StateRank.RegionLabel))
	}
	if cr.CountryRank != nil && cr.CountryRank.Rank > 0 {
		descParts = append(descParts, fmt.Sprintf("#%d %s", cr.CountryRank.Rank, cr.CountryRank.RegionLabel))
	}
	if cr.ActivePlan != nil {
		descParts = append(descParts, "Hosting: "+truncateRunes(cr.ActivePlan.Title, 40))
	}
	desc := strings.Join(descParts, " · ")

	canonicalPath := fmt.Sprintf("/rankings/creator/%s/%s", url.PathEscape(cr.Creator.Handle), url.PathEscape(cr.Window))
	ogImg := fmt.Sprintf("%s/og/creator/%s/%s.png", origin, url.PathEscape(cr.Creator.Handle), url.PathEscape(cr.Window))

	return PageMeta{
		Title:         title,
		Description:   truncateRunes(desc, 240),
		CanonicalURL:  origin + canonicalPath,
		OpenAppPath:   "/welcome?next=" + url.QueryEscape(canonicalPath),
		OGType:        "profile",
		OGImageURL:    ogImg,
		OGImageAlt:    fmt.Sprintf("Ranking card for @%s on Dzeroth", cr.Creator.Handle),
		OGImageWidth:  ogImageWidth,
		OGImageHeight: ogImageHeight,
		TwitterCard:   "summary_large_image",
	}
}

func buildCommunityMeta(origin string, c *CommunityPreview) PageMeta {
	canonicalPath := "/communities/" + url.PathEscape(c.CommunityID)
	parts := []string{"Community", formatCountOf(c.MemberCount, "member", "members")}
	if c.Archived {
		parts = append(parts, "Archived")
	}
	if body := singleLine(c.Description); body != "" {
		parts = append(parts, truncateRunes(body, 170))
	}
	return PageMeta{
		Title:         truncateRunes(c.Name, 64) + " · Dzeroth Community",
		Description:   truncateRunes(strings.Join(parts, " · "), 240),
		CanonicalURL:  origin + canonicalPath,
		OpenAppPath:   "/welcome?next=" + url.QueryEscape(canonicalPath),
		OGType:        "website",
		OGImageURL:    origin + "/og/community/" + url.PathEscape(c.CommunityID) + ".png",
		OGImageAlt:    "Dzeroth Community: " + c.Name,
		OGImageWidth:  ogImageWidth,
		OGImageHeight: ogImageHeight,
		TwitterCard:   "summary_large_image",
	}
}

func buildArticleMeta(origin string, a *ArticlePreview) PageMeta {
	canonicalPath := "/articles/" + url.PathEscape(a.ArticleID)
	authorTitle := a.Author.DisplayOrHandle()
	if a.Author.DisplayName != "" && a.Author.Handle != "" {
		authorTitle = fmt.Sprintf("%s (@%s)", a.Author.DisplayName, a.Author.Handle)
	}
	title := fmt.Sprintf("%s — %s · Dzeroth", truncateRunes(a.Title, 64), authorTitle)
	var parts []string
	if ex := singleLine(a.Excerpt); ex != "" {
		parts = append(parts, truncateRunes(ex, 170))
	}
	if a.ReadTimeMin > 0 {
		parts = append(parts, fmt.Sprintf("%d min read", a.ReadTimeMin))
	}
	if a.Author.Handle != "" {
		parts = append(parts, "by @"+a.Author.Handle)
	}
	desc := strings.Join(parts, " · ")
	if desc == "" {
		desc = "Read this article on Dzeroth."
	}
	return PageMeta{
		Title:         title,
		Description:   truncateRunes(desc, 240),
		CanonicalURL:  origin + canonicalPath,
		OpenAppPath:   "/welcome?next=" + url.QueryEscape(canonicalPath),
		OGType:        "article",
		OGImageURL:    origin + "/og/article/" + url.PathEscape(a.ArticleID) + ".png",
		OGImageAlt:    truncateRunes(a.Title, 120) + " by " + authorTitle,
		OGImageWidth:  ogImageWidth,
		OGImageHeight: ogImageHeight,
		TwitterCard:   "summary_large_image",
	}
}

func buildProfileMeta(origin string, p *ProfilePreview) PageMeta {
	canonicalPath := "/profile/" + url.PathEscape(p.User.Handle)
	name := p.User.DisplayOrHandle()
	title := name + " · Dzeroth"
	if p.User.DisplayName != "" && p.User.Handle != "" {
		title = fmt.Sprintf("%s (@%s) · Dzeroth", p.User.DisplayName, p.User.Handle)
	}
	var parts []string
	if bio := singleLine(p.Bio); bio != "" {
		parts = append(parts, truncateRunes(bio, 150))
	}
	parts = append(parts, formatCountOf(p.FollowersCount, "follower", "followers"), formatCountOf(p.PostsCount, "post", "posts"))
	if p.Location != "" {
		parts = append(parts, p.Location)
	}
	return PageMeta{
		Title:         title,
		Description:   truncateRunes(strings.Join(parts, " · "), 240),
		CanonicalURL:  origin + canonicalPath,
		OpenAppPath:   "/welcome?next=" + url.QueryEscape(canonicalPath),
		OGType:        "profile",
		OGImageURL:    origin + "/og/profile/" + url.PathEscape(p.User.Handle) + ".png",
		OGImageAlt:    fmt.Sprintf("Profile of @%s on Dzeroth", p.User.Handle),
		OGImageWidth:  ogImageWidth,
		OGImageHeight: ogImageHeight,
		TwitterCard:   "summary_large_image",
	}
}

// buildNotFoundMeta keeps the link the visitor followed (path): a private account's follower, or anyone while the previews are
// off, still reaches it once they are in the app. The app checks next itself (deepLinkTarget).
func buildNotFoundMeta(origin, path string) PageMeta {
	return PageMeta{
		Title:         "Dzeroth — Your plans deserve company.",
		Description:   "Meet builders, founders, and thoughtful people nearby. Turn ideas into real-world plans with calm feeds and E2EE chat.",
		CanonicalURL:  origin + "/",
		OpenAppPath:   "/welcome?next=" + url.QueryEscape(path),
		OGType:        "website",
		OGImageURL:    origin + "/og/default.png",
		OGImageAlt:    "Dzeroth",
		OGImageWidth:  ogImageWidth,
		OGImageHeight: ogImageHeight,
		TwitterCard:   "summary_large_image",
		NoIndex:       true,
	}
}

func activityLabel(a string) string {
	switch a {
	case "coffee":
		return "Coffee"
	case "meal":
		return "Meal"
	case "study":
		return "Study"
	case "sports":
		return "Sports"
	case "walk":
		return "Walk"
	case "shopping":
		return "Shopping"
	default:
		return "Plan"
	}
}

func activityEmoji(a string) string {
	switch a {
	case "coffee":
		return "☕"
	case "meal":
		return "🍽️"
	case "study":
		return "📚"
	case "sports":
		return "⚽"
	case "walk":
		return "🚶"
	case "shopping":
		return "🛍️"
	default:
		return "✨"
	}
}

func statusLabel(s string) string {
	switch s {
	case "open":
		return "Open"
	case "full":
		return "Full"
	case "cancelled":
		return "Cancelled"
	case "ended":
		return "Ended"
	default:
		return "Open"
	}
}

func costLabel(c string) string {
	switch c {
	case "free":
		return "Free"
	case "everyone_pays_own":
		return "Everyone pays own"
	case "split_evenly":
		return "Split evenly"
	default:
		return ""
	}
}

func chatPrefLabel(c string) string {
	switch c {
	case "quiet":
		return "Quiet"
	case "task_focused":
		return "Task-focused"
	case "open_to_chat":
		return "Open to chat"
	default:
		return ""
	}
}

func scopeLabel(s string) string {
	switch s {
	case "city":
		return "City"
	case "state":
		return "State"
	case "country":
		return "Country"
	default:
		return "Regional"
	}
}

func windowLabel(w string) string {
	if w == "month" {
		return "This Month"
	}
	return "This Week"
}

func categoryTitle(c string) string {
	switch c {
	case "plans":
		return "Plan Hosts"
	case "videos":
		return "Video Creators"
	case "articles":
		return "Writers"
	case "posts":
		return "Post Creators"
	default:
		return "Creators"
	}
}

func formatISTTime(t time.Time) string {
	if t.IsZero() {
		return ""
	}
	return t.In(istLocation).Format("Mon, 2 Jan · 3:04 PM IST")
}

func formatISTDateShort(t time.Time) string {
	if t.IsZero() {
		return ""
	}
	return t.In(istLocation).Format("2 Jan 2006 · 3:04 PM IST")
}

// formatISTMonth is all a page for strangers says of when someone joined.
func formatISTMonth(t time.Time) string {
	return t.In(istLocation).Format("January 2006")
}

// formatCountOf is a count with its word: "1 reply", "1.2K likes".
func formatCountOf(n int64, one, many string) string {
	if n == 1 {
		return "1 " + one
	}
	return formatCompactCount(n) + " " + many
}

func formatCompactCount(n int64) string {
	switch {
	case n >= 1_000_000:
		return fmt.Sprintf("%.1fM", float64(n)/1_000_000)
	case n >= 1_000:
		return fmt.Sprintf("%.1fK", float64(n)/1_000)
	default:
		return fmt.Sprintf("%d", n)
	}
}

func singleLine(s string) string {
	return strings.Join(strings.Fields(s), " ")
}

func truncateRunes(s string, max int) string {
	if max <= 0 || utf8.RuneCountInString(s) <= max {
		return s
	}
	var b strings.Builder
	count := 0
	for _, r := range s {
		if count >= max-1 {
			break
		}
		b.WriteRune(r)
		count++
	}
	return strings.TrimRight(b.String(), " ") + "…"
}

// ogMediaURL is the stable preview route for a post's media item (handler.go serveOGMedia). Media references are never
// put in a tag as they are: the media bucket refuses unsigned reads, and unfurl caches outlive any signed URL.
func ogMediaURL(origin, postID string, index int, kind string) string {
	return origin + "/og/media/" + url.PathEscape(postID) + "/" + strconv.Itoa(index) + "-" + kind
}

// videoIndex is the index of p.PrimaryVideo() in p.Media.
func videoIndex(p *PostPreview) int {
	for i := range p.Media {
		if p.Media[i].IsVideo() {
			return i
		}
	}
	return 0
}
