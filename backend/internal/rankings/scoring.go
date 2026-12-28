package rankings

import (
	"fmt"
	"strings"
	"time"
)

const (
	// Multi-modal effort/intent-weighted points.
	PointsPlanCheckIn   int64 = 25
	PointsVideoEngage   int64 = 8
	PointsArticleEngage int64 = 6
	PointsPostSave      int64 = 4
	PointsPostComment   int64 = 3
	PointsPostLike      int64 = 2
	PointsPostRepost    int64 = 2
	PointsPostShare     int64 = 2

	// Anti-gaming limits.
	MaxPlanCheckInsPerAttendeePerDay = 3
	MaxPlanCheckInsPerBeacon         = 10
	// MaxPointsPerActorPerCreatorPerDay stops one fan (or one sock puppet) from carrying a creator: everything one actor
	// gives one creator, plan check-ins aside, stops scoring at this many points per IST day.
	MaxPointsPerActorPerCreatorPerDay int64 = 20
	// MaxPointsPerActorPerCreatorPerWeek is the same over any 7 IST days, plan check-ins included, so that a place comes
	// from many people and not from a few who come back every day.
	MaxPointsPerActorPerCreatorPerWeek int64 = 40
	// MaxItemsPerDay stops flooding: only a creator's best posts, videos and articles of an IST day count, and one actor
	// can give points to as many of them (a fan who likes everything keeps their week's points for what counts).
	MaxItemsPerDay = 3
	// MinPeopleForRank: a creator gets a place only when this many different people responded in the board's window.
	MinPeopleForRank = 10
	// MaxScoredPlansPerOrganiserPerDay stops plan spam: only this many distinct plans per organiser score per day.
	MaxScoredPlansPerOrganiserPerDay = 3
	// MinActorAccountAge: engagement from accounts younger than this never earns points (fresh sock puppets).
	MinActorAccountAge = 7 * 24 * time.Hour
	GeoChangeCooldown  = 30 * 24 * time.Hour

	// ScorePolicyVersion goes up when the rules above change what the same responses are worth. 2: the week's limit, the
	// best 3 a day and the 10 people of a place.
	ScorePolicyVersion = 2

	// Retention TTLs.
	EventLedgerTTL = 35 * 24 * time.Hour
	DailyScoreTTL  = 45 * 24 * time.Hour
	UserRankTTL    = 35 * 24 * time.Hour

	// TopN is the number of creators stored per board.
	TopN = 10
)

var istLocation = time.FixedZone("IST", 5*3600+30*60)

// ISTDay returns YYYYMMDD in Asia/Kolkata (+05:30), matching Dzeroth's dailyStats/impressions convention.
func ISTDay(t time.Time) string {
	return t.In(istLocation).Format("20060102")
}

// RollingDays returns the last n IST calendar day keys (newest first, inclusive of now).
func RollingDays(now time.Time, n int) []string {
	if n <= 0 {
		return nil
	}
	base := now.In(istLocation)
	days := make([]string, n)
	for i := 0; i < n; i++ {
		days[i] = base.AddDate(0, 0, -i).Format("20060102")
	}
	return days
}

// BoardKey builds the deterministic document ID for a materialized Top-10 snapshot.
func BoardKey(scope Scope, geoCode string, window Window, category Category) string {
	return fmt.Sprintf("%s_%s_%s_%s", scope, strings.ToLower(strings.TrimSpace(geoCode)), window, category)
}

