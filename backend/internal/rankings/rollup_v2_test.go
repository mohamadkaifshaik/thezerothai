package rankings

import (
	"context"
	"fmt"
	"testing"
	"time"
)

// BenchmarkRollup measures local aggregation under a dense, all-category
// workload. The emulator tests exercise publication and lease correctness.
func BenchmarkRollup(b *testing.B) {
	for _, n := range []int{1000, 10000} {
		b.Run(fmt.Sprint(n), func(b *testing.B) {
			now := time.Date(2026, 12, 1, 12, 0, 0, 0, time.UTC)
			repo := newMemRepo()
			s := NewService(Deps{Repo: repo, Now: func() time.Time { return now }})
			for i := range n {
				uid := fmt.Sprintf("creator-%06d", i)
				repo.profiles[uid] = optedIn(uid, fmt.Sprintf("city-%02d", i%100), fmt.Sprintf("state-%02d", i%10))
				points := int64(i%31 + 1)
				repo.daily[uid] = DailyScore{UID: uid, Day: ISTDay(now), UpdatedAt: now, Breakdown: ScoreBreakdown{
					PostsPoints: points, ArticlesPoints: points, PlansPoints: points, VideosPoints: points, TotalPoints: 4 * points,
				}}
			}
			b.ReportAllocs()
			b.ResetTimer()
			for b.Loop() {
				res, err := s.RunRollup(b.Context())
				if err != nil || res.UserRanksWritten != n*len(allCategories)*len(allScopes)*len(allWindows) {
					b.Fatalf("rollup %+v: %v", res, err)
				}
			}
		})
	}
}

func TestRankCandidates_CompetitionRanksAndTieOrder(t *testing.T) {
	t0 := time.Date(2026, 12, 1, 0, 0, 0, 0, time.UTC)
	cands := []rollupCandidate{
		{uid: "d", score: 5, breakdown: ScoreBreakdown{TotalPoints: 5}, lastScored: t0},
		{uid: "b", score: 8, breakdown: ScoreBreakdown{TotalPoints: 8}, lastScored: t0.Add(time.Hour)},
		{uid: "a", score: 10, breakdown: ScoreBreakdown{TotalPoints: 10}, lastScored: t0},
		{uid: "c", score: 8, breakdown: ScoreBreakdown{TotalPoints: 8}, lastScored: t0}, // reached 8 first
		{uid: "e", score: 8, breakdown: ScoreBreakdown{TotalPoints: 12}, lastScored: t0.Add(2 * time.Hour)},
		{uid: "f", score: 8, breakdown: ScoreBreakdown{TotalPoints: 8}, lastScored: t0}, // same time as c: uid
	}
	ranks := rankCandidates(cands)
	var order []string
	for _, c := range cands {
		order = append(order, c.uid)
	}
	wantOrder := []string{"a", "e", "c", "f", "b", "d"}
	wantRanks := []int32{1, 2, 2, 2, 2, 6}
	if fmt.Sprint(order) != fmt.Sprint(wantOrder) || fmt.Sprint(ranks) != fmt.Sprint(wantRanks) {
		t.Fatalf("order %v ranks %v, want %v %v", order, ranks, wantOrder, wantRanks)
	}
}

// rollupFixture opts n creators into Hyderabad and gives creator i likes worth points[i].
func rollupFixture(t *testing.T, minCreators int, points []int) (*Service, *memRepo) {
	t.Helper()
	repo := newMemRepo()
	svc := newGuardTestService(t, repo)
	svc.minCreators = minCreators
	ctx := context.Background()
	at := svc.now()
	for i, pts := range points {
		uid := fmt.Sprintf("c%02d", i)
		repo.profiles[uid] = RankingProfile{UID: uid, OptedIn: true, CountryCode: "IN", StateCode: "IN-TG", DistrictCode: "in.hyd", DistrictName: "Hyderabad"}
		for j := 0; j < pts/int(PointsPostLike); j++ {
			if err := svc.RecordEngagement(ctx, EngagementInput{CreatorUID: uid, ActorUID: fmt.Sprintf("fan%d", j), ContentID: fmt.Sprintf("p-%s-%d", uid, j), Kind: EventPostLike, At: at}); err != nil {
				t.Fatal(err)
			}
		}
	}
	return svc, repo
}

