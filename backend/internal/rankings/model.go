package rankings

import (
	"context"
	"errors"
	"time"
)

// Scope is the geographic tier of a leaderboard.
type Scope string

const (
	ScopeCity    Scope = "city"
	ScopeState   Scope = "state"
	ScopeCountry Scope = "country"
	ScopeGlobal  Scope = "global"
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
	EventPostShare       EventKind = "post_share"
)

// ScoreBreakdown holds effort-weighted points across all content types.
type ScoreBreakdown struct {
	PlansPoints    int64 `firestore:"plansPts"`
	VideosPoints   int64 `firestore:"videosPts"`
	ArticlesPoints int64 `firestore:"articlesPts"`
	PostsPoints    int64 `firestore:"postsPts"`
	TotalPoints    int64 `firestore:"totalPts"`

	// How many awards earned the points of each pillar: check-ins for plans, responses for the rest. countUnknown when a part
	// of the points was earned before awards were counted.
	PlansCount    int64 `firestore:"plansN,omitempty"`
	VideosCount   int64 `firestore:"videosN,omitempty"`
	ArticlesCount int64 `firestore:"articlesN,omitempty"`
	PostsCount    int64 `firestore:"postsN,omitempty"`
}

// countUnknown is a pillar's count once it cannot be told; it stays so.
const countUnknown = -1

// addCount is the count of two sums of points together: unknown when either has points and no count of them.
func addCount(aPoints, a, bPoints, b int64) int64 {
	if a < 0 || b < 0 || (aPoints > 0 && a == 0) || (bPoints > 0 && b == 0) {
		return countUnknown
	}
	return a + b
}

// subCount takes b awards back from a; the count of no points is always 0.
func subCount(pointsLeft, a, b int64) int64 {
	switch {
	case pointsLeft == 0:
		return 0
	case a <= 0 || b <= 0 || a <= b:
		return countUnknown
	}
	return a - b
}

// counted returns b, the delta of one award, with that award counted.
func (b ScoreBreakdown) counted() ScoreBreakdown {
	for _, p := range []struct {
		points int64
		count  *int64
	}{{b.PlansPoints, &b.PlansCount}, {b.VideosPoints, &b.VideosCount}, {b.ArticlesPoints, &b.ArticlesCount}, {b.PostsPoints, &b.PostsCount}} {
		if p.points > 0 {
			*p.count = 1
		}
	}
	return b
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
	b.PlansCount = addCount(b.PlansPoints, b.PlansCount, other.PlansPoints, other.PlansCount)
	b.VideosCount = addCount(b.VideosPoints, b.VideosCount, other.VideosPoints, other.VideosCount)
	b.ArticlesCount = addCount(b.ArticlesPoints, b.ArticlesCount, other.ArticlesPoints, other.ArticlesCount)
	b.PostsCount = addCount(b.PostsPoints, b.PostsCount, other.PostsPoints, other.PostsCount)
	b.PlansPoints += other.PlansPoints
	b.VideosPoints += other.VideosPoints
	b.ArticlesPoints += other.ArticlesPoints
	b.PostsPoints += other.PostsPoints
	b.TotalPoints = b.PlansPoints + b.VideosPoints + b.ArticlesPoints + b.PostsPoints
}

// RankingProfile is stored at rankingsProfiles/{uid}.
type RankingProfile struct {
	RegionEpoch string `firestore:"regionEpoch,omitempty"`
	UID         string `firestore:"uid"`
	OptedIn     bool   `firestore:"optedIn"`
	// AreaID is the catalogue id the user picked (a city or a neighbourhood). The codes below are derived from it and are
	// re-derived on read (Service.canonicalProfile), so a catalogue change (a retired id with a successor, a city moved to
	// another state) re-buckets the profile without a backfill. Empty on profiles written before catalogue v3.
	AreaID           string    `firestore:"areaId,omitempty"`
	CountryCode      string    `firestore:"countryCode"`
	CountryName      string    `firestore:"countryName"`
	StateCode        string    `firestore:"stateCode"`
	StateName        string    `firestore:"stateName"`
	CityCode         string    `firestore:"cityCode"`
	CityName         string    `firestore:"cityName"`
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
	case ScopeGlobal:
		return "GLOBAL"
	case ScopeCountry:
		return p.CountryCode
	case ScopeState:
		return p.StateCode
	default:
		return p.CityCode
	}
}

