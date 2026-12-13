//go:build integration

package moderation

import (
	"context"
	"errors"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
)

// auditT0 is the base time of the staff and audit tests.
var auditT0 = time.Date(2026, 12, 1, 0, 0, 0, 0, time.UTC)

// seedModerator writes staffRoles/{uid} for a PLATFORM_MODERATOR directly (the test's stand-in for an admin grant) and
// returns that staff actor. The uid is fixed, so repeated calls are the same moderator.
func seedModerator(t *testing.T, repo *FirestoreRepo) Actor {
	t.Helper()
	const uid = "seed-moderator"
	if _, err := repo.staffRef(uid).Set(context.Background(), staffDoc{Role: string(RolePlatformModerator), GrantedAt: auditT0}); err != nil {
		t.Fatalf("seed moderator: %v", err)
	}
	return StaffActor(uid, RolePlatformModerator)
}

// auditFor returns the target's audit entries except the case transitions (case_integration_test covers those).
func auditFor(t *testing.T, repo *FirestoreRepo, tt TargetType, id string) []AuditEntry {
	t.Helper()
	es, err := repo.ListAudit(context.Background(), tt, id, 50)
	if err != nil {
		t.Fatalf("ListAudit: %v", err)
	}
	out := es[:0]
	for _, e := range es {
		if !strings.HasPrefix(string(e.Action), "CASE_") {
			out = append(out, e)
		}
	}
	return out
}

func TestResolve_WritesAuditEntryInTransaction(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	rep := sampleReport("reporter-1", TargetPost, "1000000000000000001", "owner-1", auditT0)
	if _, err := repo.Create(context.Background(), CreateParams{Report: rep, QuotaLimit: 20}); err != nil {
		t.Fatal(err)
	}
	mod := seedModerator(t, repo)
	if _, err := repo.Resolve(context.Background(), mod, rep.ID, ResolutionTakedown, "spam link", auditT0.Add(time.Hour)); err != nil {
		t.Fatal(err)
	}
	es := auditFor(t, repo, TargetPost, rep.TargetID)
	if len(es) != 1 {
		t.Fatalf("entries = %+v, want 1", es)
	}
	e := es[0]
	if e.Action != AuditReportResolved || e.Actor.UID != mod.UID || e.Actor.Role != RolePlatformModerator || e.Actor.Kind != ActorStaff ||
		e.ReportID != rep.ID || e.PriorState != "OPEN" || e.NewState != "RESOLVED:TAKEDOWN" || e.ReasonCode != "TAKEDOWN" || e.Note != "spam link" {
		t.Fatalf("entry = %+v", e)
	}
	// A conflicting or repeated resolve writes no second entry.
	_, _ = repo.Resolve(context.Background(), mod, rep.ID, ResolutionDismissed, "", auditT0.Add(2*time.Hour))
	_, _ = repo.Resolve(context.Background(), mod, rep.ID, ResolutionTakedown, "", auditT0.Add(2*time.Hour))
	if es := auditFor(t, repo, TargetPost, rep.TargetID); len(es) != 1 {
		t.Fatalf("entries after replays = %d, want 1", len(es))
	}
}

func TestResolve_RefusesNonStaffAndClientSuppliedRole(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	rep := sampleReport("reporter-1", TargetPost, "1000000000000000002", "owner-1", auditT0)
	if _, err := repo.Create(context.Background(), CreateParams{Report: rep, QuotaLimit: 20}); err != nil {
		t.Fatal(err)
	}
	// The actor claims ADMIN but has no staffRoles document: the stored role (none) decides.
	forged := StaffActor("not-staff", RoleAdmin)
	if _, err := repo.Resolve(context.Background(), forged, rep.ID, ResolutionDismissed, "", auditT0.Add(time.Hour)); !errors.Is(err, ErrNotStaff) {
		t.Fatalf("resolve by non-staff = %v, want ErrNotStaff", err)
	}
	if _, err := repo.Resolve(context.Background(), Actor{Kind: ActorSystem}, rep.ID, ResolutionDismissed, "", auditT0.Add(time.Hour)); !errors.Is(err, ErrNotStaff) {
		t.Fatalf("resolve by system actor = %v, want ErrNotStaff", err)
	}
	got, _ := repo.Get(context.Background(), rep.ID)
	if got.Status != StatusOpen {
		t.Fatalf("report = %s, want still OPEN", got.Status)
	}
	if es := auditFor(t, repo, TargetPost, rep.TargetID); len(es) != 0 {
		t.Fatalf("a refused resolve wrote audit entries: %+v", es)
	}
}

