//go:build integration

package moderation

import (
	"context"
	"errors"
	"fmt"
	"sync"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
)

var caseIT0 = time.Date(2026, 12, 5, 0, 0, 0, 0, time.UTC)

func fileReport(t *testing.T, repo *FirestoreRepo, reporter string, tt TargetType, target string, reason Reason, age ReporterAge, at time.Time) Report {
	t.Helper()
	r := sampleReport(reporter, tt, target, "owner-1", at)
	r.Reason, r.ReporterAge = reason, age
	if _, err := repo.Create(context.Background(), CreateParams{Report: r, QuotaLimit: 1000}); err != nil {
		t.Fatalf("create %s: %v", reporter, err)
	}
	r.CaseID = CaseID(tt, target)
	return r
}

func caseAuditActions(t *testing.T, repo *FirestoreRepo, tt TargetType, id string) []AuditAction {
	t.Helper()
	es, err := repo.ListAudit(context.Background(), tt, id, 50)
	if err != nil {
		t.Fatal(err)
	}
	var out []AuditAction
	for _, e := range es {
		out = append(out, e.Action)
	}
	return out
}

func countAction(as []AuditAction, a AuditAction) int {
	n := 0
	for _, x := range as {
		if x == a {
			n++
		}
	}
	return n
}

func TestCases_ReportsFoldIntoOneCaseAndQueueOrders(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c)).WithCursorKey([]byte("cursor-key"))
	ctx := context.Background()
	// Post 1: three spam reports. Post 2: one urgent report by an established reporter. Post 3: 30 urgent reports by
	// day-old accounts (a brigade): HIGH, never URGENT.
	for i := 0; i < 3; i++ {
		fileReport(t, repo, fmt.Sprintf("r%d", i), TargetPost, pidN(101), ReasonSpam, ReporterOlder, caseIT0.Add(time.Duration(i)*time.Minute))
	}
	fileReport(t, repo, "r-old", TargetPost, pidN(102), ReasonSelfHarm, ReporterOlder, caseIT0.Add(time.Hour))
	for i := 0; i < 30; i++ {
		fileReport(t, repo, fmt.Sprintf("fresh%d", i), TargetPost, pidN(103), ReasonViolence, ReporterUnderDay, caseIT0)
	}
	// A repeat by the same reporter changes nothing.
	fileReport(t, repo, "r0", TargetPost, pidN(101), ReasonSpam, ReporterOlder, caseIT0)

	d, err := repo.GetCase(ctx, CaseID(TargetPost, pidN(101)))
	if err != nil {
		t.Fatal(err)
	}
	if d.Case.ReporterCount != 3 || d.Case.ReasonCounts[ReasonSpam] != 3 || d.Case.State != CaseStatePending || d.Case.Severity != SeverityNormal ||
		d.Case.TargetOwnerID != "owner-1" || len(d.Reports) != 3 || d.Evidence == nil || d.Case.Version != 3 {
		t.Fatalf("case = %+v reports=%d evidence=%v", d.Case, len(d.Reports), d.Evidence)
	}
	brigade, _ := repo.GetCase(ctx, CaseID(TargetPost, pidN(103)))
	if brigade.Case.Severity != SeverityHigh {
		t.Fatalf("brigade severity = %s, want HIGH", brigade.Case.Severity)
	}

	page, err := repo.ListCases(ctx, CaseFilter{State: CaseStatePending}, 2, "")
	if err != nil || len(page.Cases) != 2 || page.Next == "" {
		t.Fatalf("page 1 = %+v %v", page, err)
	}
	if page.Cases[0].TargetID != pidN(102) || page.Cases[1].TargetID != pidN(103) {
		t.Fatalf("order = %s, %s; want the urgent case, then the brigade", page.Cases[0].TargetID, page.Cases[1].TargetID)
	}
	p2, err := repo.ListCases(ctx, CaseFilter{State: CaseStatePending}, 2, page.Next)
	if err != nil || len(p2.Cases) != 1 || p2.Cases[0].TargetID != pidN(101) || p2.Next != "" {
		t.Fatalf("page 2 = %+v %v", p2, err)
	}
	urgent, err := repo.ListCases(ctx, CaseFilter{State: CaseStatePending, TargetType: TargetPost, Severity: SeverityUrgent}, 10, "")
	if err != nil || len(urgent.Cases) != 1 || urgent.Cases[0].TargetID != pidN(102) {
		t.Fatalf("urgent filter = %+v %v", urgent, err)
	}
	if _, err := repo.ListCases(ctx, CaseFilter{State: CaseStatePending}, 2, "not-a-token"); !errors.Is(err, ErrBadPageToken) {
		t.Fatalf("bad token = %v", err)
	}
	if _, err := repo.ListCases(ctx, CaseFilter{State: CaseStatePending, Severity: SeverityHigh}, 2, page.Next); !errors.Is(err, ErrBadPageToken) {
		t.Fatalf("another filter's token = %v", err)
	}
}

