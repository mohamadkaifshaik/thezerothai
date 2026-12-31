package rankings

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"log/slog"
	"strings"
	"sync"
	"time"

	"connectrpc.com/connect"
	"golang.org/x/sync/errgroup"
	"golang.org/x/sync/singleflight"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// Deps wires the rankings Service.
type Deps struct {
	Repo        Repo
	Geo         *GeoResolver
	Directory   identity.Directory
	ActivePlans ActivePlanReader
	PostMeta    PostMetaReader
	Flags       FlagChecker
	CacheTTL    time.Duration
	Now         func() time.Time
	// Disqualified lists the accounts a moderator disqualified from the leaderboards; the rollup leaves them out.
	// nil disqualifies nobody.
	Disqualified Disqualifier
	// Blocks hides creators the viewer blocks or who block the viewer, on the leaderboard and the creator breakdown
	// (the graph's block contract). Nil hides nobody (tests and tools only; apiserver always wires it).
	Blocks BlockFilter
	// MinCreatorsPerBoard overrides the publish threshold (0 = MinCreatorsPerBoard). Dev only, to see boards with
	// a handful of test accounts.
	MinCreatorsPerBoard int
	// MinPeopleForRank overrides how many people a place needs (0 = MinPeopleForRank). Dev and tests only.
	MinPeopleForRank int
}

// Service implements rankings reads, opt-in region management, and engagement scoring.
type Service struct {
	boardLoads   singleflight.Group
	repo         Repo
	geo          *GeoResolver
	directory    identity.Directory
	activePlans  ActivePlanReader
	postMeta     PostMetaReader
	flags        FlagChecker
	cacheMu      sync.RWMutex
	cacheTTL     time.Duration
	snapCache    *cache.LRU[string, BoardSnapshot]
	now          func() time.Time
	minCreators  int
	minPeople    int
	disqualified Disqualifier
	blocks       BlockFilter
}

// BlockFilter is graph.BlockFilter: which candidates a block in either direction hides from the viewer. An error means
// the answer is unknown, and the read fails closed.
type BlockFilter interface {
	HiddenByBlock(ctx context.Context, viewerUID string, candidateUIDs []string) (map[string]bool, error)
}

// Disqualifier is moderation's leaderboard disqualification list (moderation.FirestoreRepo.LeaderboardDisqualified).
type Disqualifier interface {
	LeaderboardDisqualified(ctx context.Context, now time.Time) (map[string]struct{}, error)
}

// NewService constructs a rankings Service with an in-memory per-instance snapshot cache.
func NewService(d Deps) *Service {
	ttl := d.CacheTTL
	if ttl <= 0 {
		ttl = 60 * time.Second
	}
	nowFn := d.Now
	if nowFn == nil {
		nowFn = time.Now
	}
	minCreators := d.MinCreatorsPerBoard
	if minCreators <= 0 {
		minCreators = MinCreatorsPerBoard
	}
	minPeople := d.MinPeopleForRank
	if minPeople <= 0 {
		minPeople = MinPeopleForRank
	}
	return &Service{
		repo:         d.Repo,
		geo:          d.Geo,
		directory:    d.Directory,
		activePlans:  d.ActivePlans,
		postMeta:     d.PostMeta,
		flags:        d.Flags,
		cacheTTL:     ttl,
		snapCache:    cache.New[string, BoardSnapshot](512, ttl),
		disqualified: d.Disqualified,
		blocks:       d.Blocks,
		now:          nowFn,
		minCreators:  minCreators,
		minPeople:    minPeople,
	}
}

var _ ScoreWriter = (*Service)(nil)

// LeaderboardView is the hydrated domain response of GetLeaderboard.
type LeaderboardView struct {
	SnapshotID  string
	ComputedAt  time.Time
	Stale       bool
	Scope       Scope
	GeoCode     string
	RegionLabel string
	Window      Window
	Category    Category
	Entries     []HydratedEntry
	Viewer      ViewerRankView
	UpdatedAt   time.Time
	// NextRefreshAt is when the next daily rollup is expected (NextRollupAt).
	NextRefreshAt  time.Time
	ScoredCreators int32
	MinCreators    int32
}