func hydWeek(repo *memRepo) BoardSnapshot {
	return repo.snapshots[BoardKey(ScopeDistrict, "in.hyd", WindowWeek, CategoryAll)]
}

func TestRollup_SparseRegionIsNotPublished(t *testing.T) {
	svc, repo := rollupFixture(t, MinCreatorsPerBoard, []int{6, 4})
	ctx := context.Background()
	if _, err := svc.RunRollup(ctx); err != nil {
		t.Fatal(err)
	}
	if _, ok := repo.snapshots[BoardKey(ScopeDistrict, "in.hyd", WindowWeek, CategoryAll)]; ok {
		t.Fatal("a board with 2 scored creators was created")
	}
	for k, d := range repo.userRanks {
		if d.Rank != 0 {
			t.Fatalf("rank %d stored for an unpublished board (%s)", d.Rank, k)
		}
	}
	lb, err := svc.GetLeaderboard(ctx, "c00", ScopeDistrict, "in.hyd", WindowWeek, CategoryAll)
	if err != nil {
		t.Fatal(err)
	}
	if len(lb.Entries) != 0 || lb.Viewer.Rank != 0 || lb.Viewer.TotalPoints != 6 {
		t.Fatalf("sparse board view = %d entries, viewer %+v; want empty board, own points, no rank", len(lb.Entries), lb.Viewer)
	}

	// A third creator with points publishes it.
	repo.profiles["c09"] = RankingProfile{UID: "c09", OptedIn: true, CountryCode: "IN", StateCode: "IN-TG", DistrictCode: "in.hyd"}
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "c09", ActorUID: "fanx", ContentID: "px", Kind: EventPostLike, At: svc.now()})
	if _, err := svc.RunRollup(ctx); err != nil {
		t.Fatal(err)
	}
	if got := hydWeek(repo); len(got.Entries) != 3 || got.ScoredCreators != 3 {
		t.Fatalf("board with 3 creators = %+v", got)
	}
}

func TestRollup_TiesAtTheCutoffAreAllShown(t *testing.T) {
	// 12 creators: 9 with distinct scores, then three tied for 10th.
	pts := []int{40, 38, 36, 34, 32, 30, 28, 26, 24, 10, 10, 10}
	svc, repo := rollupFixture(t, MinCreatorsPerBoard, pts)
	if _, err := svc.RunRollup(context.Background()); err != nil {
		t.Fatal(err)
	}
	b := hydWeek(repo)
	if len(b.Entries) != 12 {
		t.Fatalf("entries = %d, want 12 (three tied at rank 10)", len(b.Entries))
	}
	for _, e := range b.Entries[9:] {
		if e.Rank != 10 {
			t.Fatalf("tied entry %s rank %d, want 10", e.UID, e.Rank)
		}
	}
	if b.CutoffScore != 10 {
		t.Fatalf("cutoff = %d", b.CutoffScore)
	}
}