func TestCases_ConcurrentClaimsOneWins(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	r := fileReport(t, repo, "r1", TargetPost, pidN(201), ReasonSpam, ReporterOlder, caseIT0)
	mods := make([]Actor, 5)
	for i := range mods {
		uid := fmt.Sprintf("mod-%d", i)
		if _, err := repo.staffRef(uid).Set(context.Background(), staffDoc{Role: string(RolePlatformModerator), GrantedAt: caseIT0}); err != nil {
			t.Fatal(err)
		}
		mods[i] = StaffActor(uid, RolePlatformModerator)
	}
	var wg sync.WaitGroup
	errs := make([]error, len(mods))
	for i := range mods {
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, errs[i] = repo.ClaimCase(context.Background(), mods[i], r.CaseID, 1, caseIT0)
		}()
	}
	wg.Wait()
	wins := 0
	for i, err := range errs {
		switch {
		case err == nil:
			wins++
		case errors.Is(err, ErrCaseVersion), errors.Is(err, ErrCaseClaimed):
		default:
			t.Fatalf("claim %d: %v", i, err)
		}
	}
	if wins != 1 {
		t.Fatalf("wins = %d, want 1 (%v)", wins, errs)
	}
	if n := countAction(caseAuditActions(t, repo, TargetPost, pidN(201)), AuditCaseClaimed); n != 1 {
		t.Fatalf("CASE_CLAIMED entries = %d, want 1", n)
	}
}

func TestCases_ClaimLeaseExpiryAndRBAC(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	r := fileReport(t, repo, "r1", TargetPost, pidN(301), ReasonSpam, ReporterOlder, caseIT0)
	mod := seedModerator(t, repo)

	// Not staff, or a forged role: refused inside the transaction.
	if _, err := repo.ClaimCase(ctx, StaffActor("nobody", RoleAdmin), r.CaseID, 1, caseIT0); !errors.Is(err, ErrNotStaff) {
		t.Fatalf("forged admin claim = %v", err)
	}
	cs, err := repo.ClaimCase(ctx, mod, r.CaseID, 1, caseIT0)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := repo.staffRef("other").Set(ctx, staffDoc{Role: string(RolePlatformModerator), GrantedAt: caseIT0}); err != nil {
		t.Fatal(err)
	}
	other := StaffActor("other", RolePlatformModerator)
	if _, err := repo.ClaimCase(ctx, other, r.CaseID, cs.Version, caseIT0.Add(time.Minute)); !errors.Is(err, ErrCaseClaimed) {
		t.Fatalf("claim under a live lease = %v", err)
	}
	stolen, err := repo.ClaimCase(ctx, other, r.CaseID, cs.Version, caseIT0.Add(ClaimLease+time.Second))
	if err != nil || stolen.ClaimedBy != "other" {
		t.Fatalf("claim after the lease = %+v %v", stolen, err)
	}
	// The first moderator's resolve now fails: stale version.
	_, err = repo.ResolveCase(ctx, mod, ResolveCaseParams{ID: r.CaseID, Expected: cs.Version, Action: CaseActionDismiss, RuleCode: "OK",
		IdempotencyKey: "k-0123456789abcdef", Now: caseIT0.Add(ClaimLease + 2*time.Second)})
	if !errors.Is(err, ErrCaseVersion) {
		t.Fatalf("stale resolve = %v", err)
	}
	// A moderator whose role is revoked mid-claim cannot resolve.
	if _, err := repo.staffRef("other").Delete(ctx); err != nil {
		t.Fatal(err)
	}
	_, err = repo.ResolveCase(ctx, other, ResolveCaseParams{ID: r.CaseID, Expected: stolen.Version, Action: CaseActionDismiss, RuleCode: "OK",
		IdempotencyKey: "k-0123456789abcdef", Now: caseIT0.Add(ClaimLease + 3*time.Second)})
	if !errors.Is(err, ErrNotStaff) {
		t.Fatalf("revoked resolve = %v", err)
	}
	if got, _ := repo.Get(ctx, r.ID); got.Status != StatusOpen {
		t.Fatalf("report status = %s, want OPEN", got.Status)
	}
}

