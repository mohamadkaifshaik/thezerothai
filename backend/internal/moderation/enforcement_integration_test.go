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

var enfIT0 = time.Date(2026, 12, 11, 0, 0, 0, 0, time.UTC)

// claimedCase files a report about owner's post and claims its case as the seeded moderator.
func claimedCase(t *testing.T, repo *FirestoreRepo, post, owner string) (Case, Actor) {
	t.Helper()
	r := sampleReport("reporter-x", TargetPost, post, owner, enfIT0)
	if _, err := repo.Create(context.Background(), CreateParams{Report: r, QuotaLimit: 100}); err != nil {
		t.Fatal(err)
	}
	mod := seedModerator(t, repo)
	c, err := repo.ClaimCase(context.Background(), mod, CaseID(TargetPost, post), 1, enfIT0)
	if err != nil {
		t.Fatal(err)
	}
	return c, mod
}

func TestEnforce_RestrictionAppealOverturn(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	cs, mod := claimedCase(t, repo, pidN(901), "owner-9")
	p := EnforceParams{CaseID: cs.ID, Kind: EnforceRestrictPosting, Days: 7, RuleCode: "SPAM_LINKS", Note: "link farm",
		IdempotencyKey: "enforce-0123456789ab", Now: enfIT0.Add(time.Minute)}
	var changed []string
	repo.WithRestrictionsChanged(func(uid string) { changed = append(changed, uid) })
	e, replay, err := repo.EnforceAccount(ctx, mod, p)
	if err != nil || replay || e.UID != "owner-9" || e.TargetID != pidN(901) || !e.ExpiresAt.Equal(p.Now.Add(7*24*time.Hour)) {
		t.Fatalf("enforce = %+v %v %v", e, replay, err)
	}
	r, err := repo.Restrictions(ctx, "owner-9")
	if err != nil || !r.Posting(p.Now) || r.Messaging(p.Now) {
		t.Fatalf("restrictions = %+v %v", r, err)
	}
	if len(changed) != 1 || changed[0] != e.UID {
		t.Errorf("told of %v, want the enforced account", changed)
	}
	again, replay, err := repo.EnforceAccount(ctx, mod, p)
	if err != nil || !replay || again.ID != e.ID {
		t.Fatalf("retry = %+v %v %v", again, replay, err)
	}
	if n := countAction(caseAuditActions(t, repo, TargetAccount, "owner-9"), AuditEnforcement); n != 1 {
		t.Fatalf("ENFORCEMENT entries = %d, want 1", n)
	}

	// Close the case, then the subject appeals: the case moves to APPEALED.
	if _, err := repo.ResolveCase(ctx, mod, ResolveCaseParams{ID: cs.ID, Expected: cs.Version, Action: CaseActionDismiss, RuleCode: "SPAM_LINKS",
		IdempotencyKey: "resolve-0123456789ab", Now: enfIT0.Add(2 * time.Minute)}); err != nil {
		t.Fatal(err)
	}
	if _, err := repo.SubmitAppeal(ctx, "someone-else", e.ID, "not me", "appeal-0123456789ab", enfIT0.Add(time.Hour)); !errors.Is(err, ErrEnforcementNotFound) {
		t.Fatalf("someone else's appeal = %v", err)
	}
	ap, err := repo.SubmitAppeal(ctx, "owner-9", e.ID, "it was a quote", "appeal-0123456789ab", enfIT0.Add(time.Hour))
	if err != nil || ap.Appeal != AppealPending {
		t.Fatalf("appeal = %+v %v", ap, err)
	}
	if d, _ := repo.GetCase(ctx, cs.ID); d.Case.State != CaseStateAppealed {
		t.Fatalf("case after the appeal = %s", d.Case.State)
	}
	page, err := repo.ListAppeals(ctx, 10, "")
	if err != nil || len(page.Appeals) != 1 || page.Appeals[0].ID != e.ID {
		t.Fatalf("appeals = %+v %v", page, err)
	}

	// The issuing moderator cannot decide it; another one overturns it and the restriction is gone at once.
	if _, err := repo.ResolveAppeal(ctx, mod, e.ID, AppealOverturn, "", enfIT0.Add(2*time.Hour)); !errors.Is(err, ErrOwnDecision) {
		t.Fatalf("own decision = %v", err)
	}
	if _, err := repo.staffRef("mod-b").Set(ctx, staffDoc{Role: string(RolePlatformModerator), GrantedAt: enfIT0}); err != nil {
		t.Fatal(err)
	}
	other := StaffActor("mod-b", RolePlatformModerator)
	ov, err := repo.ResolveAppeal(ctx, other, e.ID, AppealOverturn, "quote context", enfIT0.Add(2*time.Hour))
	if err != nil || ov.Appeal != AppealOverturned || ov.LiftedAt.IsZero() {
		t.Fatalf("overturn = %+v %v", ov, err)
	}
	if r, _ := repo.Restrictions(ctx, "owner-9"); r.Posting(enfIT0.Add(2 * time.Hour)) {
		t.Fatalf("restriction survived the overturn: %+v", r)
	}
	if d, _ := repo.GetCase(ctx, cs.ID); d.Case.State != CaseStateAppealResolved {
		t.Fatalf("case after the decision = %s", d.Case.State)
	}
	if _, err := repo.ResolveAppeal(ctx, other, e.ID, AppealUphold, "", enfIT0.Add(3*time.Hour)); !errors.Is(err, ErrAppealState) {
		t.Fatalf("contrary decision = %v", err)
	}
	mine, err := repo.MyEnforcements(ctx, "owner-9")
	if err != nil || len(mine) != 1 || mine[0].Appeal != AppealOverturned {
		t.Fatalf("mine = %+v %v", mine, err)
	}
	acts := caseAuditActions(t, repo, TargetAccount, "owner-9")
	if countAction(acts, AuditAppealSubmitted) != 1 || countAction(acts, AuditAppealResolved) != 1 {
		t.Fatalf("audit = %v", acts)
	}
}