// HydratedEntry combines a SnapshotEntry with live identity profile metadata.
type HydratedEntry struct {
	SnapshotEntry
	Profile *identity.Profile
}

// ViewerRankView is the caller's personal rank and opt-in status.
type ViewerRankView struct {
	OptedIn          bool
	GraceUntil       time.Time
	Rank             int32
	TotalPoints      int64
	PointsToTop10    int64
	PointsToNext     int64
	NextRank         int32
	GeoCode          string
	RegionLabel      string
	GeoCooldownUntil time.Time
	Breakdown        ScoreBreakdown
}

// CreatorBreakdownView is the hydrated response of GetCreatorBreakdown.
type CreatorBreakdownView struct {
	Profile         *identity.Profile
	PrimaryStrength string
	Breakdown       ScoreBreakdown
	ActivePlan      *ActivePlanInfo
	RegionLabel     string
	// Rank is the place in the creator's city on this window's board, 0 without one. Weeks are the places of past weeks there,
	// oldest first (the month window only).
	Rank  int32
	Weeks []WeekPlace
}

// GetLeaderboard serves a cached Top-10 regional board plus the caller's own rank and opt-in info.
func (s *Service) GetLeaderboard(ctx context.Context, callerUID string, scope Scope, geoCode string, window Window, category Category) (*LeaderboardView, error) {
	if err := GuardNotOff(ctx, s.flags, callerUID); err != nil {
		return nil, err
	}
	if scope == "" {
		scope = ScopeCity
	}
	if window == "" {
		window = WindowWeek
	}
	if category == "" {
		category = CategoryAll
	}

	prof, err := s.repo.GetProfile(ctx, callerUID)
	if err != nil {
		return nil, err
	}
	prof = s.canonicalProfilePtr(prof)

	// Rankings never reads the area saved for Happening nearby: that area was consented for plans nearby only
	// (location.proto), so it is not used to suggest a city or pick a board here. A caller who has not opted in names a
	// region, or sees the Country board.
	//
	// Resolve the target board. An explicit geo_code must name a real region for the scope (no arbitrary board keys);
	// otherwise the caller's own region. A caller with no region sees the Country board, and an empty City/State board
	// (never a guessed default region).
	var resolvedGeo string
	if raw := strings.TrimSpace(geoCode); raw != "" {
		canon, ok := s.geo.CanonicalGeo(scope, raw)
		if !ok {
			return nil, apierr.New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, "unknown region for scope").
				WithMeta("field", "geo_code")
		}
		resolvedGeo = canon
	} else if prof != nil && prof.OptedIn {
		resolvedGeo = prof.GeoCodeFor(scope)
	}
	if resolvedGeo == "" && scope == ScopeGlobal {
		resolvedGeo = "GLOBAL"
	}
	if resolvedGeo == "" && scope == ScopeCountry {
		resolvedGeo = DefaultCountryCode
	}

	regionLabel := ""
	if resolvedGeo != "" && s.geo != nil {
		if lbl, ok := s.geo.LabelFor(scope, resolvedGeo); ok {
			regionLabel = lbl
		}
	}

	meta, err := s.repo.GetRollupMeta(ctx)
	if err != nil {
		return nil, err
	}
	ctx = withEdition(ctx, meta, nil)
	var snap BoardSnapshot
	if resolvedGeo != "" {
		snap, err = s.getSnapshotCached(ctx, BoardKey(scope, resolvedGeo, window, category))
		if err != nil {
			return nil, err
		}
	}

	// Hydrate Top-10 entries with live profiles.
	entries := make([]HydratedEntry, 0, len(snap.Entries))
	uids := make([]string, 0, len(snap.Entries))
	for _, e := range snap.Entries {
		uids = append(uids, e.UID)
	}
	profiles, err := s.batchProfiles(ctx, uids)
	if err != nil {
		return nil, err
	}
	hidden, err := s.hiddenByBlock(ctx, callerUID, uids)
	if err != nil {
		return nil, err
	}
	for _, e := range snap.Entries {
		p := profiles[e.UID]
		if s.directory != nil && (p == nil || p.IsPrivate || p.Status != identity.AccountStatusActive) {
			continue
		}
		if hidden[e.UID] {
			// A block either way: the creator is not on this viewer's board, exactly as a withdrawn one (no gap, no
			// placeholder), and neither is their active plan.
			continue
		}
		// Ignore embedded plan metadata in legacy snapshots.
		e.ActiveBeaconID, e.ActivePlanTitle, e.ActivePlanVenue, e.ActivePlanStart = "", "", "", time.Time{}
		entries = append(entries, HydratedEntry{SnapshotEntry: e, Profile: p})
	}

	visible := make([]string, 0, len(entries))
	for _, e := range entries {
		visible = append(visible, e.UID)
	}
	plans := s.livePlans(ctx, visible)
	for i := range entries {
		e := &entries[i]
		if plan := plans[e.UID]; plan != nil {
			e.ActiveBeaconID, e.ActivePlanTitle, e.ActivePlanVenue, e.ActivePlanStart = plan.BeaconID, plan.Title, plan.Venue, plan.StartAt
		}
	}

	// Build caller's own rank summary.
	viewer := ViewerRankView{
		GeoCode:     resolvedGeo,
		RegionLabel: regionLabel,
	}
	if prof != nil && prof.OptedIn {
		viewer.OptedIn = true
		viewer.GeoCooldownUntil = prof.GeoCooldownUntil
		viewer.GraceUntil = prof.GraceUntil
		viewer.GeoCode = prof.GeoCodeFor(scope)
		viewer.RegionLabel = prof.RegionLabelFor(scope)

		viewerBoardKey := BoardKey(scope, viewer.GeoCode, window, category)
		ranks, rolledUp, err := s.currentRanks(ctx, callerUID, prof)
		if err != nil {
			return nil, err
		}
		if ur, ok := ranks[viewerBoardKey]; ok {
			viewer.Rank, viewer.TotalPoints, viewer.PointsToTop10, viewer.Breakdown = ur.Rank, ur.TotalPoints, ur.PointsToTop, ur.Breakdown
			viewer.PointsToNext, viewer.NextRank = ur.PointsToNext, ur.NextRank
		} else {
			own := snap
			if viewer.GeoCode != resolvedGeo {
				own, err = s.getSnapshotCached(ctx, viewerBoardKey)
				if err != nil {
					return nil, err
				}
			}
			if !rolledUp {
				b, err := s.repo.GetCreatorWindowScore(ctx, callerUID, prof.RegionDays(RollingDays(s.now(), window.Days())))
				if err != nil {
					return nil, err
				}
				viewer.Breakdown, viewer.TotalPoints = b, b.CategoryScore(category)
			}
			if len(own.Entries) > 0 && own.CutoffScore > 0 && own.CutoffScore >= viewer.TotalPoints {
				viewer.PointsToTop10 = own.CutoffScore - viewer.TotalPoints + 1
			}
		}
	}

	updatedAt := snap.UpdatedAt
	if updatedAt.IsZero() {
		updatedAt = s.now().UTC()
	}

	computed := snap.UpdatedAt
	if meta != nil && !meta.LastSuccessAt.IsZero() {
		computed = meta.LastSuccessAt
	}
	return &LeaderboardView{SnapshotID: pinned(ctx).generation, ComputedAt: computed, Stale: computed.IsZero() || s.now().Sub(computed) > 26*time.Hour,
		Scope:       scope,
		GeoCode:     resolvedGeo,
		RegionLabel: regionLabel,
		Window:      window,
		Category:    category,
		Entries:     entries,
		Viewer:      viewer,
		UpdatedAt:   updatedAt,
		// A board's creators withdrawn since the rollup are already filtered from entries; the count is the rollup's.
		NextRefreshAt:  NextRollupAt(s.now()),
		ScoredCreators: snap.ScoredCreators,
		MinCreators:    clampInt32(s.minCreators),
	}, nil
}

