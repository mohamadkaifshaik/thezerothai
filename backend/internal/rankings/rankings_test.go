package rankings

import (
	"context"
	"errors"
	"fmt"
	"sync"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/location"
)

type fakeFlags struct {
	enabled map[string]bool
	off     bool
}

func (f *fakeFlags) Enabled(uid, name string) bool {
	if f.off {
		return false
	}
	if f.enabled == nil {
		return true
	}
	return f.enabled[uid]
}
func (f *fakeFlags) GloballyOff(name string) bool { return f.off }

type fakeDirectory struct {
	identity.Directory
	profiles map[string]identity.Profile
	strict   bool // only the named profiles exist
}

func (f *fakeDirectory) GetProfile(_ context.Context, uid string) (*identity.Profile, error) {
	p, ok := f.profiles[uid]
	if !ok {
		return nil, nil
	}
	return &p, nil
}

func (f *fakeDirectory) GetProfiles(_ context.Context, uids []string) (map[string]identity.Profile, error) {
	out := make(map[string]identity.Profile, len(uids))
	for _, u := range uids {
		if p, ok := f.profiles[u]; ok {
			out[u] = p
		} else if !f.strict {
			// Any user the fixture does not name is an established, active account (an eligible actor).
			out[u] = identity.Profile{UserID: u, Status: identity.AccountStatusActive, CreatedAt: time.Date(2020, 1, 1, 0, 0, 0, 0, time.UTC)}
		}
	}
	return out, nil
}

func (f *fakeDirectory) Forget(...string) {}

type memRepo struct {
	boardMu   sync.Mutex
	profiles  map[string]RankingProfile
	idem      map[string]string
	events    map[string]LedgerEntry
	caps      map[string]int
	pairDays  map[string]map[string]PairDay
	orgPlans  map[string][]string
	daily     map[string]DailyScore
	snapshots map[string]BoardSnapshot
	userRanks map[string]UserRankDoc
	weeks     map[string][]WeekPlace

	snapshotReads     int
	snapshotWrites    int
	profileBatchReads int
	leases            map[string]leaseDoc
	meta              *RollupMeta
	rolledUp          map[string]bool
	userRankReads     int
	dailyReads        int
}

func newMemRepo() *memRepo {
	return &memRepo{
		profiles:  map[string]RankingProfile{},
		idem:      map[string]string{},
		events:    map[string]LedgerEntry{},
		caps:      map[string]int{},
		pairDays:  map[string]map[string]PairDay{},
		orgPlans:  map[string][]string{},
		daily:     map[string]DailyScore{},
		snapshots: map[string]BoardSnapshot{},
		userRanks: map[string]UserRankDoc{},
		weeks:     map[string][]WeekPlace{},
		leases:    map[string]leaseDoc{},
		rolledUp:  map[string]bool{},
	}
}

func (m *memRepo) GetProfile(_ context.Context, uid string) (*RankingProfile, error) {
	p, ok := m.profiles[uid]
	if !ok {
		return nil, nil
	}
	return &p, nil
}

func (m *memRepo) GetProfiles(_ context.Context, uids []string) (map[string]RankingProfile, error) {
	m.profileBatchReads++
	out := make(map[string]RankingProfile, len(uids))
	for _, u := range uids {
		if p, ok := m.profiles[u]; ok {
			out[u] = p
		}
	}
	return out, nil
}

func (m *memRepo) ListOptedInProfiles(_ context.Context) ([]RankingProfile, error) {
	out := make([]RankingProfile, 0, len(m.profiles))
	for _, p := range m.profiles {
		if p.OptedIn {
			out = append(out, p)
		}
	}
	return out, nil
}

func (m *memRepo) SetProfile(_ context.Context, uid, idemKey, reqHash string, next RankingProfile, now time.Time) (RankingProfile, bool, error) {
	if prevHash, ok := m.idem[idemKey]; ok {
		if prevHash != reqHash {
			return RankingProfile{}, false, ErrKeyReused
		}
		return m.profiles[uid], true, nil
	}
	var cur *RankingProfile
	if c, ok := m.profiles[uid]; ok {
		cur = &c
	}
	next, err := ApplyRegionChange(cur, next, now)
	if err != nil {
		return RankingProfile{}, false, err
	}
	m.profiles[uid] = next
	m.idem[idemKey] = reqHash
	return next, false, nil
}

