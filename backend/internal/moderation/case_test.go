package moderation

import (
	"errors"
	"testing"
	"time"
)

var caseT0 = time.Date(2026, 12, 1, 0, 0, 0, 0, time.UTC)

func TestReporterAgeOfAndWeight(t *testing.T) {
	for _, tc := range []struct {
		created time.Time
		want    ReporterAge
		weight  float64
	}{
		{time.Time{}, ReporterOlder, 1},
		{caseT0.Add(-time.Hour), ReporterUnderDay, 0.2},
		{caseT0.Add(-24 * time.Hour), ReporterUnderWeek, 0.5},
		{caseT0.Add(-7*24*time.Hour + time.Second), ReporterUnderWeek, 0.5},
		{caseT0.Add(-7 * 24 * time.Hour), ReporterOlder, 1},
	} {
		got := ReporterAgeOf(tc.created, caseT0)
		if got != tc.want || got.Weight() != tc.weight {
			t.Errorf("ReporterAgeOf(%v) = %s (%v), want %s (%v)", tc.created, got, got.Weight(), tc.want, tc.weight)
		}
	}
}

func TestCaseID_StablePerTargetAndDistinctFromReportIDs(t *testing.T) {
	a, b := CaseID(TargetPost, "1"), CaseID(TargetPost, "1")
	if a != b || len(a) != 32 {
		t.Fatalf("CaseID not stable: %q %q", a, b)
	}
	if CaseID(TargetAccount, "1") == a {
		t.Fatal("CaseID ignores the target type")
	}
	if ReportID("", TargetPost, "1") == a {
		t.Fatal("CaseID collides with a report id")
	}
}

// Anti-brigading: fresh accounts can raise a case to HIGH at most, never URGENT; one established urgent report pages.
func TestAddReport_SeverityIsTrustWeighted(t *testing.T) {
	var c Case
	for i := 0; i < 100; i++ {
		c.addReport(ReasonViolence, ReporterUnderDay, true, caseT0.Add(time.Duration(i)*time.Second), nil)
	}
	if c.Severity != SeverityHigh {
		t.Fatalf("100 day-old urgent reporters: severity = %s, want HIGH", c.Severity)
	}
	if c.ReporterCount != 100 || c.Weighted < 19.99 || c.Weighted > 20.01 {
		t.Fatalf("counts = %d / %v", c.ReporterCount, c.Weighted)
	}
	c.addReport(ReasonViolence, ReporterOlder, true, caseT0, nil)
	if c.Severity != SeverityUrgent {
		t.Fatalf("an established urgent reporter: severity = %s, want URGENT", c.Severity)
	}

	var spam Case
	for i := 0; i < 24; i++ { // 24 * 0.2 = 4.8 < 5
		spam.addReport(ReasonSpam, ReporterUnderDay, true, caseT0, nil)
	}
	if spam.Severity != SeverityNormal {
		t.Fatalf("4.8 weighted spam reporters: severity = %s, want NORMAL", spam.Severity)
	}
	for i := 0; i < 5; i++ {
		spam.addReport(ReasonSpam, ReporterOlder, true, caseT0, nil)
	}
	if spam.Severity != SeverityHigh {
		t.Fatalf("9.8 weighted reporters: severity = %s, want HIGH", spam.Severity)
	}
}

func TestAddReport_PriorityOrdersSeverityThenVolume(t *testing.T) {
	var normal, high Case
	for i := 0; i < 4; i++ {
		normal.addReport(ReasonSpam, ReporterOlder, true, caseT0, nil)
	}
	high.addReport(ReasonSelfHarm, ReporterUnderDay, true, caseT0, nil)
	if high.Priority <= normal.Priority {
		t.Fatalf("HIGH priority %d <= NORMAL %d", high.Priority, normal.Priority)
	}
	var huge Case
	huge.Weighted = 1e9
	huge.recompute()
	if huge.Priority >= 3_000_000 || huge.Severity != SeverityHigh {
		t.Fatalf("volume overflowed into the next rank: %d %s", huge.Priority, huge.Severity)
	}
}