// RegionLabelFor returns the profile's display label for scope.
func (p RankingProfile) RegionLabelFor(scope Scope) string {
	switch scope {
	case ScopeGlobal:
		return "Global"
	case ScopeCountry:
		return p.CountryName
	case ScopeState:
		return p.StateName
	default:
		return p.CityName
	}
}

// DailyScore is stored at rankingsDaily/{uid}_{yyyymmdd}.
type DailyScore struct {
	RegionEpoch string `firestore:"regionEpoch,omitempty"`
	UID         string `firestore:"uid"`
	Day         string `firestore:"day"` // YYYYMMDD in IST
	CountryCode string `firestore:"countryCode"`
	StateCode   string `firestore:"stateCode"`
	CityCode    string `firestore:"cityCode"`
	// Breakdown is what counts: the plans and the best MaxItemsPerDay posts, videos and articles of Tally.
	Breakdown ScoreBreakdown `firestore:"breakdown"`
	Tally     Tally          `firestore:"tally" json:"-"`
	UpdatedAt time.Time      `firestore:"updatedAt"`
	ExpireAt  time.Time      `firestore:"expireAt"`
}

// SnapshotEntry is one Top-10 ranked creator in a materialized board snapshot.
type SnapshotEntry struct {
	RegionEpoch     string         `firestore:"regionEpoch,omitempty"`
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
	Generation  string          `firestore:"generation,omitempty"`
	BoardKey    string          `firestore:"boardKey"`
	Scope       Scope           `firestore:"scope"`
	GeoCode     string          `firestore:"geoCode"`
	RegionLabel string          `firestore:"regionLabel"`
	Window      Window          `firestore:"window"`
	Category    Category        `firestore:"category"`
	Entries     []SnapshotEntry `firestore:"entries"`
	CutoffScore int64           `firestore:"cutoffScore"`
	UpdatedAt   time.Time       `firestore:"updatedAt"`
	// ScoredCreators is how many opted-in creators of the region have points on this board from enough people. Below
	// MinCreatorsPerBoard the board is not published (no entries) so a lone creator never "tops" a region.
	ScoredCreators int32 `firestore:"scoredCreators"`
	// ContentHash excludes publication metadata so unchanged content can be counted across editions.
	ContentHash string `firestore:"contentHash,omitempty"`
}

// RollupMeta is rankingsMeta/rollup: what the last successful run published, so the next one can empty boards
// that lost all their creators without listing the snapshots collection.
type RollupMeta struct {
	Slot          int       `firestore:"slot,omitempty"`
	Generation    string    `firestore:"generation,omitempty"`
	Boards        []string  `firestore:"boards"`
	LastSuccessAt time.Time `firestore:"lastSuccessAt"`
	Creators      int       `firestore:"creators"`
	BoardsWritten int       `firestore:"boardsWritten"`
	BoardsSkipped int       `firestore:"boardsSkipped"`
	// CityKeys is false on a run stored before the City tier was renamed: its boards are under the old keys.
	CityKeys bool `firestore:"cityKeys"`
	// Week is the last week (WeekPlace.Week) whose places were noted.
	Week string `firestore:"week,omitempty"`
}

// userRanksDoc contains one creator's ranks for one edition in a single document.
type userRanksDoc struct {
	Generation string                 `firestore:"generation,omitempty"`
	UID        string                 `firestore:"uid"`
	Ranks      map[string]UserRankDoc `firestore:"ranks"`
	UpdatedAt  time.Time              `firestore:"updatedAt"`
	ExpireAt   time.Time              `firestore:"expireAt"`
}