// GetCreatorBreakdown returns a creator's rolling window score split and active public plan preview.
func (s *Service) GetCreatorBreakdown(ctx context.Context, callerUID, creatorUID string, window Window) (*CreatorBreakdownView, error) {
	if err := GuardNotOff(ctx, s.flags, callerUID); err != nil {
		return nil, err
	}
	if strings.TrimSpace(creatorUID) == "" {
		return nil, apierr.New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, "creator_user_id is required").
			WithMeta("field", "creator_user_id")
	}
	if window == "" {
		window = WindowWeek
	}

	profiles, err := s.batchProfiles(ctx, []string{creatorUID})
	if err != nil {
		return nil, err
	}
	p := profiles[creatorUID]
	if p == nil || p.Status != identity.AccountStatusActive || (p.IsPrivate && creatorUID != callerUID) {
		return nil, apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "creator not found")
	}
	// A block either way answers exactly as a missing creator: no profile, no score and above all no plan venue.
	hidden, err := s.hiddenByBlock(ctx, callerUID, []string{creatorUID})
	if err != nil {
		return nil, err
	}
	if hidden[creatorUID] {
		return nil, apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "creator not found")
	}

	// DPDP: another creator's activity breakdown is shown only while they are opted in to public rankings.
	rp, err := s.repo.GetProfile(ctx, creatorUID)
	if err != nil {
		return nil, err
	}
	rp = s.canonicalProfilePtr(rp)
	optedIn := rp != nil && rp.OptedIn
	if !optedIn && creatorUID != callerUID {
		return nil, apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "creator not found")
	}

	// The rollup's numbers, so the panel matches the board (one read). Only a creator not rolled up yet falls back
	// to summing the days since their region was set.
	var breakdown ScoreBreakdown
	ranks, rolledUp, err := s.currentRanks(ctx, creatorUID, rp)
	if err != nil {
		return nil, err
	}
	if optedIn && rolledUp {
		breakdown = ranks[BoardKey(ScopeCountry, rp.CountryCode, window, CategoryAll)].Breakdown
	} else {
		days := RollingDays(s.now(), window.Days())
		if optedIn {
			days = rp.RegionDays(days)
		}
		if breakdown, err = s.repo.GetCreatorWindowScore(ctx, creatorUID, days); err != nil {
			return nil, err
		}
	}

	activePlan := s.livePlans(ctx, []string{creatorUID})[creatorUID]

	regionLabel, rank := "", int32(0)
	var weeks []WeekPlace
	if optedIn {
		regionLabel = rp.CityName
		rank = ranks[BoardKey(ScopeCity, rp.CityCode, window, CategoryAll)].Rank
		if window == WindowMonth {
			if weeks, err = s.weeksIn(ctx, creatorUID, rp); err != nil {
				return nil, err
			}
		}
	}

	return &CreatorBreakdownView{
		Profile:         p,
		PrimaryStrength: PrimaryStrength(breakdown),
		Breakdown:       breakdown,
		ActivePlan:      activePlan,
		RegionLabel:     regionLabel,
		Rank:            rank,
		Weeks:           weeks,
	}, nil
}

