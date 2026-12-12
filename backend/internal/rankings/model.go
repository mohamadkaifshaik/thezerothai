package rankings

import (
	"context"
	"errors"
	"time"
)

// Scope is the geographic tier of a leaderboard.
type Scope string

const (
	ScopeDistrict Scope = "district"
	ScopeState    Scope = "state"
	ScopeCountry  Scope = "country"
)

// Window is the rolling aggregation window of a leaderboard.
type Window string

const (
	WindowWeek  Window = "week"
	WindowMonth Window = "month"
)

// WindowDays returns the rolling window length in IST calendar days.
func (w Window) Days() int {
	if w == WindowMonth {
		return 30
	}
	return 7
}

// Category filters which content pillar points are ranked.
type Category string

const (
	CategoryAll      Category = "all"
	CategoryPlans    Category = "plans"
	CategoryVideos   Category = "videos"
	CategoryArticles Category = "articles"
	CategoryPosts    Category = "posts"
)

// EventKind identifies a weighted scoring signal.
type EventKind string

const (
	EventPlanCheckIn     EventKind = "plan_checkin"
	EventVideoWatch      EventKind = "video_watch"
	EventVideoShare      EventKind = "video_share"
	EventVideoComment    EventKind = "video_comment"
	EventArticleDwell    EventKind = "article_dwell"
	EventArticleBookmark EventKind = "article_bookmark"
	EventArticleRepost   EventKind = "article_repost"
	EventPostSave        EventKind = "post_save"
	EventPostComment     EventKind = "post_comment"
	EventPostLike        EventKind = "post_like"
	EventPostRepost      EventKind = "post_repost"
)

// ScoreBreakdown holds effort-weighted points across all content types.
type ScoreBreakdown struct {
	PlansPoints    int64 `firestore:"plansPts"`
	VideosPoints   int64 `firestore:"videosPts"`
	ArticlesPoints int64 `firestore:"articlesPts"`
	PostsPoints    int64 `firestore:"postsPts"`
	TotalPoints    int64 `firestore:"totalPts"`
}

// CategoryScore returns the score corresponding to cat.
func (b ScoreBreakdown) CategoryScore(cat Category) int64 {
	switch cat {
	case CategoryPlans:
		return b.PlansPoints
	case CategoryVideos:
		return b.VideosPoints
	case CategoryArticles:
		return b.ArticlesPoints
	case CategoryPosts:
		return b.PostsPoints
	default:
		return b.TotalPoints
	}
}

// Add merges another ScoreBreakdown into b.
func (b *ScoreBreakdown) Add(other ScoreBreakdown) {
	b.PlansPoints += other.PlansPoints
	b.VideosPoints += other.VideosPoints
	b.ArticlesPoints += other.ArticlesPoints
	b.PostsPoints += other.PostsPoints
	b.TotalPoints = b.PlansPoints + b.VideosPoints + b.ArticlesPoints + b.PostsPoints
}

// RankingProfile is stored at rankingsProfiles/{uid}.
type RankingProfile struct {
	UID     string `firestore:"uid"`
	OptedIn bool   `firestore:"optedIn"`
	// AreaID is the catalogue id the user picked (a city or a neighbourhood). The codes below are derived from it and are
	// re-derived on read (Service.canonicalProfile), so a catalogue change (a retired id with a successor, a city moved to
	// another state) re-buckets the profile without a backfill. Empty on profiles written before catalogue v3.
	AreaID           string    `firestore:"areaId,omitempty"`
	CountryCode      string    `firestore:"countryCode"`
	CountryName      string    `firestore:"countryName"`
	StateCode        string    `firestore:"stateCode"`
	StateName        string    `firestore:"stateName"`
	DistrictCode     string    `firestore:"districtCode"`
	DistrictName     string    `firestore:"districtName"`
	GeoCooldownUntil time.Time `firestore:"geoCooldownUntil"`
	// GraceUntil ends the one free region change after a change made with no cooldown running (zero once used).
	GraceUntil time.Time `firestore:"graceUntil,omitempty"`
	// RegionSince is the IST day (YYYYMMDD) from which points count toward the current region; empty on profiles written
	// before it existed (all days count).
	RegionSince string    `firestore:"regionSince,omitempty"`
	UpdatedAt   time.Time `firestore:"updatedAt"`
}

// GeoCodeFor returns the profile's geo code for scope.
func (p RankingProfile) GeoCodeFor(scope Scope) string {
	switch scope {
	case ScopeCountry:
		return p.CountryCode
	case ScopeState:
		return p.StateCode
	default:
		return p.DistrictCode
	}
}

// RegionLabelFor returns the profile's display label for scope.
func (p RankingProfile) RegionLabelFor(scope Scope) string {
	switch scope {
	case ScopeCountry:
		return p.CountryName
	case ScopeState:
		return p.StateName
	default:
		return p.DistrictName
	}
}

