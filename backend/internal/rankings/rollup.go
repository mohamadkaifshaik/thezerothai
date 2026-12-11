package rankings

import (
	"context"
	"log/slog"
	"sort"
)

var (
	allScopes     = []Scope{ScopeDistrict, ScopeState, ScopeCountry}
	allWindows    = []Window{WindowWeek, WindowMonth}
	allCategories = []Category{
		CategoryAll,
		CategoryPlans,
		CategoryVideos,
		CategoryArticles,
		CategoryPosts,
	}
)

// RollupResult summarizes a leaderboard materialization run.
type RollupResult struct {
	OptedInCreators  int
	BoardsWritten    int
	UserRanksWritten int
}

// RunRollup aggregates rolling 7-day (WEEK) and 30-day (MONTH) daily scores for all opted-in creators
// and writes materialized Top-10 BoardSnapshots and UserRankDocs across District, State, and Country boards.
func (s *Service) RunRollup(ctx context.Context) (RollupResult, error) {
	now := s.now().UTC()
	profiles, err := s.repo.ListOptedInProfiles(ctx)
	if err != nil {
		return RollupResult{}, err
	}
	if len(profiles) == 0 {
		return RollupResult{}, nil
	}

	profByUID := make(map[string]RankingProfile, len(profiles))
	for _, p := range profiles {
		p = s.canonicalProfile(p)
		if p.OptedIn && p.DistrictCode != "" && p.StateCode != "" && p.CountryCode != "" {
			profByUID[p.UID] = p
		}
	}

	// Read 30 days of daily score docs once; derive both 7-day and 30-day totals in memory.
	monthDays := RollingDays(now, WindowMonth.Days())
	weekSet := make(map[string]bool, WindowWeek.Days())
	for _, d := range RollingDays(now, WindowWeek.Days()) {
		weekSet[d] = true
	}

	dailyRows, err := s.repo.ListDailyScoresInDays(ctx, monthDays)
	if err != nil {
		return RollupResult{}, err
	}

	weekByUID := make(map[string]ScoreBreakdown, len(profByUID))
	monthByUID := make(map[string]ScoreBreakdown, len(profByUID))
	for _, row := range dailyRows {
		p, ok := profByUID[row.UID]
		if !ok || !p.CountsInRegion(row.Day) {
			continue
		}
		mb := monthByUID[row.UID]
		mb.Add(row.Breakdown)
		monthByUID[row.UID] = mb

		if weekSet[row.Day] {
			wb := weekByUID[row.UID]
			wb.Add(row.Breakdown)
			weekByUID[row.UID] = wb
		}
	}

	// Cache active public plans per Top-10 creator across boards to avoid redundant reads.
	planCache := make(map[string]*ActivePlanInfo)
	getPlan := func(uid string) *ActivePlanInfo {
		if p, ok := planCache[uid]; ok {
			return p
		}
		var plan *ActivePlanInfo
		if s.activePlans != nil {
			if p, err := s.activePlans.NextPublicPlanByOrganiser(ctx, uid, now); err == nil {
				plan = p
			}
		}
		planCache[uid] = plan
		return plan
	}

	type candidate struct {
		uid       string
		score     int64
		breakdown ScoreBreakdown
	}

	res := RollupResult{OptedInCreators: len(profByUID)}
	var userRanksBatch []UserRankDoc

	for _, win := range allWindows {
		scoresMap := monthByUID
		if win == WindowWeek {
			scoresMap = weekByUID
		}

		for _, scope := range allScopes {
			// Group opted-in creators by geoCode for this scope.
			byGeo := make(map[string][]RankingProfile)
			geoLabels := make(map[string]string)
			for _, p := range profByUID {
				gc := p.GeoCodeFor(scope)
				if gc == "" {
					continue
				}
				byGeo[gc] = append(byGeo[gc], p)
				if _, exists := geoLabels[gc]; !exists {
					geoLabels[gc] = p.RegionLabelFor(scope)
				}
			}

			for geoCode, members := range byGeo {
				regionLabel := geoLabels[geoCode]
				for _, cat := range allCategories {
					cands := make([]candidate, 0, len(members))
					for _, m := range members {
						b := scoresMap[m.UID]
						pts := b.CategoryScore(cat)
						cands = append(cands, candidate{uid: m.UID, score: pts, breakdown: b})
					}
					sort.Slice(cands, func(i, j int) bool {
						if cands[i].score != cands[j].score {
							return cands[i].score > cands[j].score
						}
						if cands[i].breakdown.TotalPoints != cands[j].breakdown.TotalPoints {
							return cands[i].breakdown.TotalPoints > cands[j].breakdown.TotalPoints
						}
						return cands[i].uid < cands[j].uid
					})

					boardKey := BoardKey(scope, geoCode, win, cat)
					prevRanks := make(map[string]int32, TopN)
					if prev, err := s.repo.GetSnapshot(ctx, boardKey); err == nil && prev != nil {
						for _, e := range prev.Entries {
							prevRanks[e.UID] = e.Rank
						}
					}

					topCount := min(len(cands), TopN)
					entries := make([]SnapshotEntry, 0, topCount)
					var cutoff int64
					for i := 0; i < topCount; i++ {
						c := cands[i]
						if c.score == 0 {
							break
						}
						entry := SnapshotEntry{
							Rank:            int32(i + 1),
							PreviousRank:    prevRanks[c.uid],
							UID:             c.uid,
							PrimaryStrength: PrimaryStrength(c.breakdown),
							TotalPoints:     c.score,
							Breakdown:       c.breakdown,
						}
						if plan := getPlan(c.uid); plan != nil {
							entry.ActiveBeaconID = plan.BeaconID
							entry.ActivePlanTitle = plan.Title
							entry.ActivePlanVenue = plan.Venue
							entry.ActivePlanStart = plan.StartAt.UTC()
						}
						entries = append(entries, entry)
						cutoff = c.score
					}

					snap := BoardSnapshot{
						BoardKey:    boardKey,
						Scope:       scope,
						GeoCode:     geoCode,
						RegionLabel: regionLabel,
						Window:      win,
						Category:    cat,
						Entries:     entries,
						CutoffScore: cutoff,
						UpdatedAt:   now,
					}
					if err := s.repo.PutSnapshot(ctx, snap); err != nil {
						return res, err
					}
					res.BoardsWritten++

					for i, c := range cands {
						rank := int32(i + 1)
						var pointsToTop int64
						if rank > TopN && cutoff >= c.score {
							pointsToTop = cutoff - c.score + 1
						}
						userRanksBatch = append(userRanksBatch, UserRankDoc{
							UID:         c.uid,
							BoardKey:    boardKey,
							Scope:       scope,
							GeoCode:     geoCode,
							Window:      win,
							Category:    cat,
							Rank:        rank,
							TotalPoints: c.score,
							PointsToTop: pointsToTop,
							Breakdown:   c.breakdown,
							UpdatedAt:   now,
							ExpireAt:    now.Add(UserRankTTL),
						})
					}
				}
			}
		}
	}

	if err := s.repo.PutUserRanks(ctx, userRanksBatch); err != nil {
		return res, err
	}
	res.UserRanksWritten = len(userRanksBatch)
	s.InvalidateBoardCache()
	slog.InfoContext(ctx, "rankings_rollup_done",
		"creators", res.OptedInCreators,
		"boards", res.BoardsWritten,
		"user_ranks", res.UserRanksWritten,
	)
	return res, nil
}