func TestCases_ResolveClosesEveryReportAndReplays(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	var reps []Report
	for i := 0; i < 4; i++ {
		reps = append(reps, fileReport(t, repo, fmt.Sprintf("r%d", i), TargetPost, pidN(401), ReasonSpam, ReporterOlder, caseIT0))
	}
	mod := seedModerator(t, repo)
	cs, err := repo.ClaimCase(ctx, mod, reps[0].CaseID, 4, caseIT0)
	if err != nil {
		t.Fatal(err)
	}
	p := ResolveCaseParams{ID: cs.ID, Expected: cs.Version, Action: CaseActionTakedown, RuleCode: "SPAM_LINKS", Note: "link farm",
		IdempotencyKey: "resolve-0123456789ab", Now: caseIT0.Add(time.Minute)}
	res, err := repo.ResolveCase(ctx, mod, p)
	if err != nil || res.Replay || res.ReportsResolved != 4 || res.Case.State != CaseStateActioned {
		t.Fatalf("resolve = %+v %v", res, err)
	}
	for _, r := range reps {
		got, _ := repo.Get(ctx, r.ID)
		if got.Status != StatusResolved || got.Resolution != ResolutionTakedown || got.ExpireAt.IsZero() {
			t.Fatalf("report %s = %+v", r.ID, got)
		}
	}
	again, err := repo.ResolveCase(ctx, mod, p)
	if err != nil || !again.Replay || again.ReportsResolved != 0 {
		t.Fatalf("replay = %+v %v", again, err)
	}
	acts := caseAuditActions(t, repo, TargetPost, pidN(401))
	if countAction(acts, AuditCaseResolved) != 1 || countAction(acts, AuditCaseClaimed) != 1 {
		t.Fatalf("audit = %v", acts)
	}
	// A different key on a closed case is a state error, not a second decision.
	p.IdempotencyKey = "resolve-different-key"
	if _, err := repo.ResolveCase(ctx, mod, p); !errors.Is(err, ErrCaseState) && !errors.Is(err, ErrCaseVersion) {
		t.Fatalf("second decision = %v", err)
	}
	// A new report reopens the case.
	fileReport(t, repo, "late", TargetPost, pidN(401), ReasonSpam, ReporterOlder, caseIT0.Add(time.Hour))
	d, _ := repo.GetCase(ctx, cs.ID)
	if d.Case.State != CaseStatePending || d.Case.Resolution != "" {
		t.Fatalf("after a new report: %+v", d.Case)
	}
}

// A brigaded case with more OPEN reports than one transaction may write is still closed completely by one call.
func TestCases_ResolveFinishesLeftoverReports(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	target := pidN(501)
	id := CaseID(TargetPost, target)
	n := MaxCaseReports + 37
	cs := Case{ID: id, TargetType: TargetPost, TargetID: target, TargetOwnerID: "owner-1"}
	for i := 0; i < n; i += 450 {
		b := c.BulkWriter(ctx)
		for j := i; j < i+450 && j < n; j++ {
			r := sampleReport(fmt.Sprintf("bulk%d", j), TargetPost, target, "owner-1", caseIT0)
			r.CaseID, r.ReporterAge = id, ReporterUnderDay
			if _, err := b.Set(repo.ref(r.ID), toDoc(r)); err != nil {
				t.Fatal(err)
			}
			cs.addReport(r.Reason, r.ReporterAge, true, r.CreatedAt, nil)
		}
		b.End()
	}
	cs.Version = 1
	if _, err := repo.caseRef(id).Set(ctx, toCaseDoc(cs)); err != nil {
		t.Fatal(err)
	}
	mod := seedModerator(t, repo)
	claimed, err := repo.ClaimCase(ctx, mod, id, 1, caseIT0)
	if err != nil {
		t.Fatal(err)
	}
	res, err := repo.ResolveCase(ctx, mod, ResolveCaseParams{ID: id, Expected: claimed.Version, Action: CaseActionDismiss, RuleCode: "BRIGADE",
		IdempotencyKey: "resolve-brigade-0001", Now: caseIT0.Add(time.Minute)})
	if err != nil || res.ReportsResolved != n {
		t.Fatalf("resolve = %d reports, err=%v; want %d", res.ReportsResolved, err, n)
	}
	open, err := c.Collection(reportsCollection).Where("caseId", "==", id).Where("status", "==", string(StatusOpen)).Documents(ctx).GetAll()
	if err != nil || len(open) != 0 {
		t.Fatalf("open reports left = %d %v", len(open), err)
	}
}