// SetRankingRegion opts the caller into regional rankings (or updates their region subject to the 30-day cooldown).
func (s *Service) SetRankingRegion(ctx context.Context, callerUID, areaID, idemKey string) (*ViewerRankView, error) {
	if err := Guard(ctx, s.flags, callerUID); err != nil {
		return nil, err
	}
	if !idempotency.KeyFormatValid(idemKey) {
		return nil, apierr.New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, "invalid idempotency key").
			WithMeta("field", "idempotency_key")
	}
	areaID = strings.TrimSpace(areaID)
	if s.geo == nil || !s.geo.Pickable(areaID) {
		return nil, apierr.New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, "unknown or retired area").
			WithMeta("field", "area_id")
	}
	h, err := s.geo.ResolveArea(areaID)
	if err != nil {
		return nil, apierr.New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, "unknown region").
			WithMeta("field", "area_id")
	}

	now := s.now().UTC()
	next := RankingProfile{
		UID:         callerUID,
		OptedIn:     true,
		AreaID:      areaID,
		CountryCode: h.CountryCode,
		CountryName: h.CountryName,
		StateCode:   h.StateCode,
		StateName:   h.StateName,
		CityCode:    h.CityCode,
		CityName:    h.CityName,
		UpdatedAt:   now,
	}

	fullKey := idempotency.Key(callerUID, "rankings.SetRankingRegion", idemKey)
	reqHash := hashBody("set_region|" + h.CityCode)
	saved, _, err := s.repo.SetProfile(ctx, callerUID, fullKey, reqHash, next, now)
	if err != nil {
		if errors.Is(err, ErrKeyReused) {
			return nil, apierr.New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_IDEMPOTENCY_KEY_REUSED, "idempotency key reused with different request")
		}
		if errors.Is(err, ErrGeoCooldownActive) {
			return nil, apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "region can only be changed once every 30 days").
				WithMeta("reason", "geo_cooldown_active")
		}
		return nil, err
	}

	s.InvalidateBoardCache()
	return &ViewerRankView{
		OptedIn:          saved.OptedIn,
		GeoCode:          saved.CityCode,
		RegionLabel:      saved.CityName,
		GeoCooldownUntil: saved.GeoCooldownUntil,
		GraceUntil:       saved.GraceUntil,
	}, nil
}