func (m *memRepo) DeleteUserRanks(_ context.Context, uid string) error {
	delete(m.rolledUp, uid)
	for k, d := range m.userRanks {
		if d.UID == uid {
			delete(m.userRanks, k)
		}
	}
	return nil
}

func (m *memRepo) ClearProfile(_ context.Context, uid, idemKey, reqHash string, now time.Time) (bool, error) {
	if prevHash, ok := m.idem[idemKey]; ok {
		if prevHash != reqHash {
			return false, ErrKeyReused
		}
		return true, nil
	}
	var cur *RankingProfile
	if c, ok := m.profiles[uid]; ok {
		cur = &c
	}
	if tomb, keep := WithdrawalTombstone(cur, now); keep {
		m.profiles[uid] = tomb
	} else {
		delete(m.profiles, uid)
	}
	m.idem[idemKey] = reqHash
	return false, nil
}

func (m *memRepo) RecordScoreEvent(_ context.Context, p RecordEventParams) (bool, error) {
	var creator *RankingProfile
	if prof, ok := m.profiles[p.CreatorUID]; ok {
		creator = &prof
	}
	var ledger *LedgerEntry
	if le, ok := m.events[p.EventKey]; ok {
		ledger = &le
	}
	caps := CapState{Daily: m.caps[p.DailyCapKey], Plan: m.caps[p.PlanCapKey], PairDays: m.pairDays[p.PairCapKey], OrgPlans: m.orgPlans[p.OrgCapKey]}
	if !AwardAllowed(p, creator, ledger, caps) {
		return false, nil
	}
	m.events[p.EventKey] = LedgerEntry{At: p.Now, CreatorUID: p.CreatorUID, ActorUID: p.ActorUID, ContentID: p.ContentID, SourceID: p.SourceID, Kind: p.Kind, Day: p.Day, Delta: p.Delta}
	if p.DailyCapKey != "" {
		m.caps[p.DailyCapKey]++
	}
	if p.PlanCapKey != "" {
		m.caps[p.PlanCapKey]++
	}
	if p.PairCapKey != "" {
		m.pairDays[p.PairCapKey] = pairAfter(m.pairDays[p.PairCapKey], p)
	}
	if p.OrgCapKey != "" && !containsStr(m.orgPlans[p.OrgCapKey], p.ContentID) {
		m.orgPlans[p.OrgCapKey] = append(m.orgPlans[p.OrgCapKey], p.ContentID)
	}
	key := fmt.Sprintf("%s_%s", p.CreatorUID, p.Day)
	ds := m.daily[key]
	ds.UID, ds.Day = p.CreatorUID, p.Day
	ds.CountryCode, ds.StateCode, ds.CityCode = creator.CountryCode, creator.StateCode, creator.CityCode
	ds.award(p)
	ds.UpdatedAt = p.Now
	m.daily[key] = ds
	return true, nil
}

func (m *memRepo) revoke(key string) bool {
	le := m.events[key]
	dk := fmt.Sprintf("%s_%s", le.CreatorUID, le.Day)
	if ds, ok := m.daily[dk]; ok {
		ds.revoke(le)
		m.daily[dk] = ds
	}
	le.Revoked = true
	m.events[key] = le
	return true
}

func (m *memRepo) RevokeScoreEvent(_ context.Context, keys []string, kinds []EventKind) (bool, error) {
	for _, k := range keys {
		le, ok := m.events[k]
		if !ok || le.Revoked || !kindIn(le.Kind, kinds) {
			continue
		}
		return m.revoke(k), nil
	}
	return false, nil
}

func (m *memRepo) RevokeContentEvents(_ context.Context, postID string) (int, error) {
	n := 0
	for k, le := range m.events {
		if !le.Revoked && (le.ContentID == postID || le.SourceID == postID) {
			m.revoke(k)
			n++
		}
	}
	return n, nil
}

