package rankings

import (
	"context"
	"errors"
	"strings"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// ErrPreviewNotFound is returned when a public ranking board or creator rank is unavailable.
var ErrPreviewNotFound = errors.New("rankings: preview not found")

// PublicLeaderboardEntry is a sanitized leaderboard row for unauthenticated web previews.
// It deliberately omits UID and PublicID.
type PublicLeaderboardEntry struct {
	Rank                 int32
	PreviousRank         int32
	Handle               string
	DisplayName          string
	AvatarURL            string
	Verified             bool
	SubscriptionVerified bool
	PrimaryStrength      string
	TotalPoints          int64
	Breakdown            ScoreBreakdown
	ActivePlan           *ActivePlanInfo
}

// PublicLeaderboard is the sanitized unauthenticated view of a regional Top 10 leaderboard.
type PublicLeaderboard struct {
	Scope       Scope
	GeoCode     string
	RegionLabel string
	Window      Window
	Category    Category
	Entries     []PublicLeaderboardEntry
	UpdatedAt   time.Time
}

// PublicScopeRank is a creator's rank in one geographic tier (district, state, or country).
type PublicScopeRank struct {
	Scope       Scope
	GeoCode     string
	RegionLabel string
	Rank        int32
	TotalPoints int64
}

// PublicCreatorRank is the sanitized unauthenticated view of one opted-in creator's ranking card.
// Resolved by public @handle only; it deliberately omits UID and PublicID.
type PublicCreatorRank struct {
	Handle               string
	DisplayName          string
	AvatarURL            string
	Verified             bool
	SubscriptionVerified bool
	Window               Window
	PrimaryStrength      string
	Breakdown            ScoreBreakdown
	DistrictRank         *PublicScopeRank
	StateRank            *PublicScopeRank
	CountryRank          *PublicScopeRank
	ActivePlan           *ActivePlanInfo
}

// ParseScope validates a URL scope segment.
func ParseScope(raw string) (Scope, bool) {
	switch Scope(strings.ToLower(strings.TrimSpace(raw))) {
	case ScopeDistrict:
		return ScopeDistrict, true
	case ScopeState:
		return ScopeState, true
	case ScopeCountry:
		return ScopeCountry, true
	default:
		return "", false
	}
}

// ParseWindow validates a URL window segment.
func ParseWindow(raw string) (Window, bool) {
	switch Window(strings.ToLower(strings.TrimSpace(raw))) {
	case WindowWeek:
		return WindowWeek, true
	case WindowMonth:
		return WindowMonth, true
	default:
		return "", false
	}
}

// ParseCategory validates a URL category segment.
func ParseCategory(raw string) (Category, bool) {
	switch Category(strings.ToLower(strings.TrimSpace(raw))) {
	case CategoryAll:
		return CategoryAll, true
	case CategoryPlans:
		return CategoryPlans, true
	case CategoryVideos:
		return CategoryVideos, true
	case CategoryArticles:
		return CategoryArticles, true
	case CategoryPosts:
		return CategoryPosts, true
	default:
		return "", false
	}
}

// GetPublicLeaderboard returns a sanitized Top-10 regional leaderboard for unauthenticated web previews.
// Only opted-in, ACTIVE, non-private creators from materialized snapshots are included.
func (s *Service) GetPublicLeaderboard(ctx context.Context, scope Scope, geoCode string, window Window, category Category) (*PublicLeaderboard, error) {
	if err := GuardNotOff(ctx, s.flags, ""); err != nil {
		return nil, ErrPreviewNotFound
	}
	if scope == "" || window == "" || category == "" {
		return nil, ErrPreviewNotFound
	}
	resolvedGeo := strings.TrimSpace(geoCode)
	if resolvedGeo == "" {
		return nil, ErrPreviewNotFound
	}
	regionLabel := ""
	if s.geo != nil {
		lbl, ok := s.geo.LabelFor(scope, resolvedGeo)
		if !ok {
			return nil, ErrPreviewNotFound
		}
		regionLabel = lbl
	} else {
		regionLabel = resolvedGeo
	}

	boardKey := BoardKey(scope, resolvedGeo, window, category)
	snap, err := s.getSnapshotCached(ctx, boardKey)
	if err != nil {
		return nil, err
	}

	uids := make([]string, 0, len(snap.Entries))
	for _, e := range snap.Entries {
		uids = append(uids, e.UID)
	}
	profiles, err := s.batchProfiles(ctx, uids)
	if err != nil {
		return nil, err
	}

	entries := make([]PublicLeaderboardEntry, 0, len(snap.Entries))
	for _, e := range snap.Entries {
		p := profiles[e.UID]
		if p == nil || p.IsPrivate || p.Status != identity.AccountStatusActive {
			continue
		}
		avatarURL := p.AvatarThumbURL
		if avatarURL == "" {
			avatarURL = p.AvatarURL
		}
		var activePlan *ActivePlanInfo
		if e.ActiveBeaconID != "" {
			activePlan = &ActivePlanInfo{
				BeaconID: e.ActiveBeaconID,
				Title:    e.ActivePlanTitle,
				Venue:    e.ActivePlanVenue,
				StartAt:  e.ActivePlanStart,
			}
		}
		entries = append(entries, PublicLeaderboardEntry{
			Rank:                 e.Rank,
			PreviousRank:         e.PreviousRank,
			Handle:               p.Handle,
			DisplayName:          p.DisplayName,
			AvatarURL:            avatarURL,
			Verified:             p.Verified,
			SubscriptionVerified: p.SubscriptionVerified,
			PrimaryStrength:      e.PrimaryStrength,
			TotalPoints:          e.TotalPoints,
			Breakdown:            e.Breakdown,
			ActivePlan:           activePlan,
		})
	}

	updatedAt := snap.UpdatedAt
	if updatedAt.IsZero() {
		updatedAt = s.now().UTC()
	}

	return &PublicLeaderboard{
		Scope:       scope,
		GeoCode:     resolvedGeo,
		RegionLabel: regionLabel,
		Window:      window,
		Category:    category,
		Entries:     entries,
		UpdatedAt:   updatedAt,
	}, nil
}

// GetPublicCreatorRank resolves an opted-in creator by public @handle and returns their sanitized
// regional ranks and score breakdown. Returns ErrPreviewNotFound for unknown, private, inactive,
// or non-opted-in creators (DPDP fail-closed).
func (s *Service) GetPublicCreatorRank(ctx context.Context, handle string, window Window) (*PublicCreatorRank, error) {
	if err := GuardNotOff(ctx, s.flags, ""); err != nil {
		return nil, ErrPreviewNotFound
	}
	if window == "" {
		window = WindowWeek
	}
	cleanHandle := strings.ToLower(strings.TrimPrefix(strings.TrimSpace(handle), "@"))
	if cleanHandle == "" || len(cleanHandle) > 30 || s.directory == nil {
		return nil, ErrPreviewNotFound
	}

	resolved, err := s.directory.ResolveHandles(ctx, []string{cleanHandle})
	if err != nil {
		return nil, err
	}
	uid, ok := resolved[cleanHandle]
	if !ok || uid == "" {
		return nil, ErrPreviewNotFound
	}

	profiles, err := s.batchProfiles(ctx, []string{uid})
	if err != nil {
		return nil, err
	}
	p := profiles[uid]
	if p == nil || p.Status != identity.AccountStatusActive || p.IsPrivate {
		return nil, ErrPreviewNotFound
	}

	// DPDP privacy: creator must have explicitly opted into public regional rankings.
	rp, err := s.repo.GetProfile(ctx, uid)
	if err != nil {
		return nil, err
	}
	if rp == nil || !rp.OptedIn {
		return nil, ErrPreviewNotFound
	}
	rp = s.canonicalProfilePtr(rp)

	days := rp.RegionDays(RollingDays(s.now(), window.Days()))
	breakdown, err := s.repo.GetCreatorWindowScore(ctx, uid, days)
	if err != nil {
		return nil, err
	}

	ranks, _, _ := s.repo.GetUserRanks(ctx, uid) // one read for all three scopes; a failure only drops the ranks
	lookupScope := func(scope Scope, geoCode, label string) *PublicScopeRank {
		if geoCode == "" {
			return nil
		}
		out := &PublicScopeRank{
			Scope:       scope,
			GeoCode:     geoCode,
			RegionLabel: label,
			TotalPoints: breakdown.TotalPoints,
		}
		if ur, ok := ranks[BoardKey(scope, geoCode, window, CategoryAll)]; ok {
			out.Rank = ur.Rank
			if ur.TotalPoints > 0 {
				out.TotalPoints = ur.TotalPoints
			}
		}
		return out
	}

	var activePlan *ActivePlanInfo
	if s.activePlans != nil {
		if plan, err := s.activePlans.NextPublicPlanByOrganiser(ctx, uid, s.now()); err == nil {
			activePlan = plan
		}
	}

	avatarURL := p.AvatarThumbURL
	if avatarURL == "" {
		avatarURL = p.AvatarURL
	}

	return &PublicCreatorRank{
		Handle:               p.Handle,
		DisplayName:          p.DisplayName,
		AvatarURL:            avatarURL,
		Verified:             p.Verified,
		SubscriptionVerified: p.SubscriptionVerified,
		Window:               window,
		PrimaryStrength:      PrimaryStrength(breakdown),
		Breakdown:            breakdown,
		DistrictRank:         lookupScope(ScopeDistrict, rp.DistrictCode, rp.DistrictName),
		StateRank:            lookupScope(ScopeState, rp.StateCode, rp.StateName),
		CountryRank:          lookupScope(ScopeCountry, rp.CountryCode, rp.CountryName),
		ActivePlan:           activePlan,
	}, nil
}