// ScoreDeltaFor maps an EngagementInput into its weighted ScoreBreakdown delta and deduplication keys.
// Returns ok=false if the event is invalid or self-engagement.
func ScoreDeltaFor(in EngagementInput) (RecordEventParams, bool) {
	if in.CreatorUID == "" || in.ActorUID == "" || in.ContentID == "" {
		return RecordEventParams{}, false
	}
	// Anti-gaming: self-engagement never earns ranking points.
	if in.CreatorUID == in.ActorUID {
		return RecordEventParams{}, false
	}
	now := in.At
	if now.IsZero() {
		now = time.Now().UTC()
	}
	day := ISTDay(now)

	p := RecordEventParams{
		CreatorUID: in.CreatorUID,
		ActorUID:   in.ActorUID,
		ContentID:  in.ContentID,
		SourceID:   in.SourceID,
		Kind:       in.Kind,
		Day:        day,
		Now:        now,
	}

	switch in.Kind {
	case EventPlanCheckIn:
		p.EventKey = fmt.Sprintf("plan_%s_%s", in.ContentID, in.ActorUID)
		p.DailyCapKey = fmt.Sprintf("cap_plan_day_%s_%s", in.ActorUID, day)
		p.DailyCapLimit = MaxPlanCheckInsPerAttendeePerDay
		p.PlanCapKey = fmt.Sprintf("cap_plan_beacon_%s", in.ContentID)
		p.PlanCapLimit = MaxPlanCheckInsPerBeacon
		p.OrgCapKey = fmt.Sprintf("cap_plan_org_%s_%s", in.CreatorUID, day)
		p.OrgCapLimit = MaxScoredPlansPerOrganiserPerDay
		p.Delta = ScoreBreakdown{PlansPoints: PointsPlanCheckIn, TotalPoints: PointsPlanCheckIn}

	case EventVideoWatch, EventVideoShare, EventVideoComment:
		// Deduplicated once per viewer/video across watch completion, share, or comment.
		p.EventKey = fmt.Sprintf("video_%s_%s", in.ContentID, in.ActorUID)
		p.Delta = ScoreBreakdown{VideosPoints: PointsVideoEngage, TotalPoints: PointsVideoEngage}

	case EventArticleDwell, EventArticleBookmark, EventArticleRepost:
		// Deduplicated once per viewer/article across read-time dwell, bookmark, or repost.
		p.EventKey = fmt.Sprintf("article_%s_%s", in.ContentID, in.ActorUID)
		p.Delta = ScoreBreakdown{ArticlesPoints: PointsArticleEngage, TotalPoints: PointsArticleEngage}

	case EventPostSave:
		p.EventKey = fmt.Sprintf("post_%s_%s_save", in.ContentID, in.ActorUID)
		p.Delta = ScoreBreakdown{PostsPoints: PointsPostSave, TotalPoints: PointsPostSave}

	case EventPostComment:
		p.EventKey = fmt.Sprintf("post_%s_%s_comment", in.ContentID, in.ActorUID)
		p.Delta = ScoreBreakdown{PostsPoints: PointsPostComment, TotalPoints: PointsPostComment}

	case EventPostLike:
		p.EventKey = fmt.Sprintf("post_%s_%s_like", in.ContentID, in.ActorUID)
		p.Delta = ScoreBreakdown{PostsPoints: PointsPostLike, TotalPoints: PointsPostLike}

	case EventPostRepost:
		p.EventKey = fmt.Sprintf("post_%s_%s_repost", in.ContentID, in.ActorUID)
		p.Delta = ScoreBreakdown{PostsPoints: PointsPostRepost, TotalPoints: PointsPostRepost}

	case EventPostShare:
		p.EventKey = fmt.Sprintf("post_%s_%s_share", in.ContentID, in.ActorUID)
		p.Delta = ScoreBreakdown{PostsPoints: PointsPostShare, TotalPoints: PointsPostShare}

	default:
		return RecordEventParams{}, false
	}
	p.PairCapKey = fmt.Sprintf("cap_pair_%s_%s", in.ActorUID, in.CreatorUID)

	p.Delta = p.Delta.counted()

	return p, true
}

// RevokeKeysFor lists the ledger keys an undone action may have scored under, with the kinds it may have scored as.
// An undone action only takes back an award of its own kind: unbookmarking an article never revokes the points its
// read-time dwell earned under the same key. ok=false for an action that never scores.
func RevokeKeysFor(in RevokeInput) (keys []string, kinds []EventKind, ok bool) {
	if in.ActorUID == "" || in.ContentID == "" {
		return nil, nil, false
	}
	c, a := in.ContentID, in.ActorUID
	switch in.Action {
	case "like":
		return []string{fmt.Sprintf("post_%s_%s_like", c, a)}, []EventKind{EventPostLike}, true
	case "repost":
		return []string{fmt.Sprintf("post_%s_%s_repost", c, a), fmt.Sprintf("article_%s_%s", c, a)},
			[]EventKind{EventPostRepost, EventArticleRepost}, true
	case "bookmark":
		return []string{fmt.Sprintf("post_%s_%s_save", c, a), fmt.Sprintf("article_%s_%s", c, a)},
			[]EventKind{EventPostSave, EventArticleBookmark}, true
	}
	return nil, nil, false
}

// PrimaryStrength returns the creator's dominant content pillar badge label.
func PrimaryStrength(b ScoreBreakdown) string {
	type pillar struct {
		label string
		pts   int64
	}
	pillars := []pillar{
		{label: "Plan Host", pts: b.PlansPoints},
		{label: "Video Creator", pts: b.VideosPoints},
		{label: "Microblogger", pts: b.ArticlesPoints},
		{label: "Post Creator", pts: b.PostsPoints},
	}
	best := pillars[0]
	for _, p := range pillars[1:] {
		if p.pts > best.pts {
			best = p
		}
	}
	if best.pts == 0 {
		return "Rising Creator"
	}
	return best.label
}