func (m *memRepo) GetCreatorWindowScore(_ context.Context, uid string, days []string) (ScoreBreakdown, error) {
	m.dailyReads += len(days)
	var total ScoreBreakdown
	for _, d := range days {
		if ds, ok := m.daily[fmt.Sprintf("%s_%s", uid, d)]; ok {
			total.Add(ds.Breakdown)
		}
	}
	return total, nil
}

func (m *memRepo) StreamDailyScoresInDays(_ context.Context, days []string, fn func(DailyScore) error) error {
	set := map[string]bool{}
	for _, d := range days {
		set[d] = true
	}
	for _, ds := range m.daily {
		if set[ds.Day] {
			if err := fn(ds); err != nil {
				return err
			}
		}
	}
	return nil
}

func (m *memRepo) GetSnapshot(_ context.Context, boardKey string) (*BoardSnapshot, error) {
	m.snapshotReads++
	s, ok := m.snapshots[boardKey]
	if !ok {
		return nil, nil
	}
	return &s, nil
}

func (m *memRepo) PutSnapshot(_ context.Context, snap BoardSnapshot) error {
	m.snapshots[snap.BoardKey] = snap
	m.snapshotWrites++
	return nil
}

func (m *memRepo) RemoveFromSnapshot(_ context.Context, boardKey, uid string) error {
	m.boardMu.Lock() // the service removes from several boards at a time
	defer m.boardMu.Unlock()
	s, ok := m.snapshots[boardKey]
	if !ok {
		return nil
	}
	kept := s.Entries[:0:0]
	for _, e := range s.Entries {
		if e.UID != uid {
			kept = append(kept, e)
		}
	}
	if len(kept) == len(s.Entries) {
		return nil
	}
	s.Entries = kept
	s.ContentHash = snapshotHash(s)
	m.snapshots[boardKey] = s
	m.snapshotWrites++
	return nil
}

func (m *memRepo) AcquireLease(_ context.Context, name, holder string, now time.Time, ttl time.Duration) (bool, error) {
	if l, ok := m.leases[name]; ok && l.Holder != holder && l.Until.After(now) {
		return false, nil
	}
	m.leases[name] = leaseDoc{Holder: holder, Until: now.Add(ttl)}
	return true, nil
}

func (m *memRepo) ReleaseLease(_ context.Context, name, holder string) error {
	if l, ok := m.leases[name]; ok && l.Holder == holder {
		delete(m.leases, name)
	}
	return nil
}

func (m *memRepo) GetRollupMeta(context.Context) (*RollupMeta, error) {
	if m.meta == nil {
		return nil, nil
	}
	c := *m.meta
	return &c, nil
}

func (m *memRepo) PutRollupMeta(_ context.Context, meta RollupMeta) error {
	m.meta = &meta
	return nil
}

func (m *memRepo) GetUserRanks(_ context.Context, uid string) (map[string]UserRankDoc, bool, error) {
	m.userRankReads++
	out := map[string]UserRankDoc{}
	for _, d := range m.userRanks {
		if d.UID == uid {
			out[d.BoardKey] = d
		}
	}
	return out, m.rolledUp[uid] || len(out) > 0, nil
}

func (m *memRepo) NoteWeek(_ context.Context, places map[string]WeekPlace, _ time.Time) error {
	for uid, p := range places {
		m.weeks[uid] = withWeek(m.weeks[uid], p)
	}
	return nil
}

func (m *memRepo) GetWeeks(_ context.Context, uid string) ([]WeekPlace, error) {
	return m.weeks[uid], nil
}

func (m *memRepo) PutUserRanks(_ context.Context, docs []UserRankDoc) error {
	// Like the Firestore repo: one whole document per creator, so boards the creator left drop out.
	written := map[string]bool{}
	for _, d := range docs {
		written[d.UID] = true
		m.rolledUp[d.UID] = true
	}
	for k, d := range m.userRanks {
		if written[d.UID] {
			delete(m.userRanks, k)
		}
	}
	for _, d := range docs {
		if d.BoardKey == "" {
			continue
		}
		m.userRanks[fmt.Sprintf("%s_%s", d.UID, d.BoardKey)] = d
	}
	return nil
}