func TestResolve_ConcurrentModeratorsOneWins(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	rep := sampleReport("reporter-1", TargetPost, "1000000000000000003", "owner-1", auditT0)
	if _, err := repo.Create(context.Background(), CreateParams{Report: rep, QuotaLimit: 20}); err != nil {
		t.Fatal(err)
	}
	mod := seedModerator(t, repo)
	results := []Resolution{ResolutionTakedown, ResolutionDismissed, ResolutionNoAction, ResolutionTakedown}
	errs := make([]error, len(results))
	var wg sync.WaitGroup
	for i, res := range results {
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, errs[i] = repo.Resolve(context.Background(), mod, rep.ID, res, "", auditT0.Add(time.Hour))
		}()
	}
	wg.Wait()
	got, _ := repo.Get(context.Background(), rep.ID)
	for i, err := range errs {
		if err != nil && !errors.Is(err, ErrResolutionConflict) {
			t.Fatalf("resolve %d: unexpected error %v", i, err)
		}
		if err == nil && results[i] != got.Resolution {
			t.Fatalf("resolve %d (%s) succeeded but the stored resolution is %s", i, results[i], got.Resolution)
		}
	}
	if es := auditFor(t, repo, TargetPost, rep.TargetID); len(es) != 1 {
		t.Fatalf("entries = %d, want exactly 1 for one winning transition", len(es))
	}
}

func TestReopen_KeepsEarlierDecisionInAuditLog(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	rep := sampleReport("reporter-1", TargetPost, "1000000000000000004", "owner-1", auditT0)
	if _, err := repo.Create(context.Background(), CreateParams{Report: rep, QuotaLimit: 20}); err != nil {
		t.Fatal(err)
	}
	if _, err := repo.Resolve(context.Background(), seedModerator(t, repo), rep.ID, ResolutionNoAction, "fine", auditT0.Add(time.Hour)); err != nil {
		t.Fatal(err)
	}
	again := rep
	again.CreatedAt = auditT0.Add(2 * time.Hour)
	cr, err := repo.Create(context.Background(), CreateParams{Report: again, QuotaLimit: 20})
	if err != nil || !cr.Reopened {
		t.Fatalf("reopen = %+v err=%v", cr, err)
	}
	es := auditFor(t, repo, TargetPost, rep.TargetID)
	if len(es) != 2 || es[0].Action != AuditReportReopened || es[1].Action != AuditReportResolved {
		t.Fatalf("entries = %+v, want reopened then resolved (newest first)", es)
	}
	if es[0].PriorState != "RESOLVED:NO_ACTION" || es[0].NewState != "OPEN" || es[0].Actor.Kind != ActorReporter || es[0].Actor.UID != "" {
		t.Fatalf("reopen entry = %+v (must not name the reporter)", es[0])
	}
}

func TestAppendAudit_IdempotencyKeyWritesOnce(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, nil)
	e := AuditEntry{Actor: StaffActor("seed-moderator", RolePlatformModerator), Action: AuditEnforcement, TargetType: TargetPost,
		TargetID: "1000000000000000005", Command: "takedown-post", Outcome: AuditOutcomeOK, At: auditT0, IdempotencyKey: "k-1"}
	first, err := repo.AppendAudit(context.Background(), e)
	if err != nil {
		t.Fatal(err)
	}
	e.Note = "changed"
	second, err := repo.AppendAudit(context.Background(), e)
	if err != nil || second.ID != first.ID || second.Note != "" {
		t.Fatalf("replay = %+v err=%v, want the first entry unchanged", second, err)
	}
	if es := auditFor(t, repo, TargetPost, e.TargetID); len(es) != 1 {
		t.Fatalf("entries = %d, want 1", len(es))
	}
	if _, err := repo.AppendAudit(context.Background(), AuditEntry{Actor: Actor{Kind: ActorStaff}, Action: AuditEnforcement, TargetType: TargetPost, TargetID: "x", At: auditT0}); err == nil {
		t.Fatal("an unattributed staff entry was accepted")
	}
}