func TestEnforce_NeedsOwnClaimAndStaff(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	cs, mod := claimedCase(t, repo, pidN(902), "owner-8")
	p := EnforceParams{CaseID: cs.ID, Kind: EnforceWarn, RuleCode: "R", IdempotencyKey: "enforce-aaaaaaaaaaaa", Now: enfIT0}
	if _, _, err := repo.EnforceAccount(ctx, StaffActor("nobody", RoleAdmin), p); !errors.Is(err, ErrNotStaff) {
		t.Fatalf("forged admin = %v", err)
	}
	if _, err := repo.staffRef("mod-c").Set(ctx, staffDoc{Role: string(RolePlatformModerator), GrantedAt: enfIT0}); err != nil {
		t.Fatal(err)
	}
	if _, _, err := repo.EnforceAccount(ctx, StaffActor("mod-c", RolePlatformModerator), p); !errors.Is(err, ErrCaseState) {
		t.Fatalf("another moderator's claim = %v", err)
	}
	p.Now = enfIT0.Add(ClaimLease + time.Second)
	if _, _, err := repo.EnforceAccount(ctx, mod, p); !errors.Is(err, ErrCaseState) {
		t.Fatalf("after the lease = %v", err)
	}
	if r, _ := repo.Restrictions(ctx, "owner-8"); r != (Restrictions{}) {
		t.Fatalf("a refused enforcement wrote restrictions: %+v", r)
	}
}

// Two moderators' concurrent enforcements on one account both land, and the summary holds both.
func TestEnforce_ConcurrentEnforcementsSummarizeTogether(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	cs, mod := claimedCase(t, repo, pidN(903), "owner-7")
	var wg sync.WaitGroup
	errs := make([]error, 2)
	for i, k := range []EnforcementKind{EnforceRestrictPosting, EnforceRestrictMessaging} {
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, _, errs[i] = repo.EnforceAccount(ctx, mod, EnforceParams{CaseID: cs.ID, Kind: k, Days: 1, RuleCode: "R",
				IdempotencyKey: "enforce-concurrent-" + string(rune('a'+i)) + "0000", Now: enfIT0})
		}()
	}
	wg.Wait()
	for _, err := range errs {
		if err != nil {
			t.Fatal(err)
		}
	}
	r, _ := repo.Restrictions(ctx, "owner-7")
	if !r.Posting(enfIT0) || !r.Messaging(enfIT0) {
		t.Fatalf("summary lost one of two concurrent enforcements: %+v", r)
	}
}