func TestGeoResolver_AllEmbeddedCitiesHaveState(t *testing.T) {
	cat, err := location.DefaultCatalog()
	if err != nil {
		t.Fatalf("DefaultCatalog: %v", err)
	}
	geo := NewGeoResolver(cat)
	areas, _ := cat.Page("", location.MaxAreas)
	for _, a := range areas {
		h, err := geo.ResolveArea(a.ID)
		if err != nil {
			t.Fatalf("ResolveArea(%s): %v", a.ID, err)
		}
		if h.CountryCode != "IN" || h.CityCode == "" || h.StateCode == "" || h.StateCode == "IN-UN" {
			t.Errorf("area %s (%s): unexpected hierarchy %+v", a.ID, a.Name, h)
		}
	}
}

func TestScoreDeltaFor_WeightsAndAntiGaming(t *testing.T) {
	now := time.Date(2026, 12, 6, 10, 0, 0, 0, time.UTC)

	// Self-engagement is rejected.
	if _, ok := ScoreDeltaFor(EngagementInput{CreatorUID: "u1", ActorUID: "u1", ContentID: "p1", Kind: EventPostLike, At: now}); ok {
		t.Fatal("expected self-engagement to be ignored")
	}

	// Plan check-in awards +25 with both daily and per-plan caps.
	p, ok := ScoreDeltaFor(EngagementInput{CreatorUID: "u1", ActorUID: "u2", ContentID: "b1", Kind: EventPlanCheckIn, At: now})
	if !ok || p.Delta.PlansPoints != 25 || p.DailyCapLimit != MaxPlanCheckInsPerAttendeePerDay || p.PlanCapLimit != MaxPlanCheckInsPerBeacon {
		t.Fatalf("unexpected plan check-in delta: %+v", p)
	}

	// Video share and video watch share the same viewer/video dedup key.
	v1, _ := ScoreDeltaFor(EngagementInput{CreatorUID: "u1", ActorUID: "u2", ContentID: "vid1", Kind: EventVideoWatch, At: now})
	v2, _ := ScoreDeltaFor(EngagementInput{CreatorUID: "u1", ActorUID: "u2", ContentID: "vid1", Kind: EventVideoShare, At: now})
	if v1.EventKey != v2.EventKey || v1.Delta.VideosPoints != 8 {
		t.Fatalf("video dedup/weight mismatch: %+v vs %+v", v1, v2)
	}

	// Article dwell & bookmark share viewer/article dedup key (+6).
	a1, _ := ScoreDeltaFor(EngagementInput{CreatorUID: "u1", ActorUID: "u2", ContentID: "art1", Kind: EventArticleDwell, At: now})
	a2, _ := ScoreDeltaFor(EngagementInput{CreatorUID: "u1", ActorUID: "u2", ContentID: "art1", Kind: EventArticleBookmark, At: now})
	if a1.EventKey != a2.EventKey || a1.Delta.ArticlesPoints != 6 {
		t.Fatalf("article dedup/weight mismatch: %+v vs %+v", a1, a2)
	}
}