// Resolving a case's last OPEN report one by one (opsctl) closes the case; an earlier report leaves it open.
func TestCases_SingleReportResolveKeepsCaseInStep(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	a := fileReport(t, repo, "r1", TargetPost, pidN(601), ReasonSpam, ReporterOlder, caseIT0)
	b := fileReport(t, repo, "r2", TargetPost, pidN(601), ReasonSpam, ReporterOlder, caseIT0)
	mod := seedModerator(t, repo)
	if _, err := repo.Resolve(ctx, mod, a.ID, ResolutionNoAction, "", caseIT0.Add(time.Minute)); err != nil {
		t.Fatal(err)
	}
	if d, _ := repo.GetCase(ctx, a.CaseID); d.Case.State != CaseStatePending {
		t.Fatalf("after one of two: %s", d.Case.State)
	}
	if _, err := repo.Resolve(ctx, mod, b.ID, ResolutionTakedown, "", caseIT0.Add(2*time.Minute)); err != nil {
		t.Fatal(err)
	}
	d, _ := repo.GetCase(ctx, a.CaseID)
	if d.Case.State != CaseStateActioned || d.Case.RuleCode != "TAKEDOWN" || d.Case.ResolvedBy != mod.UID {
		t.Fatalf("after the last: %+v", d.Case)
	}
}

func TestCases_BackfillFoldsLegacyReportsOnce(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	for i := 0; i < 3; i++ {
		r := sampleReport(fmt.Sprintf("legacy%d", i), TargetPost, pidN(701), "owner-1", caseIT0)
		if _, err := repo.ref(r.ID).Set(ctx, toDoc(r)); err != nil { // no caseId: filed before cases
			t.Fatal(err)
		}
	}
	for range 2 {
		after, total := "", 0
		for {
			next, n, err := repo.BackfillCases(ctx, after, 2)
			if err != nil {
				t.Fatal(err)
			}
			total += n
			if next == "" {
				break
			}
			after = next
		}
		d, err := repo.GetCase(ctx, CaseID(TargetPost, pidN(701)))
		if err != nil || d.Case.ReporterCount != 3 || len(d.Reports) != 3 {
			t.Fatalf("after backfill (folded %d): %+v %v", total, d.Case, err)
		}
	}
}

func TestCases_AccountDeletionPurgesCases(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	about := sampleReport("r1", TargetAccount, "u-gone", "u-gone", caseIT0)
	if _, err := repo.Create(ctx, CreateParams{Report: about, QuotaLimit: 10}); err != nil {
		t.Fatal(err)
	}
	other := fileReport(t, repo, "r2", TargetPost, pidN(801), ReasonSpam, ReporterOlder, caseIT0)
	if _, err := repo.staffRef("u-gone").Set(ctx, staffDoc{Role: string(RolePlatformModerator), GrantedAt: caseIT0}); err != nil {
		t.Fatal(err)
	}
	if _, err := repo.ClaimCase(ctx, StaffActor("u-gone", RolePlatformModerator), other.CaseID, 1, caseIT0); err != nil {
		t.Fatal(err)
	}
	if _, done, err := repo.PurgeReporter(ctx, "u-gone", Checkpoint{}); err != nil || !done {
		t.Fatalf("purge: %v %v", done, err)
	}
	if _, err := repo.GetCase(ctx, CaseID(TargetAccount, "u-gone")); !errors.Is(err, ErrCaseNotFound) {
		t.Fatalf("case about the deleted account = %v, want deleted", err)
	}
	d, err := repo.GetCase(ctx, other.CaseID)
	if err != nil || d.Case.ClaimedBy != "" || d.Case.State != CaseStatePending || d.Case.Version != 3 {
		t.Fatalf("case the deleted moderator held = %+v %v", d.Case, err)
	}
}