// UserRankDoc is one board rank of a creator, stored in the ranks map of rankingsUserRanks/{uid}.
type UserRankDoc struct {
	RegionEpoch string   `firestore:"regionEpoch,omitempty"`
	UID         string   `firestore:"uid"`
	BoardKey    string   `firestore:"boardKey"`
	Scope       Scope    `firestore:"scope"`
	GeoCode     string   `firestore:"geoCode"`
	Window      Window   `firestore:"window"`
	Category    Category `firestore:"category"`
	Rank        int32    `firestore:"rank"`
	TotalPoints int64    `firestore:"totalPoints"`
	PointsToTop int64    `firestore:"pointsToTop"`
	// PointsToNext is how many points reach NextRank, the place above (sharing it on a tie). Both 0 at the top.
	PointsToNext int64          `firestore:"pointsToNext,omitempty"`
	NextRank     int32          `firestore:"nextRank,omitempty"`
	Breakdown    ScoreBreakdown `firestore:"breakdown"`
	UpdatedAt    time.Time      `firestore:"updatedAt"`
	ExpireAt     time.Time      `firestore:"expireAt"`
}

// RecordEventParams carries a deduplicated scoring write.
type RecordEventParams struct {
	EventKey      string
	DailyCapKey   string // optional anti-gaming daily cap doc key
	DailyCapLimit int    // >0 enforces max awards per day on DailyCapKey
	PlanCapKey    string // optional per-plan max attendee check-ins key
	PlanCapLimit  int
	// PairCapKey is the document of what the actor gave the creator in the last days (pairAllows).
	PairCapKey string
	// OrgCapKey caps how many distinct plans of one organiser score in a day (OrgCapLimit plans).
	OrgCapKey   string
	OrgCapLimit int
	CreatorUID  string
	ActorUID    string
	ContentID   string
	SourceID    string
	Kind        EventKind
	Day         string
	Delta       ScoreBreakdown
	Now         time.Time
}

// LedgerEntry is a rankingsEvents/{eventKey} award: enough to revoke it later. Revoked entries stay until their TTL so
// a re-like can score again (through the caps) without double counting.
type LedgerEntry struct {
	RegionEpoch string         `firestore:"regionEpoch,omitempty"`
	At          time.Time      `firestore:"at"`
	ExpireAt    time.Time      `firestore:"expireAt"`
	CreatorUID  string         `firestore:"creatorUid,omitempty"`
	ActorUID    string         `firestore:"actorUid,omitempty"`
	ContentID   string         `firestore:"contentId,omitempty"`
	SourceID    string         `firestore:"sourceId,omitempty"`
	Kind        EventKind      `firestore:"kind,omitempty"`
	Day         string         `firestore:"day,omitempty"`
	Delta       ScoreBreakdown `firestore:"delta"`
	Revoked     bool           `firestore:"revoked,omitempty"`
}

// CapState is what the caps of one award read in its transaction. Zero values mean the cap doc does not exist.
type CapState struct {
	Daily, Plan int
	PairDays    map[string]PairDay
	OrgPlans    []string
}

// AwardAllowed decides one award from the creator's profile, the existing ledger entry and the caps. Shared by every
// Repo so the rules cannot drift between storage backends.
func AwardAllowed(p RecordEventParams, creator *RankingProfile, ledger *LedgerEntry, caps CapState) bool {
	if creator == nil || !creator.OptedIn {
		return false // only opted-in creators accumulate points: no writes for everyone else
	}
	if ledger != nil && !ledger.Revoked {
		return false // already awarded
	}
	if p.DailyCapKey != "" && p.DailyCapLimit > 0 && caps.Daily >= p.DailyCapLimit {
		return false
	}
	if p.PlanCapKey != "" && p.PlanCapLimit > 0 && caps.Plan >= p.PlanCapLimit {
		return false
	}
	if p.PairCapKey != "" && !pairAllows(caps.PairDays, p) {
		return false
	}
	if p.OrgCapKey != "" && p.OrgCapLimit > 0 && len(caps.OrgPlans) >= p.OrgCapLimit && !containsStr(caps.OrgPlans, p.ContentID) {
		return false
	}
	return true
}

