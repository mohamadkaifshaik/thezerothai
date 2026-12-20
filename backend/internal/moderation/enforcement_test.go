package moderation

import (
	"context"
	"errors"
	"fmt"
	"testing"
	"time"
)

var enfT0 = time.Date(2026, 12, 10, 0, 0, 0, 0, time.UTC)

func TestConsoleKindsAndDurations(t *testing.T) {
	for _, tc := range []struct {
		k    EnforcementKind
		days int
		ok   bool
	}{
		{EnforceWarn, 0, true}, {EnforceWarn, 1, false},
		{EnforceRestrictPosting, 7, true}, {EnforceRestrictPosting, 0, false}, {EnforceRestrictPosting, 90, false},
		{EnforceLeaderboard, 90, true}, {EnforceSuspendTemporary, 30, true}, {EnforceSuspendTemporary, 365, false},
	} {
		if got := ConsoleKind(tc.k) && ValidDuration(tc.k, tc.days); got != tc.ok {
			t.Errorf("%s/%d = %v, want %v", tc.k, tc.days, got, tc.ok)
		}
	}
	if ConsoleKind(EnforceBan) || ConsoleKind("") {
		t.Error("BAN and an empty kind must not be issued from the console")
	}
}

func TestEnforcementActiveAndSummary(t *testing.T) {
	day := 24 * time.Hour
	es := []Enforcement{
		{ID: "w", Kind: EnforceWarn, CreatedAt: enfT0},
		{ID: "p1", Kind: EnforceRestrictPosting, ExpiresAt: enfT0.Add(day)},
		{ID: "p2", Kind: EnforceRestrictPosting, ExpiresAt: enfT0.Add(3 * day)},
		{ID: "m", Kind: EnforceRestrictMessaging, ExpiresAt: enfT0.Add(-time.Second)},
		{ID: "l", Kind: EnforceLeaderboard, ExpiresAt: enfT0.Add(7 * day), LiftedAt: enfT0},
		{ID: "s", Kind: EnforceSuspendTemporary, ExpiresAt: enfT0.Add(day)},
		{ID: "b", Kind: EnforceBan},
	}
	r := summarize(es, enfT0)
	if !r.PostingUntil.Equal(enfT0.Add(3*day)) || !r.MessagingUntil.IsZero() || !r.LeaderboardUntil.IsZero() || !r.SuspendedUntil.Equal(enfT0.Add(day)) {
		t.Fatalf("summary = %+v", r)
	}
	if !r.Posting(enfT0) || r.Messaging(enfT0) || r.Leaderboard(enfT0) || !r.Suspended(enfT0) || r.Suspended(enfT0.Add(day)) {
		t.Fatalf("restriction checks wrong: %+v", r)
	}
	if es[0].Active(enfT0) || !es[6].Active(enfT0) || es[4].Active(enfT0) {
		t.Fatal("Active: a warning restricts nothing, a ban is active, a lifted one is not")
	}
}

func TestAppealAndDecide(t *testing.T) {
	mod := StaffActor("mod-1", RolePlatformModerator)
	other := StaffActor("mod-2", RolePlatformModerator)
	admin := StaffActor("admin", RoleAdmin)
	e := Enforcement{ID: "e", UID: "u", Kind: EnforceRestrictPosting, IssuedBy: "mod-1", ExpiresAt: enfT0.Add(time.Hour), Appeal: AppealNone}

	a, replay, err := e.appeal("please", "key-1", enfT0)
	if err != nil || replay || a.Appeal != AppealPending || a.AppealText != "please" {
		t.Fatalf("appeal = %+v %v %v", a, replay, err)
	}
	if _, replay, err := a.appeal("again", "key-1", enfT0); err != nil || !replay {
		t.Fatalf("same-key retry = %v %v, want a replay", replay, err)
	}
	if _, _, err := a.appeal("again", "key-2", enfT0); !errors.Is(err, ErrAppealState) {
		t.Fatalf("second appeal = %v", err)
	}
	if _, _, err := (Enforcement{LiftedAt: enfT0}).appeal("x", "k", enfT0); !errors.Is(err, ErrAppealState) {
		t.Fatalf("appeal of a lifted enforcement = %v", err)
	}

	if _, _, err := a.decide(mod, AppealOverturn, "", enfT0); !errors.Is(err, ErrOwnDecision) {
		t.Fatalf("issuer deciding = %v", err)
	}
	if d, _, err := a.decide(admin, AppealUphold, "", enfT0); err != nil || d.Appeal != AppealUpheld {
		t.Fatalf("admin may decide their own: %+v %v", d, err)
	}
	d, _, err := a.decide(other, AppealOverturn, "fair", enfT0)
	if err != nil || d.Appeal != AppealOverturned || d.LiftedAt.IsZero() || d.LiftedReason != LiftAppealOverturned || d.DecidedBy != "mod-2" {
		t.Fatalf("overturn = %+v %v", d, err)
	}
	if d.Active(enfT0) {
		t.Fatal("an overturned enforcement still restricts")
	}
	if _, replay, err := d.decide(other, AppealOverturn, "", enfT0); err != nil || !replay {
		t.Fatalf("same decision again = %v %v", replay, err)
	}
	if _, _, err := d.decide(other, AppealUphold, "", enfT0); !errors.Is(err, ErrAppealState) {
		t.Fatalf("contrary decision = %v", err)
	}
	if _, _, err := e.decide(other, AppealUphold, "", enfT0); !errors.Is(err, ErrAppealState) {
		t.Fatalf("decide with no appeal = %v", err)
	}
	ban := Enforcement{Kind: EnforceBan, Appeal: AppealPending, IssuedBy: "x"}
	if _, _, err := ban.decide(other, AppealOverturn, "", enfT0); !errors.Is(err, ErrBanNeedsOperator) {
		t.Fatalf("overturning a ban from the console = %v", err)
	}
	if u, _, err := ban.decide(other, AppealUphold, "", enfT0); err != nil || u.Appeal != AppealUpheld {
		t.Fatalf("upholding a ban = %+v %v", u, err)
	}
}