// ClearRankingRegion withdraws the caller from public regional leaderboards (DPDP withdrawal; never flag-blocked).
func (s *Service) ClearRankingRegion(ctx context.Context, callerUID, idemKey string) (*ViewerRankView, error) {
	if !idempotency.KeyFormatValid(idemKey) {
		return nil, apierr.New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, "invalid idempotency key").
			WithMeta("field", "idempotency_key")
	}
	prev, err := s.repo.GetProfile(ctx, callerUID)
	if err != nil {
		return nil, err
	}
	now := s.now().UTC()
	fullKey := idempotency.Key(callerUID, "rankings.ClearRankingRegion", idemKey)
	reqHash := hashBody("clear_region")
	if _, err := s.repo.ClearProfile(ctx, callerUID, fullKey, reqHash, now); err != nil {
		if errors.Is(err, ErrKeyReused) {
			return nil, apierr.New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_IDEMPOTENCY_KEY_REUSED, "idempotency key reused with different request")
		}
		return nil, err
	}
	// Reads already hide a withdrawn creator (withoutWithdrawn); this also removes them from the stored boards and rank
	// docs. Best effort: a failure is logged, never returned, because the withdrawal itself is committed.
	if prev != nil && prev.OptedIn {
		s.removeFromBoards(ctx, callerUID, s.canonicalProfile(*prev))
	}
	s.InvalidateBoardCache()
	out := &ViewerRankView{OptedIn: false}
	if tomb, keep := WithdrawalTombstone(prev, now); keep {
		out.GeoCooldownUntil = tomb.GeoCooldownUntil
	}
	return out, nil
}