func containsStr(xs []string, x string) bool {
	for _, v := range xs {
		if v == x {
			return true
		}
	}
	return false
}

// Sub subtracts o, never going below zero in any pillar.
func (b *ScoreBreakdown) Sub(o ScoreBreakdown) {
	clamp := func(v int64) int64 {
		if v < 0 {
			return 0
		}
		return v
	}
	b.PlansPoints = clamp(b.PlansPoints - o.PlansPoints)
	b.VideosPoints = clamp(b.VideosPoints - o.VideosPoints)
	b.ArticlesPoints = clamp(b.ArticlesPoints - o.ArticlesPoints)
	b.PostsPoints = clamp(b.PostsPoints - o.PostsPoints)
	b.TotalPoints = clamp(b.TotalPoints - o.TotalPoints)
	if o.PlansPoints > 0 {
		b.PlansCount = subCount(b.PlansPoints, b.PlansCount, o.PlansCount)
	}
	if o.VideosPoints > 0 {
		b.VideosCount = subCount(b.VideosPoints, b.VideosCount, o.VideosCount)
	}
	if o.ArticlesPoints > 0 {
		b.ArticlesCount = subCount(b.ArticlesPoints, b.ArticlesCount, o.ArticlesCount)
	}
	if o.PostsPoints > 0 {
		b.PostsCount = subCount(b.PostsPoints, b.PostsCount, o.PostsCount)
	}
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
	// RevokeScoreEvent takes back the first live award among eventKeys whose kind is in kinds. False when none.
	RevokeScoreEvent(ctx context.Context, eventKeys []string, kinds []EventKind) (revoked bool, err error)
	// RevokeContentEvents takes back every live award whose contentId or sourceId is postID. Returns how many.
	RevokeContentEvents(ctx context.Context, postID string) (int, error)

	GetCreatorWindowScore(ctx context.Context, uid string, days []string) (ScoreBreakdown, error)
	StreamDailyScoresInDays(ctx context.Context, days []string, fn func(DailyScore) error) error

	GetSnapshot(ctx context.Context, boardKey string) (*BoardSnapshot, error)
	PutSnapshot(ctx context.Context, snap BoardSnapshot) error
	// RemoveFromSnapshot transactionally removes uid from boardKey's snapshot if present.
	RemoveFromSnapshot(ctx context.Context, boardKey, uid string) error
	// AcquireLease takes the named lease for holder until now+ttl unless another holder has it. ReleaseLease drops it
	// if holder still has it.
	AcquireLease(ctx context.Context, name, holder string, now time.Time, ttl time.Duration) (bool, error)
	ReleaseLease(ctx context.Context, name, holder string) error
	GetRollupMeta(ctx context.Context) (*RollupMeta, error)
	PutRollupMeta(ctx context.Context, m RollupMeta) error

	// GetUserRanks reads every board rank of uid (one document). rolledUp is false when no rollup has written uid's
	// document yet (a creator who opted in after the last run).
	GetUserRanks(ctx context.Context, uid string) (ranks map[string]UserRankDoc, rolledUp bool, err error)
	PutUserRanks(ctx context.Context, docs []UserRankDoc) error
	// NoteWeek adds each creator's place of one week to the last weeksKept kept; the same week again replaces it.
	NoteWeek(ctx context.Context, places map[string]WeekPlace, now time.Time) error
	// GetWeeks reads the kept places of uid, oldest first.
	GetWeeks(ctx context.Context, uid string) ([]WeekPlace, error)
}

var (
	ErrInvalidRegion     = errors.New("rankings: invalid region")
	ErrGeoCooldownActive = errors.New("rankings: region change cooldown active")
	ErrKeyReused         = errors.New("rankings: idempotency key reused")
	ErrContentNotFound   = errors.New("rankings: content not found")
	ErrInvalidSignal     = errors.New("rankings: signal does not match content type")
)
