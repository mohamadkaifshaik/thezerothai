package rankings

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"log/slog"
	"math"
	"sort"
	"time"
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

// MinCreatorsPerBoard: a board is published only when at least this many creators of the region have points on it.
const MinCreatorsPerBoard = 3

// MaxEntriesPerBoard bounds a board when creators tie at the Top-10 cutoff: everyone ranked 10th is shown, up to here.
const MaxEntriesPerBoard = TopN + 5

// rollupLeaseName / rollupLeaseTTL: one rollup at a time (a scheduler retry never overlaps a slow run).
const (
	rollupLeaseName = "rollupLock"
	rollupLeaseTTL  = 10 * time.Minute
)

// RollupResult summarizes a leaderboard materialization run.
type RollupResult struct {
	OptedInCreators  int
	BoardsWritten    int
	BoardsSkipped    int // unchanged since the last run (content hash)
	BoardsEmptied    int // boards that lost every creator
	UserRanksWritten int // rank entries (one document per creator holds all of them)
	LeaseHeld        bool
}

// rollupCandidate is one creator's standing on one board.
type rollupCandidate struct {
	uid        string
	score      int64
	breakdown  ScoreBreakdown
	lastScored time.Time
}

// rankCandidates orders a board and gives competition ranks (1, 2, 2, 4). Ties on the board's score share a rank;
// display order inside a tie is the higher overall total, then whoever reached their points first, then uid.
func rankCandidates(cands []rollupCandidate) []int32 {
	sort.SliceStable(cands, func(i, j int) bool {
		a, b := cands[i], cands[j]
		if a.score != b.score {
			return a.score > b.score
		}
		if a.breakdown.TotalPoints != b.breakdown.TotalPoints {
			return a.breakdown.TotalPoints > b.breakdown.TotalPoints
		}
		if !a.lastScored.Equal(b.lastScored) {
			if a.lastScored.IsZero() || b.lastScored.IsZero() {
				return !a.lastScored.IsZero()
			}
			return a.lastScored.Before(b.lastScored)
		}
		return a.uid < b.uid
	})
	ranks := make([]int32, len(cands))
	for i := range cands {
		if i > 0 && cands[i].score == cands[i-1].score {
			ranks[i] = ranks[i-1]
		} else {
			ranks[i] = clampInt32(i + 1)
		}
	}
	return ranks
}

// clampInt32 converts a count to int32, saturating (a board never holds anywhere near 2^31 creators).
func clampInt32(n int) int32 {
	if n > math.MaxInt32 {
		return math.MaxInt32
	}
	if n < 0 {
		return 0
	}
	return int32(n)
}

// snapshotHash covers a board's content (not UpdatedAt or the hash itself).
func snapshotHash(s BoardSnapshot) string {
	s.UpdatedAt, s.ContentHash = time.Time{}, ""
	b, _ := json.Marshal(s)
	sum := sha256.Sum256(b)
	return hex.EncodeToString(sum[:])
}