// RecordContentSignal records a client-observed video watch completion (+8) or article read dwell (+6).
func (s *Service) RecordContentSignal(ctx context.Context, callerUID, postID string, kind EventKind, idemKey string) (bool, error) {
	if err := Guard(ctx, s.flags, callerUID); err != nil {
		return false, err
	}
	if !idempotency.KeyFormatValid(idemKey) {
		return false, apierr.New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, "invalid idempotency key").
			WithMeta("field", "idempotency_key")
	}
	if !ids.ValidPostID(postID) {
		return false, apierr.New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, "invalid post_id").
			WithMeta("field", "post_id")
	}
	if kind != EventVideoWatch && kind != EventArticleDwell {
		return false, apierr.New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, "invalid signal kind").
			WithMeta("field", "kind")
	}
	if s.postMeta == nil {
		return false, nil
	}
	meta, err := s.postMeta.RankingPostMeta(ctx, callerUID, postID)
	if err != nil || meta == nil {
		return false, apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "post not found")
	}
	if kind == EventVideoWatch && !meta.HasVideo {
		return false, apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "post has no video").WithMeta("reason", "no_video")
	}
	if kind == EventArticleDwell && !meta.HasArticle {
		return false, apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "post has no article").WithMeta("reason", "no_article")
	}

	return s.score(ctx, EngagementInput{
		CreatorUID: meta.AuthorID,
		ActorUID:   callerUID,
		ContentID:  postID,
		Kind:       kind,
		At:         s.now(),
	})
}

// score applies the actor rules, then records the award. recorded is false for anything that does not score.
func (s *Service) score(ctx context.Context, in EngagementInput) (bool, error) {
	params, ok := ScoreDeltaFor(in)
	if !ok {
		return false, nil
	}
	eligible, err := s.eligibleActor(ctx, in.ActorUID, in.At)
	if err != nil || !eligible {
		return false, err
	}
	return s.repo.RecordScoreEvent(ctx, params)
}

// eligibleActor: only an ACTIVE account at least MinActorAccountAge old earns anyone points. Uses the identity
// directory's 60 s cache, which the engagement path has usually just filled for the same actor. With no directory
// wired (unit tests only) every actor is eligible.
func (s *Service) eligibleActor(ctx context.Context, uid string, now time.Time) (bool, error) {
	if s.directory == nil {
		return true, nil
	}
	profs, err := s.directory.GetProfiles(ctx, []string{uid})
	if err != nil {
		return false, err
	}
	p, ok := profs[uid]
	if !ok || p.Status != identity.AccountStatusActive || p.CreatedAt.IsZero() {
		return false, nil
	}
	return now.Sub(p.CreatedAt) >= MinActorAccountAge, nil
}

// RecordEngagement implements ScoreWriter for beacons, engagement, and posts modules.
func (s *Service) RecordEngagement(ctx context.Context, in EngagementInput) error {
	if s == nil || s.repo == nil {
		return nil
	}
	if s.flags != nil && s.flags.GloballyOff(FlagName) {
		return nil
	}
	if in.At.IsZero() {
		in.At = s.now()
	}
	if _, err := s.score(ctx, in); err != nil {
		slog.WarnContext(ctx, "rankings_record_engagement_failed", "kind", string(in.Kind), "err", logger.ScrubErr(err).Error())
		return err
	}
	return nil
}

// RevokeEngagement implements ScoreWriter: an unlike, undone repost or removed bookmark takes its points back.
func (s *Service) RevokeEngagement(ctx context.Context, in RevokeInput) error {
	if s == nil || s.repo == nil {
		return nil
	}

	keys, kinds, ok := RevokeKeysFor(in)
	if !ok {
		return nil
	}
	if _, err := s.repo.RevokeScoreEvent(ctx, keys, kinds); err != nil {
		slog.WarnContext(ctx, "rankings_revoke_engagement_failed", "action", in.Action, "err", err)
		return err
	}
	return nil
}

// RevokeContent implements ScoreWriter: a deleted post takes back every award it carried.
func (s *Service) RevokeContent(ctx context.Context, postID string) error {
	if s == nil || s.repo == nil {
		return nil
	}

	if _, err := s.repo.RevokeContentEvents(ctx, postID); err != nil {
		slog.WarnContext(ctx, "rankings_revoke_content_failed", "err", err)
		return err
	}
	return nil
}