func TestEnforce_BanRecordLiftAndLeaderboard(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	mod := seedModerator(t, repo)
	b1, err := repo.RecordBan(ctx, mod, "owner-6", "ACCOUNT_SUSPENDED", enfIT0)
	if err != nil {
		t.Fatal(err)
	}
	b2, err := repo.RecordBan(ctx, mod, "owner-6", "ACCOUNT_SUSPENDED", enfIT0.Add(time.Hour))
	if err != nil || b2.ID != b1.ID {
		t.Fatalf("second record = %+v %v, want the same ban", b2, err)
	}
	if _, err := repo.SubmitAppeal(ctx, "owner-6", b1.ID, "please", "appeal-ban-000000000", enfIT0.Add(time.Hour)); err != nil {
		t.Fatal(err)
	}
	if n, err := repo.LiftBans(ctx, mod, "owner-6", enfIT0.Add(2*time.Hour)); err != nil || n != 1 {
		t.Fatalf("lift = %d %v", n, err)
	}
	got, _ := repo.GetEnforcement(ctx, b1.ID)
	if got.Active(enfIT0.Add(3*time.Hour)) || got.Appeal != AppealOverturned || got.LiftedReason != LiftUnsuspended {
		t.Fatalf("lifted ban = %+v", got)
	}

	cs, _ := claimedCase(t, repo, pidN(904), "owner-5")
	if _, _, err := repo.EnforceAccount(ctx, mod, EnforceParams{CaseID: cs.ID, Kind: EnforceLeaderboard, Days: 30, RuleCode: "VOTE_RING",
		IdempotencyKey: "enforce-leaderboard00", Now: enfIT0}); err != nil {
		t.Fatal(err)
	}
	dq, err := repo.LeaderboardDisqualified(ctx, enfIT0.Add(time.Hour))
	if _, in := dq[("owner-5")]; err != nil || !in {
		t.Fatalf("disqualified = %v %v", dq, err)
	}
	if dq, _ := repo.LeaderboardDisqualified(ctx, enfIT0.Add(31*24*time.Hour)); len(dq) != 0 {
		t.Fatalf("expired disqualification still listed: %v", dq)
	}

	// Account deletion removes the subject's enforcements and summary.
	if _, done, err := repo.PurgeReporter(ctx, "owner-5", Checkpoint{}); err != nil || !done {
		t.Fatal(err)
	}
	if mine, _ := repo.MyEnforcements(ctx, "owner-5"); len(mine) != 0 {
		t.Fatalf("enforcements survived deletion: %+v", mine)
	}
	if r, _ := repo.Restrictions(ctx, "owner-5"); r != (Restrictions{}) {
		t.Fatalf("summary survived deletion: %+v", r)
	}
}

// The message is stored beside the note, and an account's history holds its enforcements and its other dismissed cases,
// newest first: not the case asked about, not an open one, not another account's.
func TestAccountHistory_EnforcementsAndDismissedCases(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	dismiss := func(post, owner string, at time.Time) Case {
		t.Helper()
		cs, mod := claimedCase(t, repo, post, owner)
		res, err := repo.ResolveCase(ctx, mod, ResolveCaseParams{ID: cs.ID, Expected: cs.Version, Action: CaseActionDismiss, RuleCode: "NONE",
			IdempotencyKey: "resolve-" + post, Now: at})
		if err != nil {
			t.Fatal(err)
		}
		return res.Case
	}
	first := dismiss(pidN(921), "owner-h", enfIT0.Add(time.Minute))
	dismiss(pidN(922), "owner-other", enfIT0.Add(2*time.Minute))
	open, mod := claimedCase(t, repo, pidN(923), "owner-h")
	e, _, err := repo.EnforceAccount(ctx, mod, EnforceParams{CaseID: open.ID, Kind: EnforceRestrictPosting, Days: 7, RuleCode: "SPAM_LINKS",
		Note: "for us", Message: "for you", IdempotencyKey: "enforce-history-012345", Now: enfIT0.Add(3 * time.Minute)})
	if err != nil || e.Message != "for you" {
		t.Fatalf("enforce = %+v %v", e, err)
	}
	if mine, err := repo.MyEnforcements(ctx, "owner-h"); err != nil || len(mine) != 1 || mine[0].Message != "for you" || mine[0].Note != "for us" {
		t.Fatalf("mine = %+v %v", mine, err)
	}

	h, err := repo.AccountHistory(ctx, open)
	if err != nil || len(h) != 2 {
		t.Fatalf("history = %+v %v", h, err)
	}
	if h[0].Kind != EnforceRestrictPosting || h[0].DecidedBy != mod.UID || !h[0].DecidedAt.Equal(enfIT0.Add(3*time.Minute)) || h[0].ExpiresAt.IsZero() {
		t.Errorf("newest = %+v", h[0])
	}
	if h[1].Kind != "" || h[1].CaseID != first.ID || !h[1].DecidedAt.Equal(enfIT0.Add(time.Minute)) {
		t.Errorf("dismissed = %+v", h[1])
	}
	if h, err = repo.AccountHistory(ctx, first); err != nil || len(h) != 1 || h[0].Kind == "" {
		t.Fatalf("seen from the dismissed case itself = %+v %v", h, err)
	}
	if h, err = repo.AccountHistory(ctx, Case{TargetType: TargetPost, TargetOwnerID: deletedAccount}); err != nil || h != nil {
		t.Fatalf("a deleted account = %+v %v", h, err)
	}
}