func TestCaseAppealStates(t *testing.T) {
	closed := Case{State: CaseStateActioned, ResolvedAt: enfT0, LastReportedAt: enfT0.Add(-time.Hour), Version: 4}
	a, moved := closed.appealed()
	if !moved || a.State != CaseStateAppealed || a.Version != 5 {
		t.Fatalf("appealed = %+v %v", a, moved)
	}
	if _, moved := (Case{State: CaseStateInReview}).appealed(); moved {
		t.Fatal("an open case moved to APPEALED")
	}
	// A report while APPEALED keeps it there.
	b := a
	b.addReport(ReasonSpam, ReporterOlder, true, enfT0.Add(time.Hour), nil)
	if b.State != CaseStateAppealed {
		t.Fatalf("report during the appeal moved the case to %s", b.State)
	}
	if r, _ := a.appealDecided(); r.State != CaseStateAppealResolved {
		t.Fatalf("decided with no new reports = %s", r.State)
	}
	if r, _ := b.appealDecided(); r.State != CaseStatePending {
		t.Fatalf("decided after new reports = %s, want PENDING", r.State)
	}
}

func TestEnforcementDocRetention(t *testing.T) {
	warn := toEnforcementDoc(Enforcement{Kind: EnforceWarn, CreatedAt: enfT0, Appeal: AppealNone})
	if warn.ExpireAt == nil || !warn.ExpireAt.Equal(enfT0.Add(EnforcementRetention)) {
		t.Fatalf("warning expireAt = %v", warn.ExpireAt)
	}
	if d := toEnforcementDoc(Enforcement{Kind: EnforceBan, CreatedAt: enfT0}); d.ExpireAt != nil {
		t.Fatal("an active ban must not expire")
	}
	if d := toEnforcementDoc(Enforcement{Kind: EnforceRestrictPosting, ExpiresAt: enfT0, Appeal: AppealPending}); d.ExpireAt != nil {
		t.Fatal("an enforcement under appeal must not expire")
	}
	back := toEnforcementDoc(Enforcement{Kind: EnforceSuspendTemporary, UID: "u", ExpiresAt: enfT0, Appeal: AppealUpheld}).toEnforcement("id")
	if back.Kind != EnforceSuspendTemporary || !back.ExpiresAt.Equal(enfT0) || back.Appeal != AppealUpheld || back.ID != "id" {
		t.Fatalf("round trip = %+v", back)
	}
}

type countingSource struct {
	n   int
	r   Restrictions
	err error
}

func (c *countingSource) Restrictions(context.Context, string) (Restrictions, error) {
	c.n++
	return c.r, c.err
}

func TestRestrictionCache(t *testing.T) {
	now := enfT0
	src := &countingSource{r: Restrictions{PostingUntil: enfT0.Add(time.Hour)}}
	c := NewRestrictionCache(src, func() time.Time { return now })
	for range 3 {
		if r, err := c.Get(context.Background(), "u"); err != nil || !r.Posting(now) {
			t.Fatalf("get = %+v %v", r, err)
		}
	}
	if src.n != 1 {
		t.Fatalf("reads = %d, want 1 within the TTL", src.n)
	}
	now = now.Add(RestrictionTTL)
	_, _ = c.Get(context.Background(), "u")
	if src.n != 2 {
		t.Fatalf("reads = %d, want a re-read after the TTL", src.n)
	}
	src.err = errors.New("down")
	now = now.Add(RestrictionTTL)
	if _, err := c.Get(context.Background(), "u"); err == nil {
		t.Fatal("a failed read must surface")
	}
	src.err = nil
	if _, err := c.Get(context.Background(), "u"); err != nil || src.n != 4 {
		t.Fatalf("an error must not be cached: reads=%d err=%v", src.n, err)
	}
}

type keyedCountingSource struct{ reads map[string]int }

func (k *keyedCountingSource) Restrictions(_ context.Context, uid string) (Restrictions, error) {
	k.reads[uid]++
	return Restrictions{}, nil
}

// TestRestrictionCacheFullEvictsOldestNotAll pins that reaching maxCachedRestrictions evicts the least recently used
// entry rather than dropping the whole cache (which made every cached account reread at once).
func TestRestrictionCacheFullEvictsOldestNotAll(t *testing.T) {
	now := enfT0
	src := &keyedCountingSource{reads: map[string]int{}}
	c := NewRestrictionCache(src, func() time.Time { return now })
	ctx := context.Background()
	uid := func(i int) string { return fmt.Sprintf("u%06d", i) }
	for i := 0; i <= maxCachedRestrictions; i++ { // one past the cap
		_, _ = c.Get(ctx, uid(i))
	}
	for i := 1; i <= maxCachedRestrictions; i++ {
		_, _ = c.Get(ctx, uid(i))
		if src.reads[uid(i)] != 1 {
			t.Fatalf("%s read %d times, want 1: only the oldest entry may be evicted", uid(i), src.reads[uid(i)])
		}
	}
	_, _ = c.Get(ctx, uid(0))
	if src.reads[uid(0)] != 2 {
		t.Fatalf("evicted oldest read %d times, want 2", src.reads[uid(0)])
	}
}