// DailyScore is stored at rankingsDaily/{uid}_{yyyymmdd}.
type DailyScore struct {
	UID          string         `firestore:"uid"`
	Day          string         `firestore:"day"` // YYYYMMDD in IST
	CountryCode  string         `firestore:"countryCode"`
	StateCode    string         `firestore:"stateCode"`
	DistrictCode string         `firestore:"districtCode"`
	Breakdown    ScoreBreakdown `firestore:"breakdown"`
	UpdatedAt    time.Time      `firestore:"updatedAt"`
	ExpireAt     time.Time      `firestore:"expireAt"`
}

// SnapshotEntry is one Top-10 ranked creator in a materialized board snapshot.
type SnapshotEntry struct {
	Rank            int32          `firestore:"rank"`
	PreviousRank    int32          `firestore:"previousRank"`
	UID             string         `firestore:"uid"`
	PrimaryStrength string         `firestore:"primaryStrength"`
	TotalPoints     int64          `firestore:"totalPoints"`
	Breakdown       ScoreBreakdown `firestore:"breakdown"`
	ActiveBeaconID  string         `firestore:"activeBeaconId,omitempty"`
	ActivePlanTitle string         `firestore:"activePlanTitle,omitempty"`
	ActivePlanVenue string         `firestore:"activePlanVenue,omitempty"`
	ActivePlanStart time.Time      `firestore:"activePlanStart,omitempty"`
}

// BoardSnapshot is stored at rankingsSnapshots/{boardKey}.
type BoardSnapshot struct {
	BoardKey    string          `firestore:"boardKey"`
	Scope       Scope           `firestore:"scope"`
	GeoCode     string          `firestore:"geoCode"`
	RegionLabel string          `firestore:"regionLabel"`
	Window      Window          `firestore:"window"`
	Category    Category        `firestore:"category"`
	Entries     []SnapshotEntry `firestore:"entries"`
	CutoffScore int64           `firestore:"cutoffScore"`
	UpdatedAt   time.Time       `firestore:"updatedAt"`
}

// UserRankDoc is stored at rankingsUserRanks/{uid}_{boardKey}.
type UserRankDoc struct {
	UID         string         `firestore:"uid"`
	BoardKey    string         `firestore:"boardKey"`
	Scope       Scope          `firestore:"scope"`
	GeoCode     string         `firestore:"geoCode"`
	Window      Window         `firestore:"window"`
	Category    Category       `firestore:"category"`
	Rank        int32          `firestore:"rank"`
	TotalPoints int64          `firestore:"totalPoints"`
	PointsToTop int64          `firestore:"pointsToTop"`
	Breakdown   ScoreBreakdown `firestore:"breakdown"`
	UpdatedAt   time.Time      `firestore:"updatedAt"`
	ExpireAt    time.Time      `firestore:"expireAt"`
}

// RecordEventParams carries a deduplicated scoring write.
type RecordEventParams struct {
	EventKey      string
	DailyCapKey   string // optional anti-gaming daily cap doc key
	DailyCapLimit int    // >0 enforces max awards per day on DailyCapKey
	PlanCapKey    string // optional per-plan max attendee check-ins key
	PlanCapLimit  int
	CreatorUID    string
	Day           string
	Delta         ScoreBreakdown
	Now           time.Time
}

// Repo is the storage contract for the rankings module.
type Repo interface {
	GetProfile(ctx context.Context, uid string) (*RankingProfile, error)
	// GetProfiles batch-reads ranking profiles; uids with no profile are absent from the map.
	GetProfiles(ctx context.Context, uids []string) (map[string]RankingProfile, error)
	ListOptedInProfiles(ctx context.Context) ([]RankingProfile, error)
	SetProfile(ctx context.Context, uid, idemKey, reqHash string, next RankingProfile, now time.Time) (RankingProfile, bool, error)
	// ClearProfile withdraws uid: it stores WithdrawalTombstone(current) or deletes the profile when there is none to keep.
	ClearProfile(ctx context.Context, uid, idemKey, reqHash string, now time.Time) (bool, error)
	// DeleteUserRanks removes every cached rank doc of uid (withdrawal and account erasure).
	DeleteUserRanks(ctx context.Context, uid string) error

	// RecordScoreEvent atomically deduplicates EventKey, enforces optional caps, and increments rankingsDaily.
	// Returns recorded=false if duplicate or capped.
	RecordScoreEvent(ctx context.Context, p RecordEventParams) (recorded bool, err error)

	GetCreatorWindowScore(ctx context.Context, uid string, days []string) (ScoreBreakdown, error)
	ListDailyScoresInDays(ctx context.Context, days []string) ([]DailyScore, error)

	GetSnapshot(ctx context.Context, boardKey string) (*BoardSnapshot, error)
	PutSnapshot(ctx context.Context, snap BoardSnapshot) error

	GetUserRank(ctx context.Context, uid, boardKey string) (*UserRankDoc, error)
	PutUserRanks(ctx context.Context, docs []UserRankDoc) error
}

var (
	ErrInvalidRegion     = errors.New("rankings: invalid region")
	ErrGeoCooldownActive = errors.New("rankings: region change cooldown active")
	ErrKeyReused         = errors.New("rankings: idempotency key reused")
	ErrContentNotFound   = errors.New("rankings: content not found")
	ErrInvalidSignal     = errors.New("rankings: signal does not match content type")
)
