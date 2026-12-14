//go:build integration

package moderation

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
)

func seedAdmin(t *testing.T, repo *FirestoreRepo, uid string) Actor {
	t.Helper()
	if _, err := repo.staffRef(uid).Set(context.Background(), staffDoc{Role: string(RoleAdmin), GrantedAt: caseIT0}); err != nil {
		t.Fatal(err)
	}
	return StaffActor(uid, RoleAdmin)
}

func reportExpiry(t *testing.T, repo *FirestoreRepo, id string) (report, evidence time.Time, hasEvidence bool) {
	t.Helper()
	ctx := context.Background()
	s, err := repo.ref(id).Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if v, err := s.DataAt("expireAt"); err == nil {
		report, _ = v.(time.Time)
	}
	cs, err := repo.evidenceRef(id).Get(ctx)
	if err == nil {
		hasEvidence = true
		if v, err := cs.DataAt("expireAt"); err == nil {
			evidence, _ = v.(time.Time)
		}
	}
	return report, evidence, hasEvidence
}

func messageReport(reporter, target string, reason Reason, at time.Time) Report {
	r := sampleReport(reporter, TargetMessage, target, "sender-1", at)
	r.Reason, r.ReporterAge = reason, ReporterUnderDay
	r.Evidence = &Evidence{Text: "copied text", AuthorHandle: "sender", PostCreatedAt: at}
	return r
}