func TestService_OptInCooldownAndRollup(t *testing.T) {
	cat, err := location.DefaultCatalog()
	if err != nil {
		t.Fatal(err)
	}
	now := time.Date(2026, 12, 6, 10, 0, 0, 0, time.UTC)
	repo := newMemRepo()
	dir := &fakeDirectory{
		profiles: map[string]identity.Profile{
			"u1": {UserID: "u1", Handle: "ananya_r", DisplayName: "Ananya R.", Status: identity.AccountStatusActive, CreatedAt: established},
			"u2": {UserID: "u2", Handle: "suresh_k", DisplayName: "Suresh K.", Status: identity.AccountStatusActive, CreatedAt: established},
			"u3": {UserID: "u3", Handle: "rahul_m", DisplayName: "Rahul M.", Status: identity.AccountStatusActive, CreatedAt: established},
		},
	}
	svc := NewService(Deps{
		Repo:      repo,
		Geo:       NewGeoResolver(cat),
		Directory: dir,
		Flags:     &fakeFlags{},
		Now:       func() time.Time { return now },
		// Two creators: the publish threshold has its own test.
		MinCreatorsPerBoard: 1,
		MinPeopleForRank:    1,
	})

	ctx := context.Background()

	// u3 has not opted in: no region is guessed for them, so the City board has no region.
	lb, err := svc.GetLeaderboard(ctx, "u3", ScopeCity, "", WindowWeek, CategoryAll)
	if err != nil {
		t.Fatalf("GetLeaderboard: %v", err)
	}
	if lb.Viewer.OptedIn || lb.Viewer.GeoCode != "" {
		t.Fatalf("expected no region for a caller who has not opted in, got %+v", lb.Viewer)
	}

	// u1 & u2 opt into Hyderabad.
	if _, err := svc.SetRankingRegion(ctx, "u1", "in.hyd", "idem-key-000000000001"); err != nil {
		t.Fatalf("SetRankingRegion u1: %v", err)
	}
	if _, err := svc.SetRankingRegion(ctx, "u2", "in.hyd", "idem-key-000000000002"); err != nil {
		t.Fatalf("SetRankingRegion u2: %v", err)
	}

	// Geo-hopping to Bengaluru within 30 days (once the 24-hour grace has passed) is rejected.
	opted := now
	now = now.Add(RegionChangeGrace + time.Hour)
	if _, err := svc.SetRankingRegion(ctx, "u1", "in.blr", "idem-key-000000000003"); err == nil {
		t.Fatal("expected 30-day geo-change cooldown error")
	}
	now = opted

	// Record engagement: u1 gets plan check-in (+25), u2 gets video watch (+8) + duplicate video share (0).
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: "u3", ContentID: "b1", Kind: EventPlanCheckIn, At: now})
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u2", ActorUID: "u3", ContentID: "v1", Kind: EventVideoWatch, At: now})
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u2", ActorUID: "u3", ContentID: "v1", Kind: EventVideoShare, At: now})

	res, err := svc.RunRollup(ctx)
	if err != nil {
		t.Fatalf("RunRollup: %v", err)
	}
	if res.BoardsWritten == 0 {
		t.Fatal("expected materialized boards")
	}

	lb, err = svc.GetLeaderboard(ctx, "u2", ScopeCity, "in.hyd", WindowWeek, CategoryAll)
	if err != nil {
		t.Fatalf("GetLeaderboard after rollup: %v", err)
	}
	if len(lb.Entries) != 2 {
		t.Fatalf("expected 2 entries, got %d", len(lb.Entries))
	}
	if lb.Entries[0].UID != "u1" || lb.Entries[0].TotalPoints != 25 || lb.Entries[0].PrimaryStrength != "Plan Host" {
		t.Fatalf("unexpected #1 entry: %+v", lb.Entries[0])
	}
	if lb.Entries[1].UID != "u2" || lb.Entries[1].TotalPoints != 8 || lb.Entries[1].PrimaryStrength != "Video Creator" {
		t.Fatalf("unexpected #2 entry: %+v", lb.Entries[1])
	}
	if !lb.Viewer.OptedIn || lb.Viewer.Rank != 2 || lb.Viewer.TotalPoints != 8 {
		t.Fatalf("unexpected viewer rank: %+v", lb.Viewer)
	}

	// DPDP withdrawal clears opt-in.
	cleared, err := svc.ClearRankingRegion(ctx, "u2", "idem-key-000000000004")
	if err != nil {
		t.Fatalf("ClearRankingRegion: %v", err)
	}
	if cleared.OptedIn {
		t.Fatal("expected opted_in=false after ClearRankingRegion")
	}
	if _, err := repo.GetProfile(ctx, "u2"); err != nil && !errors.Is(err, nil) {
		t.Fatal(err)
	}
}

// established is an account creation time old enough for every test clock (actors must be MinActorAccountAge old).
var established = time.Date(2020, 1, 1, 0, 0, 0, 0, time.UTC)