// InvalidateBoardCache drops cached snapshots (called after rollup or local seeding).
func (s *Service) InvalidateBoardCache() {
	s.cacheMu.Lock()
	s.snapCache = cache.New[string, BoardSnapshot](512, s.cacheTTL)
	s.cacheMu.Unlock()
}

// boardLoadTimeout bounds one shared board read (the board and its creators' profiles).
const boardLoadTimeout = 5 * time.Second

// getSnapshotCached returns a board through the instance cache. Concurrent callers share one read, which is cut off from the
// caller that started it: one who leaves must not fail the others.
func (s *Service) getSnapshotCached(ctx context.Context, boardKey string) (BoardSnapshot, error) {
	key := pinned(ctx).generation + "/" + boardKey
	result := s.boardLoads.DoChan(key, func() (any, error) {
		load, cancel := context.WithTimeout(context.WithoutCancel(ctx), boardLoadTimeout)
		defer cancel()
		return s.loadBoard(load, boardKey, key)
	})
	select {
	case <-ctx.Done():
		return BoardSnapshot{}, ctx.Err()
	case r := <-result:
		if r.Err != nil {
			return BoardSnapshot{}, r.Err
		}
		return r.Val.(BoardSnapshot), nil
	}
}

func (s *Service) loadBoard(ctx context.Context, boardKey, key string) (BoardSnapshot, error) {
	s.cacheMu.RLock()
	c := s.snapCache
	s.cacheMu.RUnlock()
	if c != nil {
		if snap, ok := c.Get(key); ok {
			return snap, nil
		}
	}
	snap, err := s.repo.GetSnapshot(ctx, boardKey)
	if err != nil {
		return BoardSnapshot{}, err
	}
	if snap == nil {
		empty := BoardSnapshot{BoardKey: boardKey}
		if c != nil {
			c.Set(key, empty)
		}
		return empty, nil
	}
	filtered, err := s.withoutWithdrawn(ctx, *snap)
	if err != nil {
		return BoardSnapshot{}, err
	}
	if c != nil {
		c.Set(key, filtered)
	}
	return filtered, nil
}

// withoutWithdrawn drops snapshot entries whose creator is no longer opted in, or no longer in the board's region,
// so a withdrawal or a move takes effect on public boards within one cache TTL instead of at the next rollup.
// It fails closed: if the profiles cannot be read, the board is not served.
func (s *Service) withoutWithdrawn(ctx context.Context, snap BoardSnapshot) (BoardSnapshot, error) {
	if len(snap.Entries) == 0 {
		return snap, nil
	}
	uids := make([]string, 0, len(snap.Entries))
	for _, e := range snap.Entries {
		uids = append(uids, e.UID)
	}
	profs, err := s.repo.GetProfiles(ctx, uids)
	if err != nil {
		return BoardSnapshot{}, err
	}
	kept := make([]SnapshotEntry, 0, len(snap.Entries))
	for _, e := range snap.Entries {
		p, ok := profs[e.UID]
		if !ok || !p.OptedIn || e.RegionEpoch != p.RegionEpoch {
			continue
		}
		p = s.canonicalProfile(p)
		if snap.Scope != "" && !strings.EqualFold(p.GeoCodeFor(snap.Scope), snap.GeoCode) {
			continue
		}
		kept = append(kept, e)
	}
	snap.Entries = kept
	return snap, nil
}

func (s *Service) batchProfiles(ctx context.Context, uids []string) (map[string]*identity.Profile, error) {
	out := make(map[string]*identity.Profile, len(uids))
	if s.directory == nil || len(uids) == 0 {
		return out, nil
	}
	batch, err := s.directory.GetProfiles(ctx, uids)
	if err != nil {
		return nil, err
	}
	for uid, p := range batch {
		cp := p
		out[uid] = &cp
	}
	return out, nil
}

func hashBody(s string) string {
	sum := sha256.Sum256([]byte(s))
	return hex.EncodeToString(sum[:])
}