func TestAddReport_ReopenedReporterIsNotCountedTwice(t *testing.T) {
	var c Case
	c.addReport(ReasonSpam, ReporterOlder, true, caseT0, nil)
	c.addReport(ReasonSpam, ReporterOlder, false, caseT0.Add(time.Hour), nil)
	if c.ReporterCount != 1 || c.Weighted != 1 || c.ReasonCounts[ReasonSpam] != 2 {
		t.Fatalf("case = %+v", c)
	}
	if !c.FirstReportedAt.Equal(caseT0) || !c.LastReportedAt.Equal(caseT0.Add(time.Hour)) {
		t.Fatalf("times = %v %v", c.FirstReportedAt, c.LastReportedAt)
	}
}

func TestAddReport_ReopensAClosedCase(t *testing.T) {
	for _, st := range []CaseState{CaseStateDismissed, CaseStateActioned} {
		c := Case{State: st, Resolution: CaseActionDismiss, RuleCode: "R", ResolvedBy: "m", ResolvedAt: caseT0, LastIdempotencyKey: "k"}
		c.addReport(ReasonSpam, ReporterOlder, true, caseT0, nil)
		if c.State != CaseStatePending || c.Resolution != "" || c.RuleCode != "" || c.ResolvedBy != "" || !c.ResolvedAt.IsZero() || c.LastIdempotencyKey != "" {
			t.Fatalf("%s + report = %+v, want a clean PENDING case", st, c)
		}
	}
	inReview := Case{State: CaseStateInReview, ClaimedBy: "m", ClaimExpiresAt: caseT0.Add(time.Minute)}
	inReview.addReport(ReasonSpam, ReporterOlder, true, caseT0, nil)
	if inReview.State != CaseStateInReview || inReview.ClaimedBy != "m" {
		t.Fatalf("a report must not drop a live claim: %+v", inReview)
	}
}

func TestCaseTransitions(t *testing.T) {
	m1, m2 := StaffActor("m1", RolePlatformModerator), StaffActor("m2", RolePlatformModerator)
	admin := StaffActor("a", RoleAdmin)
	pending := Case{State: CaseStatePending, Version: 3}

	c, err := pending.claim(m1, caseT0)
	if err != nil || c.State != CaseStateInReview || c.ClaimedBy != "m1" || !c.ClaimExpiresAt.Equal(caseT0.Add(ClaimLease)) || c.Version != 4 {
		t.Fatalf("claim = %+v %v", c, err)
	}
	if _, err := c.claim(m2, caseT0.Add(time.Minute)); !errors.Is(err, ErrCaseClaimed) {
		t.Fatalf("second claimant = %v, want ErrCaseClaimed", err)
	}
	if again, err := c.claim(m1, caseT0.Add(time.Minute)); err != nil || again.ClaimedBy != "m1" {
		t.Fatalf("re-claim by the holder = %+v %v (renews the lease)", again, err)
	}
	if stolen, err := c.claim(m2, caseT0.Add(ClaimLease)); err != nil || stolen.ClaimedBy != "m2" {
		t.Fatalf("claim after the lease ran out = %+v %v", stolen, err)
	}

	if _, err := c.release(m2, caseT0.Add(time.Minute)); !errors.Is(err, ErrCaseClaimed) {
		t.Fatalf("release by a non-holder = %v", err)
	}
	if r, err := c.release(admin, caseT0.Add(time.Minute)); err != nil || r.State != CaseStatePending || r.ClaimedBy != "" {
		t.Fatalf("admin release = %+v %v", r, err)
	}
	if _, err := pending.release(m1, caseT0); !errors.Is(err, ErrCaseState) {
		t.Fatalf("release of a PENDING case = %v", err)
	}

	if _, err := c.resolve(m2, CaseActionDismiss, "R", "k", caseT0.Add(time.Minute)); !errors.Is(err, ErrCaseState) {
		t.Fatalf("resolve by a non-holder = %v", err)
	}
	if _, err := c.resolve(m1, CaseActionDismiss, "R", "k", caseT0.Add(ClaimLease)); !errors.Is(err, ErrCaseState) {
		t.Fatalf("resolve after the lease ran out = %v", err)
	}
	if _, err := pending.resolve(m1, CaseActionDismiss, "R", "k", caseT0); !errors.Is(err, ErrCaseState) {
		t.Fatalf("resolve without a claim = %v", err)
	}
	done, err := c.resolve(m1, CaseActionTakedown, "SPAM_LINKS", "key", caseT0.Add(time.Minute))
	if err != nil || done.State != CaseStateActioned || done.Resolution != CaseActionTakedown || done.RuleCode != "SPAM_LINKS" ||
		done.ResolvedBy != "m1" || done.LastIdempotencyKey != "key" || done.ClaimedBy != "" || done.Version != 5 {
		t.Fatalf("resolve = %+v %v", done, err)
	}
	if _, err := done.claim(m1, caseT0.Add(2*time.Minute)); !errors.Is(err, ErrCaseState) {
		t.Fatalf("claim of a closed case = %v", err)
	}
	if d, _ := c.resolve(m1, CaseActionDismiss, "OK", "key2", caseT0.Add(time.Minute)); d.State != CaseStateDismissed {
		t.Fatalf("dismiss -> %s", d.State)
	}
}