// A CHILD_SAFETY report holds the case: the earlier, already resolved report and every evidence copy lose their
// expiry, resolving keeps none, account deletion of the target keeps the case, and only an ADMIN releases the hold.
func TestHold_ChildSafetyPreservesEvidenceUntilAdminRelease(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	target := "0123456789abcdef0123456789abcdef:fedcba9876543210fedcba9876543210"
	mod := seedModerator(t, repo)
	admin := seedAdmin(t, repo, "hold-admin")

	first := messageReport("rep-a", target, ReasonHarassment, caseIT0)
	if _, err := repo.Create(ctx, CreateParams{Report: first, QuotaLimit: 100}); err != nil {
		t.Fatal(err)
	}
	if _, err := repo.Resolve(ctx, mod, first.ID, ResolutionDismissed, "", caseIT0.Add(time.Minute)); err != nil {
		t.Fatal(err)
	}
	if rep, ev, ok := reportExpiry(t, repo, first.ID); rep.IsZero() || !ok || ev.IsZero() {
		t.Fatalf("before the hold: report %v evidence %v (%t)", rep, ev, ok)
	}

	cs := messageReport("rep-b", target, ReasonChildSafety, caseIT0.Add(time.Hour))
	res, err := repo.Create(ctx, CreateParams{Report: cs, QuotaLimit: 100})
	if err != nil || !res.NewHold {
		t.Fatalf("child safety report = %+v %v", res, err)
	}
	caseID := CaseID(TargetMessage, target)
	d, err := repo.GetCase(ctx, caseID)
	if err != nil || !d.Case.Hold || d.Case.HoldReason != HoldChildSafety || d.Case.Severity != SeverityUrgent {
		t.Fatalf("case = %+v %v", d.Case, err)
	}
	for _, id := range []string{first.ID, cs.ID} {
		if rep, ev, ok := reportExpiry(t, repo, id); !rep.IsZero() || !ok || !ev.IsZero() {
			t.Fatalf("held report %s: report %v evidence %v (%t)", id, rep, ev, ok)
		}
	}
	if n := countAction(caseAuditActions(t, repo, TargetMessage, target), AuditHoldPlaced); n != 1 {
		t.Fatalf("CASE_HOLD_PLACED entries = %d", n)
	}

	// Resolving under the hold writes no expiry, on the reports or the case.
	claimed, err := repo.ClaimCase(ctx, mod, caseID, d.Case.Version, caseIT0.Add(2*time.Hour))
	if err != nil {
		t.Fatal(err)
	}
	if _, err := repo.ResolveCase(ctx, mod, ResolveCaseParams{ID: caseID, Expected: claimed.Version, Action: CaseActionDismiss,
		RuleCode: "NO_VIOLATION", IdempotencyKey: "hold-resolve-0123456", Now: caseIT0.Add(2*time.Hour + time.Minute)}); err != nil {
		t.Fatal(err)
	}
	if rep, ev, _ := reportExpiry(t, repo, cs.ID); !rep.IsZero() || !ev.IsZero() {
		t.Fatalf("resolved under the hold: report %v evidence %v", rep, ev)
	}
	if s, _ := repo.caseRef(caseID).Get(ctx); s.Data()["expireAt"] != nil {
		t.Fatalf("closed held case has expireAt %v", s.Data()["expireAt"])
	}

	// The target's account deletion keeps the held case.
	if _, done, err := repo.PurgeReporter(ctx, "sender-1", Checkpoint{}); err != nil || !done {
		t.Fatalf("purge: %v %v", done, err)
	}
	if _, err := repo.GetCase(ctx, caseID); err != nil {
		t.Fatalf("held case after the target's deletion: %v", err)
	}

	// A moderator cannot release it; a release needs a note; an ADMIN releases it and the expiries come back.
	if _, err := repo.SetHold(ctx, mod, caseID, false, "done", caseIT0.Add(4*time.Hour)); !errors.Is(err, ErrNotStaff) {
		t.Fatalf("moderator release = %v", err)
	}
	if _, err := repo.SetHold(ctx, admin, caseID, false, "", caseIT0.Add(4*time.Hour)); !errors.Is(err, ErrHoldNote) {
		t.Fatalf("release without a note = %v", err)
	}
	rel := caseIT0.Add(5 * time.Hour)
	got, err := repo.SetHold(ctx, admin, caseID, false, "reviewed with counsel", rel)
	if err != nil || got.Hold {
		t.Fatalf("release = %+v %v", got, err)
	}
	if rep, ev, _ := reportExpiry(t, repo, cs.ID); !rep.Equal(rel.Add(Retention)) || !ev.Equal(rel.Add(Retention)) {
		t.Fatalf("after release: report %v evidence %v", rep, ev)
	}
	if s, _ := repo.caseRef(caseID).Get(ctx); s.Data()["expireAt"] == nil {
		t.Fatal("released closed case has no expiry")
	}
	// Releasing again is a no-op that re-applies the expiries; placing it by hand holds again.
	if _, err := repo.SetHold(ctx, admin, caseID, false, "again", rel); err != nil {
		t.Fatalf("second release = %v", err)
	}
	again, err := repo.SetHold(ctx, admin, caseID, true, "law-enforcement preservation request 42", rel.Add(time.Hour))
	if err != nil || !again.Hold || again.HoldReason != HoldManual {
		t.Fatalf("manual hold = %+v %v", again, err)
	}
	if rep, _, _ := reportExpiry(t, repo, first.ID); !rep.IsZero() {
		t.Fatalf("manual hold left an expiry %v", rep)
	}
	acts := caseAuditActions(t, repo, TargetMessage, target)
	if countAction(acts, AuditHoldReleased) != 1 || countAction(acts, AuditHoldPlaced) != 2 {
		t.Fatalf("audit = %v", acts)
	}
}

// Link signals reach the report and the case, and lift a scam case to HIGH.
func TestCreate_StoresLinkFlagsOnReportAndCase(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	r := sampleReport("rep-l", TargetPost, pidN(901), "owner-1", caseIT0)
	r.Reason = ReasonScam
	r.LinkFlags = LinkFlags("claim your prize https://bit.ly/abc")
	if _, err := repo.Create(ctx, CreateParams{Report: r, QuotaLimit: 10}); err != nil {
		t.Fatal(err)
	}
	got, err := repo.Get(ctx, r.ID)
	if err != nil || len(got.LinkFlags) != 2 {
		t.Fatalf("report = %+v %v", got.LinkFlags, err)
	}
	d, _ := repo.GetCase(ctx, CaseID(TargetPost, pidN(901)))
	if d.Case.Severity != SeverityHigh || len(d.Case.LinkFlags) != 2 || d.Case.Hold {
		t.Fatalf("case = %+v", d.Case)
	}
}