// A case closes as "the account was acted on" only when it was, and then it is no dismissal in the account's history.
func TestResolveCase_AccountEnforced(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	cs, mod := claimedCase(t, repo, pidN(941), "owner-e")
	p := ResolveCaseParams{ID: cs.ID, Expected: cs.Version, Action: CaseActionEnforced, RuleCode: "SPAM", IdempotencyKey: "resolve-enforced-01", Now: enfIT0.Add(2 * time.Minute)}
	if _, err := repo.ResolveCase(ctx, mod, p); !errors.Is(err, ErrCaseState) {
		t.Fatalf("closed as enforced without an enforcement: %v", err)
	}
	if _, _, err := repo.EnforceAccount(ctx, mod, EnforceParams{CaseID: cs.ID, Kind: EnforceWarn, RuleCode: "SPAM", IdempotencyKey: "enforce-enforced-01", Now: enfIT0.Add(time.Minute)}); err != nil {
		t.Fatal(err)
	}
	res, err := repo.ResolveCase(ctx, mod, p)
	if err != nil || res.Case.State != CaseStateActioned || res.Case.Resolution != CaseActionEnforced || res.ReportsResolved != 1 {
		t.Fatalf("enforced = %+v %v", res, err)
	}
	if again, err := repo.ResolveCase(ctx, mod, p); err != nil || !again.Replay {
		t.Fatalf("retry = %+v %v", again, err)
	}
	d, err := repo.GetCase(ctx, cs.ID)
	if err != nil || d.Reports[0].Resolution != ResolutionEnforced {
		t.Fatalf("reports = %+v %v", d.Reports, err)
	}
	h, err := repo.AccountHistory(ctx, Case{TargetType: TargetPost, TargetOwnerID: "owner-e"})
	if err != nil || len(h) != 1 || h[0].Kind != EnforceWarn {
		t.Fatalf("history = %+v %v", h, err)
	}
}

// The account's live restrictions are rebuilt from its decisions on every change. With more decisions than one read returns,
// the newest are the ones that count: an old warning must not push a live restriction out of the summary.
func TestRestrictions_ManyOldDecisionsKeepTheLiveOne(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	for i := range MaxMyEnforcements { // ids that sort before any other
		e := Enforcement{UID: "owner-busy", Kind: EnforceWarn, RuleCode: "SPAM", CreatedAt: enfIT0.Add(-time.Duration(i+1) * 24 * time.Hour), Appeal: AppealNone}
		if _, err := repo.enforcementRef(fmt.Sprintf("0%031d", i)).Set(ctx, toEnforcementDoc(e)); err != nil {
			t.Fatal(err)
		}
	}
	cs, mod := claimedCase(t, repo, pidN(909), "owner-busy")
	for i, p := range []EnforceParams{{Kind: EnforceRestrictPosting, Days: 7}, {Kind: EnforceWarn}} {
		p.CaseID, p.RuleCode, p.Now = cs.ID, "SPAM", enfIT0.Add(time.Duration(i+1)*time.Minute)
		p.IdempotencyKey = fmt.Sprintf("enforce-many-old-%04d", i)
		if _, _, err := repo.EnforceAccount(ctx, mod, p); err != nil {
			t.Fatal(err)
		}
	}
	if r, err := repo.Restrictions(ctx, "owner-busy"); err != nil || !r.Posting(enfIT0.Add(time.Hour)) {
		t.Fatalf("restrictions = %+v, %v; the later warning lifted a live posting restriction", r, err)
	}
}
