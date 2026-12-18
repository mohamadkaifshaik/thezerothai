// Package webpreview renders lightweight, unauthenticated server-side HTML previews and
// Open Graph / Twitter metadata + dynamic 1200x630 PNG social cards for shared Plans (beacons),
// Posts, Videos, and Regional Rankings (both Top-10 boards and individual creator rank cards).
//
// Security invariant: this package NEVER receives, stores, or renders Firebase UIDs or PublicIDs.
// All user identities are represented strictly by public display fields (@handle, display name,
// avatar URL, verification ticks).
package webpreview

import (
	"context"
	"errors"
	"time"
)

// FlagName is the wire name of FEATURE_WEB_PREVIEW.
const FlagName = "web_preview"

// ErrNotFound is returned by preview readers for any missing, private, hidden, community-scoped,
// or non-ACTIVE content (fail-closed, byte-identical).
var ErrNotFound = errors.New("webpreview: not found")

// FlagChecker matches *flags.Registry.
type FlagChecker interface {
	GloballyOff(name string) bool
}

// AuthorInfo holds strictly public display metadata for an author, organiser, or creator.
// It deliberately contains no UID and no PublicID.
type AuthorInfo struct {
	Handle               string
	DisplayName          string
	AvatarURL            string
	Verified             bool
	SubscriptionVerified bool
}

// DisplayOrHandle returns DisplayName if non-empty, otherwise @Handle.
func (a AuthorInfo) DisplayOrHandle() string {
	if a.DisplayName != "" {
		return a.DisplayName
	}
	if a.Handle != "" {
		return "@" + a.Handle
	}
	return "Dzeroth User"
}

// Initials returns a 1-2 character fallback monogram when AvatarURL is empty.
func (a AuthorInfo) Initials() string {
	src := a.DisplayName
	if src == "" {
		src = a.Handle
	}
	for _, r := range src {
		if (r >= 'A' && r <= 'Z') || (r >= 'a' && r <= 'z') || (r >= '0' && r <= '9') {
			if r >= 'a' && r <= 'z' {
				r -= 32
			}
			return string(r)
		}
	}
	return "D"
}

// PlanPreview is the sanitized public preview of a Plan (Beacon).
type PlanPreview struct {
	BeaconID      string
	Title         string
	Details       string
	Activity      string // "coffee", "meal", "study", "sports", "walk", "shopping", "other"
	Venue         string
	AreaLabel     string
	StartAt       time.Time
	EndAt         time.Time
	DurationMin   int
	OpenSpots     int
	AcceptedCount int
	Cost          string // "free", "everyone_pays_own", "split_evenly"
	ChatPref      string // "quiet", "task_focused", "open_to_chat"
	Status        string // "open", "full", "cancelled", "ended"
	Organiser     AuthorInfo
}

// SpotsLeft returns the number of remaining open spots (clamped >= 0).
func (p PlanPreview) SpotsLeft() int {
	left := p.OpenSpots - p.AcceptedCount
	if left < 0 {
		return 0
	}
	return left
}

// MediaPreview is a single public image, GIF, or video attached to a post.
type MediaPreview struct {
	URL         string
	ThumbURL    string
	Width       int
	Height      int
	AltText     string
	ContentType string
	Sensitive   bool // true if uploader video_labels carry nudity/violence/sensitive bits (1|2|4)
	AIGenerated bool // true if video_labels carry AI bit (8)
}

// IsVideo reports whether this media item is an MP4 video clip.
func (m MediaPreview) IsVideo() bool {
	return m.ContentType == "video/mp4"
}

// IsGIF reports whether this media item is an animated GIF.
func (m MediaPreview) IsGIF() bool {
	return m.ContentType == "image/gif"
}

// PollChoicePreview is one choice of a post poll.
type PollChoicePreview struct {
	Label   string
	Votes   int64
	Percent int
}

// PollPreview is the read-only public view of a post poll.
type PollPreview struct {
	Choices        []PollChoicePreview
	TotalVotes     int64
	ClosesAt       time.Time
	Closed         bool
	ResultsVisible bool
}

// EmbeddedPostPreview is a public quoted post snapshot (or tombstone when Unavailable is true).
type EmbeddedPostPreview struct {
	PostID      string
	Author      AuthorInfo
	Text        string
	Media       []MediaPreview
	Unavailable bool
	CreatedAt   time.Time
}

// EmbeddedPlanPreview is a compact public plan card embedded inside a post.
type EmbeddedPlanPreview struct {
	BeaconID string
	Title    string
	Activity string
	Venue    string
	StartAt  time.Time
	Status   string
}

// PostPreview is the sanitized public preview of a Post (including photo, GIF, poll, or video posts).
type PostPreview struct {
	PostID          string
	Author          AuthorInfo
	Text            string
	Media           []MediaPreview
	CreatedAt       time.Time
	LikeCount       int64
	ReplyCount      int64
	RepostCount     int64
	QuoteCount      int64
	ViewCount       *int64 // nil unless >= public threshold
	CommunityName   string
	PaidPartnership bool
	MadeWithAI      bool
	Poll            *PollPreview
	Embedded        *EmbeddedPostPreview
	EmbeddedPlan    *EmbeddedPlanPreview
}