func TestCloseByReport(t *testing.T) {
	m := StaffActor("m1", RolePlatformModerator)
	open := Case{State: CaseStateInReview, ClaimedBy: "m2", ClaimExpiresAt: caseT0.Add(time.Minute), Version: 7}
	for res, want := range map[Resolution]struct {
		st CaseState
		a  CaseAction
	}{
		ResolutionNoAction:       {CaseStateDismissed, CaseActionDismiss},
		ResolutionDismissed:      {CaseStateDismissed, CaseActionDismiss},
		ResolutionTakedown:       {CaseStateActioned, CaseActionTakedown},
		ResolutionSuspended:      {CaseStateActioned, ""},
		ResolutionProfileCleared: {CaseStateActioned, ""},
	} {
		c := open.closeByReport(m, res, caseT0)
		if c.State != want.st || c.Resolution != want.a || c.RuleCode != string(res) || c.ClaimedBy != "" || c.Version != 8 || c.ResolvedBy != "m1" {
			t.Errorf("closeByReport(%s) = %+v", res, c)
		}
	}
}

func TestCaseDoc_RoundTripAndExpiry(t *testing.T) {
	c := Case{ID: "x", TargetType: TargetPost, TargetID: "1", State: CaseStatePending, Severity: SeverityHigh, Priority: 2_000_100,
		ReasonCounts: map[Reason]int{ReasonSpam: 2}, FirstReportedAt: caseT0, LastReportedAt: caseT0, Version: 2}
	d := toCaseDoc(c)
	if d.ExpireAt != nil {
		t.Fatal("an open case must not carry expireAt")
	}
	back := d.toCase("x")
	if back.Priority != c.Priority || back.ReasonCounts[ReasonSpam] != 2 || back.Severity != SeverityHigh || back.Version != 2 {
		t.Fatalf("round trip = %+v", back)
	}
	c.State, c.ResolvedAt = CaseStateDismissed, caseT0
	if d := toCaseDoc(c); d.ExpireAt == nil || !d.ExpireAt.Equal(caseT0.Add(Retention)) {
		t.Fatalf("closed case expireAt = %v", d.ExpireAt)
	}
}

func TestReportsPerTxFitsATransaction(t *testing.T) {
	// Each OPEN report is one write (two for a MESSAGE: its evidence child); the case and the audit entry are two more.
	if n := reportsPerTx(TargetPost) + 2; n > 500 {
		t.Fatalf("POST case writes %d > 500", n)
	}
	if n := 2*reportsPerTx(TargetMessage) + 2; n > 500 {
		t.Fatalf("MESSAGE case writes %d > 500", n)
	}
}
