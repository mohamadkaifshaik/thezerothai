package rankings

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"log/slog"
	"math"
	"sort"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

var (
	allScopes     = []Scope{ScopeCity, ScopeState, ScopeCountry, ScopeGlobal}
	allWindows    = []Window{WindowWeek, WindowMonth}
	allCategories = []Category{
		CategoryAll,
		CategoryPlans,
		CategoryVideos,
		CategoryArticles,
		CategoryPosts,
	}
)

// MinCreatorsPerBoard: a board is published only when at least this many creators of the region have points on it from
// enough people (MinPeopleForRank).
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
	s.UpdatedAt, s.ContentHash, s.Generation = time.Time{}, "", ""
	b, _ := json.Marshal(s)
	sum := sha256.Sum256(b)
	return hex.EncodeToString(sum[:])
}

// RunRollup aggregates rolling 7-day (WEEK) and 30-day (MONTH) scores of opted-in creators and materializes the
// City, State, Country and Global boards plus one rank document per creator.
// BoardsSkipped counts unchanged content. A new edition still stages a complete set of documents.
func (s *Service) RunRollup(ctx context.Context) (RollupResult, error) {
	now := s.now().UTC()
	holder := rand.Text()
	got, err := s.repo.AcquireLease(ctx, rollupLeaseName, holder, now, rollupLeaseTTL)
	if err != nil {
		return RollupResult{}, err
	}
	if !got {
		slog.InfoContext(ctx, "rankings_rollup_skipped_lease_held")
		return RollupResult{LeaseHeld: true}, nil
	}
	defer func() {
		release, cancel := context.WithTimeout(context.WithoutCancel(ctx), 3*time.Second)
		defer cancel()
		if err := s.repo.ReleaseLease(release, rollupLeaseName, holder); err != nil {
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

	var stage *publication
	if fs, ok := s.repo.(*FirestoreRepo); ok {
		prev, err := fs.previousBoards(ctx, meta)
		if err != nil {
			return RollupResult{}, err
		}
		stage = &publication{prev: prev, generation: holder, slot: 1 - meta.Slot, docs: map[string]BoardSnapshot{}}
	}
	ctx = withEdition(ctx, meta, stage)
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
		if p.OptedIn && p.CityCode != "" && p.StateCode != "" && p.CountryCode != "" {
			profByUID[p.UID] = p
		}
	}

	// A removed, suspended or private creator must not contribute to the threshold or displace a visible creator.
	if s.directory != nil {
		ids := make([]string, 0, len(profByUID))
		for uid := range profByUID {
			ids = append(ids, uid)
		}
		sort.Strings(ids)
		for i := 0; i < len(ids); i += 100 {
			part := ids[i:min(i+100, len(ids))]
			live, err := s.batchProfiles(ctx, part)
			if err != nil {
				return RollupResult{}, err
			}
			for _, uid := range part {
				if user := live[uid]; user == nil || user.IsPrivate || user.Status != identity.AccountStatusActive {
					delete(profByUID, uid)
				}
			}
		}
	}
	// Read 30 days of daily score docs once; derive both 7-day and 30-day totals in memory.
	monthDays := RollingDays(now, WindowMonth.Days())
	weekSet := make(map[string]bool, WindowWeek.Days())
	for _, d := range RollingDays(now, WindowWeek.Days()) {
		weekSet[d] = true
	}
	type standing struct {
		b    ScoreBreakdown
		last time.Time
		// people responded; unknown when a day's were not kept, which passes: those days leave the window by themselves.
		people  map[string]struct{}
		unknown bool
	}
	enoughPeople := func(st standing) bool { return st.unknown || len(st.people) >= s.minPeople }
	weekByUID := make(map[string]standing, len(profByUID))
	monthByUID := make(map[string]standing, len(profByUID))
	if len(profByUID) > 0 {
		err = s.repo.StreamDailyScoresInDays(ctx, monthDays, func(row DailyScore) error {
			p, ok := profByUID[row.UID]
			if !ok || p.RegionEpoch != row.RegionEpoch || !p.CountsInRegion(row.Day) || row.Breakdown.TotalPoints <= 0 {
				return nil
			}
			add := func(m map[string]standing) {
				st := m[row.UID]
				st.b.Add(row.Breakdown)
				st.unknown = st.unknown || row.hasUnknownPeople()
				if !enoughPeople(st) {
					if st.people == nil {
						st.people = make(map[string]struct{}, s.minPeople)
					}
					for uid := range row.Tally.People {
						st.people[uid] = struct{}{}
					}
				}
				if row.UpdatedAt.After(st.last) {
					st.last = row.UpdatedAt
				}
				m[row.UID] = st
			}
			add(monthByUID)
			if weekSet[row.Day] {
				add(weekByUID)
			}
			return nil
		})
		if err != nil {
			return RollupResult{}, err
		}
	}

	res := RollupResult{OptedInCreators: len(profByUID)}
	// Keep just the result of each competition. All entrants share the board
	// metadata, and each creator already has one score breakdown per window.
	type placement struct {
		board *BoardSnapshot
		rank  int32
		toTop int64
		// toNext points reach place next.
		toNext int64
		next   int32
	}
	placements := make(map[string][]placement, len(profByUID))
	published := make(map[string]bool)

	// putBoard writes snap unless the stored board already has the same content. A board that would be empty and
	// has never been stored is not created.
	putBoard := func(snap BoardSnapshot, prev *BoardSnapshot) error {
		snap.ContentHash = snapshotHash(snap)
		if prev == nil && len(snap.Entries) == 0 {
			return nil
		}
		if prev != nil && prev.ContentHash == snap.ContentHash {
			if stage != nil {
				stage.docs[snap.BoardKey] = snap
			}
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
			byGeo := make(map[string][]string)
			geoLabels := make(map[string]string)
			for _, p := range profByUID {
				gc := p.GeoCodeFor(scope)
				if gc == "" {
					continue
				}
				byGeo[gc] = append(byGeo[gc], p.UID)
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
					if err := ctx.Err(); err != nil {
						return res, err
					}
					cands := make([]rollupCandidate, 0, len(members))
					var short []string // creators with points from too few people: no place
					for _, uid := range members {
						st := scores[uid]
						if pts := st.b.CategoryScore(cat); pts > 0 {
							if !enoughPeople(st) {
								short = append(short, uid)
								continue
							}
							cands = append(cands, rollupCandidate{uid: uid, score: pts, breakdown: st.b, lastScored: st.last})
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
							if e.RegionEpoch == profByUID[e.UID].RegionEpoch {
								prevRanks[e.UID] = e.Rank
							}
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
								RegionEpoch: profByUID[c.uid].RegionEpoch, Rank: ranks[i], PreviousRank: prevRanks[c.uid], UID: c.uid,
								PrimaryStrength: PrimaryStrength(c.breakdown), TotalPoints: c.score, Breakdown: c.breakdown,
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
					above := 0 // the last candidate with more points than the current one
					for i, c := range cands {
						if i > 0 && cands[i-1].score > c.score {
							above = i - 1
						}
						// On a board that is not shown a creator gets their points and no rank (rank 0).
						rank, toTop := int32(0), int64(0)
						if publish {
							rank = ranks[i]
							if rank > TopN && snap.CutoffScore >= c.score {
								toTop = snap.CutoffScore - c.score + 1
							}
						}
						place := placement{board: &snap, rank: rank, toTop: toTop}
						if rank > 1 {
							place.toNext, place.next = cands[above].score-c.score, ranks[above]
						}
						placements[c.uid] = append(placements[c.uid], place)
						res.UserRanksWritten++
					}
					for _, uid := range short {
						placements[uid] = append(placements[uid], placement{board: &snap})
						res.UserRanksWritten++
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

	// Expand one bounded page at a time, keeping each creator's ranks together.
	// An empty document prevents a zero-score creator from falling back to daily reads.
	ids := make([]string, 0, len(profByUID))
	for uid := range profByUID {
		ids = append(ids, uid)
	}
	sort.Strings(ids)
	const page = 375
	docs := make([]UserRankDoc, 0, min(page, len(ids))*len(allWindows)*len(allScopes)*len(allCategories))
	// With zero creators PutUserRanks still stages emptied boards.
	for start := 0; ; start += page {
		if err := ctx.Err(); err != nil {
			return res, err
		}
		end := min(start+page, len(ids))
		docs = docs[:0]
		for _, uid := range ids[start:end] {
			if len(placements[uid]) == 0 {
				docs = append(docs, UserRankDoc{UID: uid, UpdatedAt: now, ExpireAt: now.Add(UserRankTTL)})
			}
			for _, place := range placements[uid] {
				board := place.board
				score := monthByUID[uid].b
				if board.Window == WindowWeek {
					score = weekByUID[uid].b
				}
				docs = append(docs, UserRankDoc{
					RegionEpoch: profByUID[uid].RegionEpoch, UID: uid, BoardKey: board.BoardKey, Scope: board.Scope,
					GeoCode: board.GeoCode, Window: board.Window, Category: board.Category, Rank: place.rank,
					TotalPoints: score.CategoryScore(board.Category), PointsToTop: place.toTop, Breakdown: score,
					PointsToNext: place.toNext, NextRank: place.next,
					UpdatedAt: now, ExpireAt: now.Add(UserRankTTL),
				})
			}
		}
		if err := s.repo.PutUserRanks(ctx, docs); err != nil {
			return res, err
		}
		if end == len(ids) {
			break
		}
	}

	// The first run of a week notes everyone's place in their city on the week's board.
	week := weekOf(now)
	if meta.Week != week {
		places := make(map[string]WeekPlace, len(ids))
		for uid, ps := range placements {
			for _, p := range ps {
				if p.board.Scope == ScopeCity && p.board.Window == WindowWeek && p.board.Category == CategoryAll && p.rank > 0 {
					places[uid] = WeekPlace{Week: week, RegionEpoch: profByUID[uid].RegionEpoch, CityCode: p.board.GeoCode, Rank: p.rank}
				}
			}
		}
		if err := s.repo.NoteWeek(ctx, places, now); err != nil {
			return res, err
		}
	}

	keys := make([]string, 0, len(published))
	for k := range published {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	if err := s.repo.PutRollupMeta(ctx, RollupMeta{
		Boards: keys, LastSuccessAt: now, Creators: res.OptedInCreators,
		BoardsWritten: res.BoardsWritten, BoardsSkipped: res.BoardsSkipped, Week: week,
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