// RunRollup aggregates rolling 7-day (WEEK) and 30-day (MONTH) scores of opted-in creators and materializes the
// City, State and Country boards plus one rank document per creator. Idempotent: a re-run recomputes the same
// boards, skips the unchanged ones, and the lease keeps two runs from interleaving.
func (s *Service) RunRollup(ctx context.Context) (RollupResult, error) {
	now := s.now().UTC()
	holder := fmt.Sprintf("rollup-%d", now.UnixNano())
	got, err := s.repo.AcquireLease(ctx, rollupLeaseName, holder, now, rollupLeaseTTL)
	if err != nil {
		return RollupResult{}, err
	}
	if !got {
		slog.InfoContext(ctx, "rankings_rollup_skipped_lease_held")
		return RollupResult{LeaseHeld: true}, nil
	}
	defer func() {
		if err := s.repo.ReleaseLease(context.WithoutCancel(ctx), rollupLeaseName, holder); err != nil {
			slog.WarnContext(ctx, "rankings_rollup_release_failed", "err", err)
		}
	}()

	meta, err := s.repo.GetRollupMeta(ctx)
	if err != nil {
		return RollupResult{}, err
	}
	if meta == nil {
		meta = &RollupMeta{}
	}

	profiles, err := s.repo.ListOptedInProfiles(ctx)
	if err != nil {
		return RollupResult{}, err
	}
	// A moderator's leaderboard disqualification removes the creator from every board of this run. A failed read
	// fails the run (the previous boards stay up) rather than publishing a disqualified creator.
	var disqualified map[string]struct{}
	if s.disqualified != nil {
		if disqualified, err = s.disqualified.LeaderboardDisqualified(ctx, now); err != nil {
			return RollupResult{}, err
		}
	}
	profByUID := make(map[string]RankingProfile, len(profiles))
	for _, p := range profiles {
		p = s.canonicalProfile(p)
		if _, out := disqualified[p.UID]; out {
			continue
		}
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
	var dailyRows []DailyScore
	if len(profByUID) > 0 {
		if dailyRows, err = s.repo.ListDailyScoresInDays(ctx, monthDays); err != nil {
			return RollupResult{}, err
		}
	}

	type standing struct {
		b    ScoreBreakdown
		last time.Time
	}
	weekByUID := make(map[string]standing, len(profByUID))
	monthByUID := make(map[string]standing, len(profByUID))
	for _, row := range dailyRows {
		p, ok := profByUID[row.UID]
		if !ok || !p.CountsInRegion(row.Day) || row.Breakdown.TotalPoints <= 0 {
			continue
		}
		add := func(m map[string]standing) {
			st := m[row.UID]
			st.b.Add(row.Breakdown)
			if row.UpdatedAt.After(st.last) {
				st.last = row.UpdatedAt
			}
			m[row.UID] = st
		}
		add(monthByUID)
		if weekSet[row.Day] {
			add(weekByUID)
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

	res := RollupResult{OptedInCreators: len(profByUID)}
	var userRanks []UserRankDoc
	published := make(map[string]bool)

	// putBoard writes snap unless the stored board already has the same content. A board that would be empty and
	// has never been stored is not created.
	putBoard := func(snap BoardSnapshot, prev *BoardSnapshot) error {
		snap.ContentHash = snapshotHash(snap)
		if prev == nil && len(snap.Entries) == 0 {
			return nil
		}
		if prev != nil && prev.ContentHash == snap.ContentHash {
			res.BoardsSkipped++
			return nil
		}
		if err := s.repo.PutSnapshot(ctx, snap); err != nil {
			return err
		}
		res.BoardsWritten++
		return nil
	}

	for _, win := range allWindows {
		scores := monthByUID
		if win == WindowWeek {
			scores = weekByUID
		}
		for _, scope := range allScopes {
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
			geos := make([]string, 0, len(byGeo))
			for g := range byGeo {
				geos = append(geos, g)
			}
			sort.Strings(geos)

			for _, geoCode := range geos {
				members := byGeo[geoCode]
				for _, cat := range allCategories {
					cands := make([]rollupCandidate, 0, len(members))
					for _, m := range members {
						st := scores[m.UID]
						if pts := st.b.CategoryScore(cat); pts > 0 {
							cands = append(cands, rollupCandidate{uid: m.UID, score: pts, breakdown: st.b, lastScored: st.last})
						}
					}
					ranks := rankCandidates(cands)
					boardKey := BoardKey(scope, geoCode, win, cat)
					prev, err := s.repo.GetSnapshot(ctx, boardKey)
					if err != nil {
						return res, err
					}
					prevRanks := make(map[string]int32, TopN)
					if prev != nil {
						for _, e := range prev.Entries {
							prevRanks[e.UID] = e.Rank
						}
					}

					snap := BoardSnapshot{
						BoardKey: boardKey, Scope: scope, GeoCode: geoCode, RegionLabel: geoLabels[geoCode],
						Window: win, Category: cat, ScoredCreators: clampInt32(len(cands)), UpdatedAt: now,
					}
					publish := len(cands) >= s.minCreators
					if publish {
						for i, c := range cands {
							if ranks[i] > TopN || len(snap.Entries) >= MaxEntriesPerBoard {
								break
							}
							entry := SnapshotEntry{
								Rank: ranks[i], PreviousRank: prevRanks[c.uid], UID: c.uid,
								PrimaryStrength: PrimaryStrength(c.breakdown), TotalPoints: c.score, Breakdown: c.breakdown,
							}
							if plan := getPlan(c.uid); plan != nil {
								entry.ActiveBeaconID = plan.BeaconID
								entry.ActivePlanTitle = plan.Title
								entry.ActivePlanVenue = plan.Venue
								entry.ActivePlanStart = plan.StartAt.UTC()
							}
							snap.Entries = append(snap.Entries, entry)
							snap.CutoffScore = c.score
						}
					}
					if err := putBoard(snap, prev); err != nil {
						return res, err
					}
					if len(snap.Entries) > 0 {
						published[boardKey] = true
					}
					for i, c := range cands {
						// On a board that is not shown a creator gets their points and no rank (rank 0).
						rank, toTop := int32(0), int64(0)
						if publish {
							rank = ranks[i]
							if rank > TopN && snap.CutoffScore >= c.score {
								toTop = snap.CutoffScore - c.score + 1
							}
						}
						userRanks = append(userRanks, UserRankDoc{
							UID: c.uid, BoardKey: boardKey, Scope: scope, GeoCode: geoCode, Window: win, Category: cat,
							Rank: rank, TotalPoints: c.score, PointsToTop: toTop, Breakdown: c.breakdown,
							UpdatedAt: now, ExpireAt: now.Add(UserRankTTL),
						})
					}
				}
			}
		}
	}

	// Boards published last time that have no creators left (everyone withdrew or moved) are emptied.
	for _, key := range meta.Boards {
		if published[key] {
			continue
		}
		prev, err := s.repo.GetSnapshot(ctx, key)
		if err != nil {
			return res, err
		}
		if prev == nil || len(prev.Entries) == 0 {
			continue
		}
		empty := *prev
		empty.Entries, empty.CutoffScore, empty.ScoredCreators, empty.UpdatedAt = nil, 0, 0, now
		empty.ContentHash = snapshotHash(empty)
		if err := s.repo.PutSnapshot(ctx, empty); err != nil {
			return res, err
		}
		res.BoardsEmptied++
	}

	// Every opted-in creator gets a rank document, even with no points, so a read never falls back to summing days.
	for uid := range profByUID {
		userRanks = append(userRanks, UserRankDoc{UID: uid, UpdatedAt: now, ExpireAt: now.Add(UserRankTTL)})
	}
	if err := s.repo.PutUserRanks(ctx, userRanks); err != nil {
		return res, err
	}
	res.UserRanksWritten = len(userRanks) - len(profByUID)

	keys := make([]string, 0, len(published))
	for k := range published {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	if err := s.repo.PutRollupMeta(ctx, RollupMeta{
		Boards: keys, LastSuccessAt: now, Creators: res.OptedInCreators,
		BoardsWritten: res.BoardsWritten, BoardsSkipped: res.BoardsSkipped,
	}); err != nil {
		return res, err
	}
	s.InvalidateBoardCache()
	// rankings_rollup_success is the log-based metric the 26 h alert watches (infra/terraform).
	slog.InfoContext(ctx, "rankings_rollup_success",
		"creators", res.OptedInCreators,
		"boards_written", res.BoardsWritten,
		"boards_skipped", res.BoardsSkipped,
		"boards_emptied", res.BoardsEmptied,
		"user_ranks", res.UserRanksWritten,
	)
	return res, nil
}

// rollupSlotOffset: the daily rollup is due once per day, from 02:30 IST (after the IST day has closed).
const rollupSlotOffset = 2*time.Hour + 30*time.Minute

// rollupTickLag: the hourly tick lands at :37 IST, and the run itself takes seconds.
const rollupTickLag = 15 * time.Minute

// NextRollupAt is when the boards are next expected to change: the next 02:30 IST, plus the tick's lag.
func NextRollupAt(now time.Time) time.Time {
	ist := now.In(istLocation)
	slot := time.Date(ist.Year(), ist.Month(), ist.Day(), 2, 30, 0, 0, istLocation)
	if !slot.Add(rollupTickLag).After(ist) {
		slot = slot.AddDate(0, 0, 1)
	}
	return slot.Add(rollupTickLag).UTC()
}

func rollupSlotDay(t time.Time) string {
	return t.In(istLocation).Add(-rollupSlotOffset).Format("20060102")
}

// RunRollupIfDue runs the rollup when no run has succeeded since the last 02:30 IST. It rides the hourly
// trends-refresh tick (no Scheduler job of its own: the free tier's 3 jobs per billing account are taken), so
// a failed or timed-out run is retried on the next tick. ran is false when it was not due, the feature is
// globally off, or another run holds the lease.
func (s *Service) RunRollupIfDue(ctx context.Context) (res RollupResult, ran bool, err error) {
	if s == nil || s.repo == nil || (s.flags != nil && s.flags.GloballyOff(FlagName)) {
		return RollupResult{}, false, nil
	}
	meta, err := s.repo.GetRollupMeta(ctx)
	if err != nil {
		return RollupResult{}, false, err
	}
	if meta != nil && !meta.LastSuccessAt.IsZero() && rollupSlotDay(meta.LastSuccessAt) == rollupSlotDay(s.now()) {
		return RollupResult{}, false, nil
	}
	res, err = s.RunRollup(ctx)
	return res, err == nil && !res.LeaseHeld, err
}