// PrimaryVideo returns the first video media item, if the post is a video post.
func (p PostPreview) PrimaryVideo() *MediaPreview {
	for i := range p.Media {
		if p.Media[i].IsVideo() {
			return &p.Media[i]
		}
	}
	return nil
}

// ScoreBreakdown holds multi-modal creator ranking points.
type ScoreBreakdown struct {
	PlansPoints    int64
	VideosPoints   int64
	ArticlesPoints int64
	PostsPoints    int64
	TotalPoints    int64
}

// ActivePlanTeaser is a minimal linkable teaser of a creator's active public plan.
type ActivePlanTeaser struct {
	BeaconID string
	Title    string
	Venue    string
	StartAt  time.Time
}

// LeaderboardEntryPreview is one row on a regional Top-10 leaderboard.
type LeaderboardEntryPreview struct {
	Rank            int32
	PreviousRank    int32
	Creator         AuthorInfo
	PrimaryStrength string
	TotalPoints     int64
	Breakdown       ScoreBreakdown
	ActivePlan      *ActivePlanTeaser
}

// RankDelta returns previous - current (>0 moved up, <0 moved down, 0 unchanged or new).
func (e LeaderboardEntryPreview) RankDelta() int32 {
	if e.PreviousRank <= 0 {
		return 0
	}
	return e.PreviousRank - e.Rank
}

// LeaderboardPreview is the sanitized public view of a regional Top-10 board.
type LeaderboardPreview struct {
	Scope       string // "district" | "state" | "country"
	GeoCode     string
	RegionLabel string
	Window      string // "week" | "month"
	Category    string // "all" | "plans" | "videos" | "articles" | "posts"
	Entries     []LeaderboardEntryPreview
	UpdatedAt   time.Time
}

// ScopeRankPreview is one geographic tier's rank for an individual creator.
type ScopeRankPreview struct {
	Scope       string
	GeoCode     string
	RegionLabel string
	Rank        int32
	TotalPoints int64
}

// CreatorRankPreview is the sanitized public view of an individual opted-in creator's ranking card.
type CreatorRankPreview struct {
	Creator         AuthorInfo
	Window          string // "week" | "month"
	PrimaryStrength string
	Breakdown       ScoreBreakdown
	DistrictRank    *ScopeRankPreview
	StateRank       *ScopeRankPreview
	CountryRank     *ScopeRankPreview
	ActivePlan      *ActivePlanTeaser
}

// BestScopeRank returns the creator's highest-visibility ranked scope (District -> State -> Country).
func (c CreatorRankPreview) BestScopeRank() *ScopeRankPreview {
	if c.DistrictRank != nil && c.DistrictRank.Rank > 0 {
		return c.DistrictRank
	}
	if c.StateRank != nil && c.StateRank.Rank > 0 {
		return c.StateRank
	}
	if c.CountryRank != nil && c.CountryRank.Rank > 0 {
		return c.CountryRank
	}
	if c.DistrictRank != nil {
		return c.DistrictRank
	}
	return c.CountryRank
}

// CommunityPreview is the public header of one ACTIVE or ARCHIVED community: no owner, moderator or member identity.
type CommunityPreview struct {
	CommunityID string
	Name        string
	Description string
	MemberCount int64
	Archived    bool
}

// CommunityReader fetches sanitized public community headers. It answers ErrNotFound for a missing or SUSPENDED
// community and whenever Communities is not on for everyone (the same bytes for every cause).
type CommunityReader interface {
	GetPublicCommunity(ctx context.Context, communityID string) (*CommunityPreview, error)
}

// PlanReader fetches sanitized public plans.
type PlanReader interface {
	GetPublicPlan(ctx context.Context, beaconID string) (*PlanPreview, error)
}

// PostReader fetches sanitized public posts (including video posts).
type PostReader interface {
	GetPublicPost(ctx context.Context, postID string) (*PostPreview, error)
}

// RankingsReader fetches sanitized public leaderboards and individual creator rank cards.
type RankingsReader interface {
	GetPublicLeaderboard(ctx context.Context, scope, geoCode, window, category string) (*LeaderboardPreview, error)
	GetPublicCreatorRank(ctx context.Context, handle, window string) (*CreatorRankPreview, error)
}

// ArticlePreview is the sanitized public preview of a published long-form article.
type ArticlePreview struct {
	ArticleID   string
	PostID      string
	Title       string
	Excerpt     string
	CoverURL    string
	PublishedAt time.Time
	ReadTimeMin int
	Author      AuthorInfo
}

// ArticleReader fetches sanitized public published articles.
type ArticleReader interface {
	GetPublicArticle(ctx context.Context, articleID string) (*ArticlePreview, error)
}

// ProfilePreview is the sanitized public preview of an ACTIVE, non-private user profile.
type ProfilePreview struct {
	User           AuthorInfo
	Bio            string
	Location       string
	Website        string
	FollowersCount int64
	FollowingCount int64
	PostsCount     int64
	JoinedAt       time.Time
}

// ProfileReader fetches sanitized public user profiles by handle.
type ProfileReader interface {
	GetPublicProfile(ctx context.Context, handle string) (*ProfilePreview, error)
}