// canonicalProfile re-derives a profile's Country / State / City codes and labels from the catalogue: from the picked
// AreaID when present, else from the stored city code. A retired id follows its successor. When the catalogue cannot
// resolve either (an id removed outright, which ids.lock forbids), the stored values are kept.
func (s *Service) canonicalProfile(p RankingProfile) RankingProfile {
	if s.geo == nil {
		return p
	}
	src := p.AreaID
	if src == "" {
		src = p.CityCode
	}
	if src == "" {
		return p
	}
	h, err := s.geo.ResolveArea(src)
	if err != nil {
		return p
	}
	p.CountryCode, p.CountryName = h.CountryCode, h.CountryName
	p.StateCode, p.StateName = h.StateCode, h.StateName
	p.CityCode, p.CityName = h.CityCode, h.CityName
	return p
}

func (s *Service) canonicalProfilePtr(p *RankingProfile) *RankingProfile {
	if p == nil {
		return nil
	}
	c := s.canonicalProfile(*p)
	return &c
}

// boardRemovals is how many boards removeFromBoards rewrites at a time.
const boardRemovals = 8

// removeFromBoards transactionally drops uid from every stored board of its region (4 scopes x 2 windows x 5
// categories, at most 40 boards) and deletes its rank docs.
func (s *Service) removeFromBoards(ctx context.Context, uid string, p RankingProfile) {
	if meta, err := s.repo.GetRollupMeta(ctx); err == nil {
		ctx = withEdition(ctx, meta, nil)
	}
	var g errgroup.Group // the caller waits for this, so the boards (one document each) go a few at a time
	g.SetLimit(boardRemovals)
	for _, scope := range allScopes {
		geo := p.GeoCodeFor(scope)
		if geo == "" {
			continue
		}
		for _, win := range allWindows {
			for _, cat := range allCategories {
				g.Go(func() error {
					key := BoardKey(scope, geo, win, cat)
					if err := s.repo.RemoveFromSnapshot(ctx, key, uid); err != nil {
						slog.WarnContext(ctx, "rankings_withdraw_board_write_failed", "board", key, "err", err)
					}
					return nil
				})
			}
		}
	}
	_ = g.Wait()
	if err := s.repo.DeleteUserRanks(ctx, uid); err != nil {
		slog.WarnContext(ctx, "rankings_withdraw_user_ranks_failed", "err", err)
	}
}

// hiddenByBlock is BlockFilter.HiddenByBlock, or nobody hidden when no filter is wired. Fails closed on error.
func (s *Service) hiddenByBlock(ctx context.Context, viewerUID string, uids []string) (map[string]bool, error) {
	if s.blocks == nil || len(uids) == 0 {
		return nil, nil
	}
	hidden, err := s.blocks.HiddenByBlock(ctx, viewerUID, uids)
	if err != nil {
		return nil, fmt.Errorf("rankings: block filter: %w", err)
	}
	return hidden, nil
}

// Plan previews are optional. Fail closed if freshness cannot be established.
func (s *Service) livePlans(ctx context.Context, uids []string) map[string]*ActivePlanInfo {
	if s.activePlans == nil || len(uids) == 0 {
		return nil
	}
	plans, err := s.activePlans.PublicPlans(ctx, uids, s.now())
	if err != nil {
		slog.WarnContext(ctx, "rankings_plan_previews_unavailable", "count", len(uids))
		return nil
	}
	return plans
}

// A move invalidates the previous region's ranks even on shared country and global boards.
func (s *Service) currentRanks(ctx context.Context, uid string, profile *RankingProfile) (map[string]UserRankDoc, bool, error) {
	if profile == nil || !profile.OptedIn {
		return nil, false, nil
	}
	rows, ready, err := s.repo.GetUserRanks(ctx, uid)
	if err != nil {
		return nil, false, err
	}
	for _, row := range rows {
		if row.RegionEpoch != profile.RegionEpoch {
			return nil, false, nil
		}
	}
	return rows, ready, nil
}