func TestRollup_UnchangedBoardsAreNotRewritten(t *testing.T) {
	svc, repo := rollupFixture(t, MinCreatorsPerBoard, []int{6, 4, 2})
	ctx := context.Background()
	if _, err := svc.RunRollup(ctx); err != nil {
		t.Fatal(err)
	}
	// The second run records previous ranks (a content change); the third has nothing new.
	if _, err := svc.RunRollup(ctx); err != nil {
		t.Fatal(err)
	}
	before := repo.snapshotWrites
	res, err := svc.RunRollup(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if repo.snapshotWrites != before || res.BoardsWritten != 0 || res.BoardsSkipped == 0 {
		t.Fatalf("third run wrote %d boards (result %+v), want 0", repo.snapshotWrites-before, res)
	}
	if e := hydWeek(repo).Entries[0]; e.PreviousRank != 1 {
		t.Fatalf("previous rank = %d, want 1", e.PreviousRank)
	}
}

func TestRollup_BoardsThatLoseEveryCreatorAreEmptied(t *testing.T) {
	svc, repo := rollupFixture(t, MinCreatorsPerBoard, []int{6, 4, 2})
	ctx := context.Background()
	if _, err := svc.RunRollup(ctx); err != nil {
		t.Fatal(err)
	}
	// Everyone leaves without the withdrawal clean-up (e.g. erased accounts).
	for uid, p := range repo.profiles {
		p.OptedIn = false
		repo.profiles[uid] = p
	}
	res, err := svc.RunRollup(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if got := hydWeek(repo); len(got.Entries) != 0 || res.BoardsEmptied == 0 {
		t.Fatalf("stale board kept %d entries (result %+v)", len(got.Entries), res)
	}
	if len(repo.meta.Boards) != 0 {
		t.Fatalf("meta still lists %v", repo.meta.Boards)
	}
}

func TestRollup_LeaseKeepsRunsApart(t *testing.T) {
	svc, repo := rollupFixture(t, 1, []int{2})
	ctx := context.Background()
	repo.leases[rollupLeaseName] = leaseDoc{Holder: "other", Until: svc.now().Add(time.Minute)}
	res, err := svc.RunRollup(ctx)
	if err != nil || !res.LeaseHeld || repo.snapshotWrites != 0 {
		t.Fatalf("run under another lease = %+v, %v, writes %d", res, err, repo.snapshotWrites)
	}
	// An expired lease is taken over, and released after the run.
	repo.leases[rollupLeaseName] = leaseDoc{Holder: "other", Until: svc.now().Add(-time.Minute)}
	if res, err := svc.RunRollup(ctx); err != nil || res.LeaseHeld || res.BoardsWritten == 0 {
		t.Fatalf("run after expiry = %+v, %v", res, err)
	}
	if _, held := repo.leases[rollupLeaseName]; held {
		t.Fatal("lease not released")
	}
}

func TestRollup_CancelledRunDoesNotPublishOrHoldLease(t *testing.T) {
	s, r := rollupFixture(t, 1, []int{2})
	ctx, cancel := context.WithCancel(t.Context())
	cancel()
	if _, err := s.RunRollup(ctx); err == nil || r.meta != nil || len(r.leases) != 0 || r.snapshotWrites != 0 {
		t.Fatalf("cancelled run err=%v meta=%v leases=%d writes=%d", err, r.meta, len(r.leases), r.snapshotWrites)
	}
}

func TestRollup_RankPagesIncludeZeroScoreCreators(t *testing.T) {
	s, r := rollupFixture(t, 1, []int{2})
	for i := range 500 {
		uid := fmt.Sprintf("empty%03d", i)
		r.profiles[uid] = optedIn(uid, "in.hyd", "IN-TG")
	}
	if _, err := s.RunRollup(t.Context()); err != nil {
		t.Fatal(err)
	}
	if len(r.rolledUp) != 501 || len(r.userRanks) != 16 || !r.rolledUp["empty499"] {
		t.Fatalf("creators=%d ranks=%d", len(r.rolledUp), len(r.userRanks))
	}
}

func TestRollup_OneRankDocumentPerCreator(t *testing.T) {
	svc, repo := rollupFixture(t, 1, []int{6, 4})
	if _, err := svc.RunRollup(context.Background()); err != nil {
		t.Fatal(err)
	}
	grouped := groupUserRanks(func() []UserRankDoc {
		var out []UserRankDoc
		for _, d := range repo.userRanks {
			out = append(out, d)
		}
		return out
	}())
	if len(grouped) != 2 {
		t.Fatalf("rank documents = %d, want one per creator", len(grouped))
	}
	// City, State, Country and Global x week and month for "all" and "posts" (the only pillars with points).
	if n := len(grouped["c00"].Ranks); n != 16 {
		t.Fatalf("c00 ranks = %d, want 16", n)
	}
}

func TestRunRollupIfDue_OncePerDayFrom0230IST(t *testing.T) {
	svc, repo := rollupFixture(t, 1, []int{2})
	ctx := context.Background()
	ist := time.FixedZone("IST", 5*3600+30*60)
	at := func(h, m int, day int) time.Time { return time.Date(2026, 12, day, h, m, 0, 0, ist) }
	clock := at(15, 0, 6)
	svc.now = func() time.Time { return clock }

	run := func(want bool) {
		t.Helper()
		_, ran, err := svc.RunRollupIfDue(ctx)
		if err != nil || ran != want {
			t.Fatalf("at %s ran=%v err=%v, want ran=%v", clock.Format(time.RFC3339), ran, err, want)
		}
	}
	run(true)  // first ever run: due right away
	run(false) // same slot
	clock = at(2, 7, 7)
	run(false) // before 02:30 IST the next day: still the same slot
	clock = at(3, 7, 7)
	run(true) // first tick after 02:30 IST
	clock = at(23, 7, 7)
	run(false)
	if repo.meta == nil || !repo.meta.LastSuccessAt.Equal(at(3, 7, 7).UTC()) {
		t.Fatalf("meta = %+v", repo.meta)
	}
	svc.flags = &fakeFlags{off: true}
	clock = at(3, 7, 8)
	run(false) // globally off
}

func TestGetLeaderboard_ReadsNoDailyDocsAfterARollup(t *testing.T) {
	svc, repo := rollupFixture(t, MinCreatorsPerBoard, []int{6, 4, 2})
	ctx := context.Background()
	// c03 is opted in with no points at all.
	repo.profiles["c03"] = RankingProfile{UID: "c03", OptedIn: true, CountryCode: "IN", StateCode: "IN-TG", DistrictCode: "in.hyd"}
	if _, err := svc.RunRollup(ctx); err != nil {
		t.Fatal(err)
	}
	repo.dailyReads, repo.userRankReads = 0, 0
	for _, uid := range []string{"c00", "c03"} {
		for _, cat := range allCategories {
			lb, err := svc.GetLeaderboard(ctx, uid, ScopeDistrict, "", WindowMonth, cat)
			if err != nil {
				t.Fatal(err)
			}
			if uid == "c03" && (lb.Viewer.Rank != 0 || lb.Viewer.TotalPoints != 0) {
				t.Fatalf("pointless creator view = %+v", lb.Viewer)
			}
		}
	}
	if repo.dailyReads != 0 {
		t.Fatalf("GetLeaderboard read %d daily docs after a rollup, want 0", repo.dailyReads)
	}
	if repo.userRankReads != 2*len(allCategories) {
		t.Fatalf("rank doc reads = %d, want one per request", repo.userRankReads)
	}
	// A creator who opted in after the run sums only the days since: today.
	repo.profiles["c04"] = RankingProfile{UID: "c04", OptedIn: true, CountryCode: "IN", StateCode: "IN-TG", DistrictCode: "in.hyd", RegionSince: ISTDay(svc.now())}
	if _, err := svc.GetLeaderboard(ctx, "c04", ScopeDistrict, "", WindowMonth, CategoryAll); err != nil {
		t.Fatal(err)
	}
	if repo.dailyReads != 1 {
		t.Fatalf("fresh opt-in read %d daily docs, want 1", repo.dailyReads)
	}
}

func TestNextRollupAt(t *testing.T) {
	ist := time.FixedZone("IST", 5*3600+30*60)
	for _, tc := range []struct{ now, want time.Time }{
		{time.Date(2026, 12, 6, 15, 0, 0, 0, ist), time.Date(2026, 12, 7, 2, 45, 0, 0, ist)},
		{time.Date(2026, 12, 7, 1, 0, 0, 0, ist), time.Date(2026, 12, 7, 2, 45, 0, 0, ist)},
		{time.Date(2026, 12, 7, 2, 45, 0, 0, ist), time.Date(2026, 12, 8, 2, 45, 0, 0, ist)},
	} {
		if got := NextRollupAt(tc.now); !got.Equal(tc.want) {
			t.Errorf("NextRollupAt(%s) = %s, want %s", tc.now, got.In(ist), tc.want)
		}
	}
}

func TestGetCreatorBreakdown_MatchesTheBoard(t *testing.T) {
	svc, repo := rollupFixture(t, MinCreatorsPerBoard, []int{6, 4, 2})
	ctx := context.Background()
	if _, err := svc.RunRollup(ctx); err != nil {
		t.Fatal(err)
	}
	// Points earned after the rollup show on the board and the panel together, at the next run.
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "c00", ActorUID: "late", ContentID: "late", Kind: EventPostLike, At: svc.now()})
	repo.dailyReads = 0
	v, err := svc.GetCreatorBreakdown(ctx, "c01", "c00", WindowWeek)
	if err != nil {
		t.Fatal(err)
	}
	if board := hydWeek(repo).Entries[0]; v.Breakdown.TotalPoints != board.TotalPoints || board.TotalPoints != 6 {
		t.Fatalf("panel %d, board %d; want both 6", v.Breakdown.TotalPoints, board.TotalPoints)
	}
	if repo.dailyReads != 0 {
		t.Fatalf("breakdown read %d daily docs", repo.dailyReads)
	}
}