func TestStaff_GrantRevokeBootstrapAreAudited(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, nil)
	ctx := context.Background()
	if err := repo.BootstrapAdmin(ctx, "admin-1", auditT0); err != nil {
		t.Fatal(err)
	}
	if err := repo.BootstrapAdmin(ctx, "admin-2", auditT0); !errors.Is(err, ErrBootstrapClosed) {
		t.Fatalf("second bootstrap = %v, want ErrBootstrapClosed", err)
	}
	admin := StaffActor("admin-1", RoleAdmin)
	if changed, err := repo.GrantStaff(ctx, admin, "mod-1", RolePlatformModerator, "hired", auditT0); err != nil || !changed {
		t.Fatalf("grant = %t %v", changed, err)
	}
	if changed, err := repo.GrantStaff(ctx, admin, "mod-1", RolePlatformModerator, "", auditT0); err != nil || changed {
		t.Fatalf("repeat grant = %t %v, want no change", changed, err)
	}
	if role, _ := repo.StaffRole(ctx, "mod-1"); role != RolePlatformModerator {
		t.Fatalf("role = %q", role)
	}
	// A moderator cannot manage staff, whatever role the call claims.
	if _, err := repo.GrantStaff(ctx, StaffActor("mod-1", RoleAdmin), "mod-2", RoleAdmin, "", auditT0); !errors.Is(err, ErrNotStaff) {
		t.Fatalf("grant by moderator = %v, want ErrNotStaff", err)
	}
	if _, err := repo.RevokeStaff(ctx, admin, "admin-1", "", auditT0); !errors.Is(err, ErrSelfRevoke) {
		t.Fatalf("self revoke = %v, want ErrSelfRevoke", err)
	}
	if changed, err := repo.RevokeStaff(ctx, admin, "mod-1", "left", auditT0.Add(time.Hour)); err != nil || !changed {
		t.Fatalf("revoke = %t %v", changed, err)
	}
	if role, _ := repo.StaffRole(ctx, "mod-1"); role != RoleNone {
		t.Fatalf("role after revoke = %q", role)
	}
	es := auditFor(t, repo, AuditTargetStaff, "mod-1")
	if len(es) != 2 || es[0].Action != AuditStaffRevoked || es[1].Action != AuditStaffGranted || es[0].Actor.UID != "admin-1" {
		t.Fatalf("mod-1 entries = %+v", es)
	}
	if es := auditFor(t, repo, AuditTargetStaff, "admin-1"); len(es) != 1 || es[0].Actor.Kind != ActorSystem {
		t.Fatalf("bootstrap entry = %+v", es)
	}
	ms, err := repo.ListStaff(ctx)
	if err != nil || len(ms) != 1 || ms[0].UID != "admin-1" {
		t.Fatalf("staff = %+v err=%v", ms, err)
	}
}

// Account deletion removes the staff role and replaces the uid in every audit entry that names it (as the actor, or as
// the ACCOUNT / STAFF target); the decision record itself (action, states, time) stays, and other accounts are untouched.
func TestPurgeReporter_RemovesStaffRoleAndPseudonymisesAudit(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, nil)
	ctx := context.Background()
	if err := repo.BootstrapAdmin(ctx, "admin-1", auditT0); err != nil {
		t.Fatal(err)
	}
	admin := StaffActor("admin-1", RoleAdmin)
	if _, err := repo.GrantStaff(ctx, admin, "mod-gone", RolePlatformModerator, "hired", auditT0); err != nil {
		t.Fatal(err)
	}
	// mod-gone acts on an account, and is itself the target of an enforcement.
	if _, err := repo.AppendAudit(ctx, AuditEntry{Actor: StaffActor("mod-gone", RolePlatformModerator), Action: AuditEnforcement,
		TargetType: TargetAccount, TargetID: "u-other", Command: "suspend-user", Outcome: AuditOutcomeOK, At: auditT0, IdempotencyKey: "purge-test-key-0001"}); err != nil {
		t.Fatal(err)
	}
	if _, err := repo.AppendAudit(ctx, AuditEntry{Actor: admin, Action: AuditEnforcement,
		TargetType: TargetAccount, TargetID: "mod-gone", Command: "suspend-user", Outcome: AuditOutcomeOK, At: auditT0, IdempotencyKey: "purge-test-key-0002"}); err != nil {
		t.Fatal(err)
	}

	if _, done, err := repo.PurgeReporter(ctx, "mod-gone", Checkpoint{}); err != nil || !done {
		t.Fatalf("purge: done=%v err=%v", done, err)
	}
	if _, done, err := repo.PurgeReporter(ctx, "mod-gone", Checkpoint{}); err != nil || !done {
		t.Fatalf("second purge: done=%v err=%v", done, err)
	}
	if role, err := repo.StaffRole(ctx, "mod-gone"); err != nil || role != RoleNone {
		t.Fatalf("staff role after purge = %q %v", role, err)
	}
	docs, err := repo.auditCol().Documents(ctx).GetAll()
	if err != nil {
		t.Fatal(err)
	}
	for _, d := range docs {
		for k, v := range d.Data() {
			if s, ok := v.(string); ok && strings.Contains(s, "mod-gone") {
				t.Errorf("audit %s field %s still names the deleted account: %q", d.Ref.ID, k, s)
			}
		}
	}
	for _, k := range []struct {
		t  TargetType
		id string
	}{{TargetAccount, deletedAccount}, {AuditTargetStaff, deletedAccount}, {TargetAccount, "u-other"}} {
		got, err := repo.ListAudit(ctx, k.t, k.id, 50)
		if err != nil || len(got) == 0 {
			t.Errorf("ListAudit(%s:%s) = %d entries, err=%v; the decision record must survive", k.t, k.id, len(got), err)
		}
	}
	if got, _ := repo.ListAudit(ctx, TargetAccount, "u-other", 50); len(got) != 1 || got[0].Actor.UID != deletedAccount || got[0].Command != "suspend-user" {
		t.Errorf("u-other's entry = %+v, want actor %q with the command kept", got, deletedAccount)
	}
	if role, _ := repo.StaffRole(ctx, "admin-1"); role != RoleAdmin {
		t.Errorf("unrelated admin role = %q", role)
	}
}
