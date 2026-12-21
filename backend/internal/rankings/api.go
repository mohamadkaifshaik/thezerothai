// Package rankings implements the Regional Influencer Ranking System (District, State, Country Top 10)
// across Plans (beacons), Videos, Articles, and Posts/Media over rolling Weekly and Monthly windows.
//
// Collections owned:
//   - rankingsProfiles/{uid} (user opt-in region + 30-day geo cooldown; erased & exported on account deletion)
//   - rankingsEvents/{eventKey} (35-day TTL deduplication ledger; notPersonal)
//   - rankingsDaily/{uid}_{yyyymmdd} (45-day TTL per-creator daily breakdown; erased & exported on account deletion)
//   - rankingsSnapshots/{boardKey} (materialized Top-10 public board snapshot; notPersonal)
//   - rankingsUserRanks/{uid} (all board ranks grouped by creator, 35-day TTL). Erasure also removes legacy per-board docs.
package rankings

import (
	"context"
	"errors"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// FlagName is the wire name of FEATURE_RANKINGS, metadata["feature"] on FEATURE_DISABLED,
// and the entry in IdentityService.GetMe.enabled_features.
const FlagName = "rankings"

// FlagChecker matches *flags.Registry.
type FlagChecker interface {
	Enabled(uid, name string) bool
	GloballyOff(name string) bool
}

// Guard requires FEATURE_RANKINGS to be enabled for the caller.
func Guard(ctx context.Context, fc FlagChecker, uid string) error {
	return guard(ctx, func(u, name string) bool { return fc != nil && fc.Enabled(u, name) }, uid)
}

// GuardNotOff requires FEATURE_RANKINGS to not be globally off.
func GuardNotOff(ctx context.Context, fc FlagChecker, uid string) error {
	return guard(ctx, func(_, name string) bool { return fc != nil && !fc.GloballyOff(name) }, uid)
}

func guard(ctx context.Context, enabled func(uid, name string) bool, uid string) error {
	err := flags.Guard(ctx, enabled, uid, FlagName)
	if err == nil {
		return nil
	}
	logger.SetRequestField(ctx, "feature", FlagName)
	var ae *apierr.Error
	if errors.As(err, &ae) {
		return ae.WithMeta("feature", FlagName)
	}
	return err
}

// EngagementInput is passed by beacons, engagement, and posts modules to award deduplicated ranking points.
type EngagementInput struct {
	CreatorUID string
	ActorUID   string
	ContentID  string
	Kind       EventKind
	At         time.Time
	// SourceID is the post that carries the engagement when it is not ContentID itself (a reply's own id for a
	// comment), so deleting that post revokes the points. Optional.
	SourceID string
}

// RevokeInput undoes an earlier award: an unlike, an undone repost, a removed bookmark.
type RevokeInput struct {
	ActorUID  string
	ContentID string
	// Action is the engagement action being undone: "like", "repost" or "bookmark".
	Action string
}

// ScoreWriter is the cross-module seam used by beacons, engagement, and posts to feed the ranking engine.
// Implementations must be best-effort and never block or fail the primary user action.
type ScoreWriter interface {
	RecordEngagement(ctx context.Context, in EngagementInput) error
	// RevokeEngagement takes back the points of an undone action. Best-effort like RecordEngagement.
	RevokeEngagement(ctx context.Context, in RevokeInput) error
	// RevokeContent takes back every award carried by a deleted post (as the content or as the source).
	RevokeContent(ctx context.Context, postID string) error
}

// ActivePlanInfo is the minimal public plan preview shown on a ranked creator's breakdown card.
type ActivePlanInfo struct {
	BeaconID string
	Title    string
	Venue    string
	StartAt  time.Time
}

// ActivePlanReader resolves a creator's soonest open public plan (beacons module seam).
type ActivePlanReader interface {
	PublicPlans(ctx context.Context, uids []string, now time.Time) (map[string]*ActivePlanInfo, error)
}

// PostMeta is the minimal post metadata needed by RecordContentSignal to validate video/article signals.
type PostMeta struct {
	PostID     string
	AuthorID   string
	HasVideo   bool
	HasArticle bool
}

// PostMetaReader resolves viewer-authorized post ownership and content type (posts module seam).
type PostMetaReader interface {
	RankingPostMeta(ctx context.Context, callerUID, postID string) (*PostMeta, error)
}
