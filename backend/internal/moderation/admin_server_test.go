package moderation

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	moderationv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

// adminStaff is a StaffStore whose roles are a map; only StaffRole is used by the admin server.
type adminStaff struct {
	StaffStore
	roles map[string]StaffRole
	err   error
}

func (s adminStaff) StaffRole(_ context.Context, uid string) (StaffRole, error) {
	return s.roles[uid], s.err
}

// fakeCases is an in-memory CaseStore applying the real transitions (the Firestore version is in the integration test).
type fakeCases struct {
	c        Case
	reports  []Report
	resolved []ResolveCaseParams
	listed   []CaseFilter
	err      error

	history    []HistoryEntry
	historyErr error
}

func (f *fakeCases) AccountHistory(context.Context, Case) ([]HistoryEntry, error) {
	return f.history, f.historyErr
}

func (f *fakeCases) ListCases(_ context.Context, fl CaseFilter, _ int, _ string) (CasePage, error) {
	f.listed = append(f.listed, fl)
	return CasePage{Cases: []Case{f.c}}, f.err
}

func (f *fakeCases) GetCase(_ context.Context, id string) (CaseDetail, error) {
	if id != f.c.ID {
		return CaseDetail{}, ErrCaseNotFound
	}
	return CaseDetail{Case: f.c, Reports: f.reports}, nil
}

func (f *fakeCases) ClaimCase(_ context.Context, a Actor, _ string, v int64, now time.Time) (Case, error) {
	if v != f.c.Version {
		return f.c, ErrCaseVersion
	}
	c, err := f.c.claim(a, now)
	if err == nil {
		f.c = c
	}
	return c, err
}

func (f *fakeCases) ReleaseCase(_ context.Context, a Actor, _ string, v int64, now time.Time) (Case, error) {
	if v != f.c.Version {
		return f.c, ErrCaseVersion
	}
	c, err := f.c.release(a, now)
	if err == nil {
		f.c = c
	}
	return c, err
}

func (f *fakeCases) ResolveCase(_ context.Context, a Actor, p ResolveCaseParams) (ResolveCaseResult, error) {
	f.resolved = append(f.resolved, p)
	if f.err != nil {
		return ResolveCaseResult{}, f.err
	}
	if f.c.LastIdempotencyKey == p.IdempotencyKey && !f.c.State.Open() {
		return ResolveCaseResult{Case: f.c, Replay: true}, nil
	}
	c, err := f.c.resolve(a, p.Action, p.RuleCode, p.IdempotencyKey, p.Now)
	if err != nil {
		return ResolveCaseResult{}, err
	}
	f.c = c
	return ResolveCaseResult{Case: c, ReportsResolved: 1}, nil
}

type fakeTakedown struct{ calls, answers []string }

func (f *fakeTakedown) Takedown(_ context.Context, id string, _ time.Time) (posts.ModerationResult, error) {
	f.calls = append(f.calls, id)
	return posts.ModerationResult{}, nil
}

// AnswerDeleted fails: a takedown stands whatever the Full Story step does.
func (f *fakeTakedown) AnswerDeleted(_ context.Context, id string) (int, error) {
	f.answers = append(f.answers, id)
	return 0, errors.New("firestore is down")
}

var adminNow = time.Date(2026, 12, 2, 0, 0, 0, 0, time.UTC)

func newAdminFixture() (*AdminServer, *fakeCases, *fakeTakedown, *memAuditLog) {
	cs := &fakeCases{c: Case{ID: CaseID(TargetPost, "1000000000000000001"), TargetType: TargetPost, TargetID: "1000000000000000001", State: CaseStatePending, Version: 1}}
	cs.reports = []Report{{ID: "r1", ReporterID: "reporter-1", Reason: ReasonSpam, Status: StatusOpen, CreatedAt: adminNow}}
	td := &fakeTakedown{}
	al := &memAuditLog{}
	s := NewAdminServer(AdminDeps{
		Staff: adminStaff{roles: map[string]StaffRole{"mod": RolePlatformModerator, "admin": RoleAdmin}},
		Cases: cs, Audit: al, Posts: td, Answers: td, Now: func() time.Time { return adminNow },
		ReauthMaxAge: 8 * time.Hour,
	})
	return s, cs, td, al
}

// memAuditLog is a minimal AuditLog.
type memAuditLog struct{ entries []AuditEntry }

func (m *memAuditLog) AppendAudit(_ context.Context, e AuditEntry) (AuditEntry, error) {
	m.entries = append(m.entries, e)
	return e, nil
}

func (m *memAuditLog) ListAudit(_ context.Context, _ TargetType, _ string, _ int) ([]AuditEntry, error) {
	return m.entries, nil
}

// as is uid signed in a minute before adminNow, recent enough for every staff decision.
func as(uid string) context.Context {
	return signedInAt(uid, adminNow.Add(-time.Minute))
}

// signedInAt is uid with the given sign-in time (the ID token's auth_time).
func signedInAt(uid string, at time.Time) context.Context {
	return authn.WithClaims(context.Background(), authn.Claims{UID: uid, SignInProvider: authn.SignInProviderGoogle, AuthTime: at})
}

// conflictOf is a MODERATION_CONFLICT error's metadata["conflict"] ("" for any other error).
func conflictOf(err error) string {
	var ae *apierr.Error
	if errors.As(err, &ae) && ae.Reason == commonv1.ErrorReason_ERROR_REASON_MODERATION_CONFLICT {
		return ae.Metadata["conflict"]
	}
	return ""
}

func codeOf(err error) connect.Code {
	var ae *apierr.Error
	if errors.As(err, &ae) {
		return ae.Code
	}
	var ce *connect.Error
	if errors.As(err, &ce) {
		return ce.Code()
	}
	return connect.CodeUnknown
}

func TestAdmin_EveryRPCRefusesNonStaffAndAnonymous(t *testing.T) {
	s, cs, td, _ := newAdminFixture()
	id := cs.c.ID
	calls := map[string]func(ctx context.Context) error{
		"ListCases": func(ctx context.Context) error {
			_, err := s.ListCases(ctx, connect.NewRequest(&moderationv1.ListCasesRequest{State: moderationv1.CaseState_CASE_STATE_PENDING}))
			return err
		},
		"GetCase": func(ctx context.Context) error {
			_, err := s.GetCase(ctx, connect.NewRequest(&moderationv1.GetCaseRequest{CaseId: id}))
			return err
		},
		"ClaimCase": func(ctx context.Context) error {
			_, err := s.ClaimCase(ctx, connect.NewRequest(&moderationv1.ClaimCaseRequest{CaseId: id, ExpectedVersion: 1}))
			return err
		},
		"ReleaseCase": func(ctx context.Context) error {
			_, err := s.ReleaseCase(ctx, connect.NewRequest(&moderationv1.ReleaseCaseRequest{CaseId: id, ExpectedVersion: 1}))
			return err
		},
		"ResolveCase": func(ctx context.Context) error {
			_, err := s.ResolveCase(ctx, connect.NewRequest(&moderationv1.ResolveCaseRequest{CaseId: id, ExpectedVersion: 1,
				Action: moderationv1.CaseAction_CASE_ACTION_TAKEDOWN_CONTENT, RuleCode: "SPAM", IdempotencyKey: "key-0123456789abcdef"}))
			return err
		},
	}
	for name, call := range calls {
		if got := codeOf(call(as("regular-user"))); got != connect.CodePermissionDenied {
			t.Errorf("%s as a regular user = %v, want PermissionDenied", name, got)
		}
		if got := codeOf(call(context.Background())); got != connect.CodeUnauthenticated {
			t.Errorf("%s anonymous = %v, want Unauthenticated", name, got)
		}
	}
	if len(td.calls) != 0 || len(cs.resolved) != 0 || len(cs.listed) != 0 || cs.c.State != CaseStatePending {
		t.Fatalf("a refused call reached the store: takedowns=%v resolved=%v listed=%v state=%s", td.calls, cs.resolved, cs.listed, cs.c.State)
	}
}

func TestAdmin_GetStaffRole(t *testing.T) {
	s, _, _, _ := newAdminFixture()
	for uid, want := range map[string]moderationv1.StaffRole{
		"regular-user": moderationv1.StaffRole_STAFF_ROLE_NONE,
		"mod":          moderationv1.StaffRole_STAFF_ROLE_PLATFORM_MODERATOR,
		"admin":        moderationv1.StaffRole_STAFF_ROLE_ADMIN,
	} {
		res, err := s.GetStaffRole(as(uid), connect.NewRequest(&moderationv1.GetStaffRoleRequest{}))
		if err != nil || res.Msg.GetRole() != want {
			t.Errorf("GetStaffRole(%s) = %v %v, want %v", uid, res, err, want)
		}
	}
	if _, err := s.GetStaffRole(context.Background(), connect.NewRequest(&moderationv1.GetStaffRoleRequest{})); codeOf(err) != connect.CodeUnauthenticated {
		t.Errorf("anonymous GetStaffRole = %v", err)
	}
}

func TestAdmin_ReporterIDsGoToAdminsOnly(t *testing.T) {
	s, cs, _, _ := newAdminFixture()
	for uid, want := range map[string]string{"mod": "", "admin": "reporter-1"} {
		res, err := s.GetCase(as(uid), connect.NewRequest(&moderationv1.GetCaseRequest{CaseId: cs.c.ID}))
		if err != nil {
			t.Fatal(err)
		}
		if got := res.Msg.GetReports()[0].GetReporterId(); got != want {
			t.Errorf("%s sees reporter id %q, want %q", uid, got, want)
		}
	}
}

func TestAdmin_ListCasesValidates(t *testing.T) {
	s, cs, _, _ := newAdminFixture()
	if _, err := s.ListCases(as("mod"), connect.NewRequest(&moderationv1.ListCasesRequest{})); codeOf(err) != connect.CodeInvalidArgument {
		t.Errorf("no state = %v", err)
	}
	if _, err := s.ListCases(as("mod"), connect.NewRequest(&moderationv1.ListCasesRequest{State: moderationv1.CaseState_CASE_STATE_PENDING,
		Severity: moderationv1.CaseSeverity(99)})); codeOf(err) != connect.CodeInvalidArgument {
		t.Errorf("bad severity = %v", err)
	}
	res, err := s.ListCases(as("mod"), connect.NewRequest(&moderationv1.ListCasesRequest{State: moderationv1.CaseState_CASE_STATE_PENDING,
		TargetType: moderationv1.ReportTargetType_REPORT_TARGET_TYPE_POST, Severity: moderationv1.CaseSeverity_CASE_SEVERITY_URGENT}))
	if err != nil || len(res.Msg.GetCases()) != 1 {
		t.Fatalf("list = %v %v", res, err)
	}
	if got := cs.listed[len(cs.listed)-1]; got != (CaseFilter{State: CaseStatePending, TargetType: TargetPost, Severity: SeverityUrgent}) {
		t.Errorf("filter = %+v", got)
	}
}

func resolveReq(id string, v int64, action moderationv1.CaseAction, key string) *connect.Request[moderationv1.ResolveCaseRequest] {
	return connect.NewRequest(&moderationv1.ResolveCaseRequest{CaseId: id, ExpectedVersion: v, Action: action, RuleCode: "SPAM_LINKS", IdempotencyKey: key})
}

func TestAdmin_ClaimThenTakedownThenReplay(t *testing.T) {
	s, cs, td, _ := newAdminFixture()
	ctx := as("mod")
	key := "resolve-key-0123456789"
	// Resolving without a claim is refused before any takedown.
	if _, err := s.ResolveCase(ctx, resolveReq(cs.c.ID, 1, moderationv1.CaseAction_CASE_ACTION_TAKEDOWN_CONTENT, key)); codeOf(err) != connect.CodeFailedPrecondition {
		t.Fatalf("unclaimed resolve = %v", err)
	}
	if len(td.calls) != 0 {
		t.Fatal("takedown ran without a claim")
	}
	cl, err := s.ClaimCase(ctx, connect.NewRequest(&moderationv1.ClaimCaseRequest{CaseId: cs.c.ID, ExpectedVersion: 1}))
	if err != nil || cl.Msg.GetCase().GetClaimedBy() != "mod" {
		t.Fatalf("claim = %v %v", cl, err)
	}
	// Another moderator cannot claim it, and a stale version is a conflict.
	if _, err := s.ClaimCase(as("admin"), connect.NewRequest(&moderationv1.ClaimCaseRequest{CaseId: cs.c.ID, ExpectedVersion: 2})); codeOf(err) != connect.CodeFailedPrecondition || conflictOf(err) != "claimed" {
		t.Fatalf("second claimant = %v", err)
	}
	if _, err := s.ResolveCase(ctx, resolveReq(cs.c.ID, 1, moderationv1.CaseAction_CASE_ACTION_TAKEDOWN_CONTENT, key)); codeOf(err) != connect.CodeAborted || conflictOf(err) != "changed" {
		t.Fatalf("stale version = %v", err)
	}
	res, err := s.ResolveCase(ctx, resolveReq(cs.c.ID, 2, moderationv1.CaseAction_CASE_ACTION_TAKEDOWN_CONTENT, key))
	if err != nil || res.Msg.GetCase().GetState() != moderationv1.CaseState_CASE_STATE_ACTIONED {
		t.Fatalf("resolve = %v %v", res, err)
	}
	if len(td.calls) != 1 || td.calls[0] != "1000000000000000001" || len(td.answers) != 1 || td.answers[0] != td.calls[0] {
		t.Fatalf("takedowns = %v, taken out of their Full Story = %v", td.calls, td.answers)
	}
	// A retry with the same key replays: no second takedown, same case.
	if _, err := s.ResolveCase(ctx, resolveReq(cs.c.ID, 2, moderationv1.CaseAction_CASE_ACTION_TAKEDOWN_CONTENT, key)); err != nil {
		t.Fatalf("replay = %v", err)
	}
	if len(td.calls) != 1 {
		t.Fatalf("replay took the post down again: %v", td.calls)
	}
}

// The log line of a decision keeps "severity" for the level: Cloud Logging takes that key out of the payload, so a case
// severity under it reaches neither the metric nor the urgent-case alert.
func TestAdmin_ResolveLogsCaseSeverityUnderItsOwnKey(t *testing.T) {
	var buf bytes.Buffer
	prev := slog.Default()
	slog.SetDefault(slog.New(slog.NewJSONHandler(&buf, nil)))
	t.Cleanup(func() { slog.SetDefault(prev) })
	s, cs, _, _ := newAdminFixture()
	cs.c.Severity = SeverityUrgent
	ctx := as("mod")
	if _, err := s.ClaimCase(ctx, connect.NewRequest(&moderationv1.ClaimCaseRequest{CaseId: cs.c.ID, ExpectedVersion: 1})); err != nil {
		t.Fatal(err)
	}
	if _, err := s.ResolveCase(ctx, resolveReq(cs.c.ID, 2, moderationv1.CaseAction_CASE_ACTION_DISMISS, "resolve-key-0123456789")); err != nil {
		t.Fatal(err)
	}
	for line := range strings.Lines(buf.String()) {
		if !strings.Contains(line, "moderation_case_resolved") {
			continue
		}
		var m map[string]any
		if err := json.Unmarshal([]byte(line), &m); err != nil {
			t.Fatal(err)
		}
		if _, ok := m["severity"]; ok || m["case_severity"] != string(SeverityUrgent) {
			t.Errorf("line = %s, want case_severity %q and no severity attribute", line, SeverityUrgent)
		}
		return
	}
	t.Fatalf("no moderation_case_resolved line: %s", buf.String())
}

func TestAdmin_ResolveValidation(t *testing.T) {
	s, cs, td, _ := newAdminFixture()
	ctx := as("mod")
	if _, err := s.ClaimCase(ctx, connect.NewRequest(&moderationv1.ClaimCaseRequest{CaseId: cs.c.ID, ExpectedVersion: 1})); err != nil {
		t.Fatal(err)
	}
	good := "resolve-key-0123456789"
	for name, req := range map[string]*moderationv1.ResolveCaseRequest{
		"bad case id":  {CaseId: "x", ExpectedVersion: 2, Action: moderationv1.CaseAction_CASE_ACTION_DISMISS, RuleCode: "OK", IdempotencyKey: good},
		"no action":    {CaseId: cs.c.ID, ExpectedVersion: 2, RuleCode: "OK", IdempotencyKey: good},
		"bad rule":     {CaseId: cs.c.ID, ExpectedVersion: 2, Action: moderationv1.CaseAction_CASE_ACTION_DISMISS, RuleCode: "lower case", IdempotencyKey: good},
		"no rule":      {CaseId: cs.c.ID, ExpectedVersion: 2, Action: moderationv1.CaseAction_CASE_ACTION_DISMISS, IdempotencyKey: good},
		"short key":    {CaseId: cs.c.ID, ExpectedVersion: 2, Action: moderationv1.CaseAction_CASE_ACTION_DISMISS, RuleCode: "OK", IdempotencyKey: "short"},
		"control note": {CaseId: cs.c.ID, ExpectedVersion: 2, Action: moderationv1.CaseAction_CASE_ACTION_DISMISS, RuleCode: "OK", IdempotencyKey: good, Note: "a\x00b"},
	} {
		if _, err := s.ResolveCase(ctx, connect.NewRequest(req)); codeOf(err) != connect.CodeInvalidArgument {
			t.Errorf("%s = %v, want InvalidArgument", name, err)
		}
	}
	if len(cs.resolved) != 0 || len(td.calls) != 0 {
		t.Fatalf("an invalid request reached the store: %v %v", cs.resolved, td.calls)
	}
}

func TestAdmin_TakedownIsForPostsOnly(t *testing.T) {
	s, cs, td, _ := newAdminFixture()
	cs.c = Case{ID: CaseID(TargetAccount, "u-1"), TargetType: TargetAccount, TargetID: "u-1", State: CaseStatePending, Version: 1}
	ctx := as("mod")
	if _, err := s.ClaimCase(ctx, connect.NewRequest(&moderationv1.ClaimCaseRequest{CaseId: cs.c.ID, ExpectedVersion: 1})); err != nil {
		t.Fatal(err)
	}
	if _, err := s.ResolveCase(ctx, resolveReq(cs.c.ID, 2, moderationv1.CaseAction_CASE_ACTION_TAKEDOWN_CONTENT, "resolve-key-0123456789")); codeOf(err) != connect.CodeInvalidArgument {
		t.Fatalf("account takedown = %v", err)
	}
	if len(td.calls) != 0 {
		t.Fatal("an account case reached the post takedown")
	}
	if _, err := s.ResolveCase(ctx, resolveReq(cs.c.ID, 2, moderationv1.CaseAction_CASE_ACTION_DISMISS, "resolve-key-0123456789")); err != nil {
		t.Fatalf("account dismiss = %v", err)
	}
}

// When the case write fails after the takedown applied, the takedown is still on the audit log.
func TestAdmin_TakedownAuditedWhenCaseWriteFails(t *testing.T) {
	s, cs, td, al := newAdminFixture()
	ctx := as("mod")
	if _, err := s.ClaimCase(ctx, connect.NewRequest(&moderationv1.ClaimCaseRequest{CaseId: cs.c.ID, ExpectedVersion: 1})); err != nil {
		t.Fatal(err)
	}
	cs.err = ErrCaseVersion
	if _, err := s.ResolveCase(ctx, resolveReq(cs.c.ID, 2, moderationv1.CaseAction_CASE_ACTION_TAKEDOWN_CONTENT, "resolve-key-0123456789")); codeOf(err) != connect.CodeAborted {
		t.Fatalf("resolve = %v", err)
	}
	if len(td.calls) != 1 || len(al.entries) != 1 || al.entries[0].Action != AuditEnforcement || al.entries[0].Actor.UID != "mod" ||
		al.entries[0].IdempotencyKey != "resolve-takedown|resolve-key-0123456789" {
		t.Fatalf("takedowns=%v audit=%+v", td.calls, al.entries)
	}
}

func TestAdmin_ReleaseByAdminAndConflictMapping(t *testing.T) {
	s, cs, _, _ := newAdminFixture()
	if _, err := s.ClaimCase(as("mod"), connect.NewRequest(&moderationv1.ClaimCaseRequest{CaseId: cs.c.ID, ExpectedVersion: 1})); err != nil {
		t.Fatal(err)
	}
	res, err := s.ReleaseCase(as("admin"), connect.NewRequest(&moderationv1.ReleaseCaseRequest{CaseId: cs.c.ID, ExpectedVersion: 2}))
	if err != nil || res.Msg.GetCase().GetState() != moderationv1.CaseState_CASE_STATE_PENDING || res.Msg.GetCase().GetClaimedBy() != "" {
		t.Fatalf("admin release = %v %v", res, err)
	}
	if _, err := s.GetCase(as("mod"), connect.NewRequest(&moderationv1.GetCaseRequest{CaseId: CaseID(TargetPost, "nope")})); codeOf(err) != connect.CodeNotFound {
		t.Fatalf("missing case = %v", err)
	}
}

// The account's earlier decisions come with the case. The caller learns which are their own; another moderator is never
// named, and a dismissed report has no enforcement kind and no appeal.
func TestAdmin_GetCaseTellsTheAccountsHistory(t *testing.T) {
	s, cs, _, _ := newAdminFixture()
	cs.history = []HistoryEntry{
		{Kind: EnforceWarn, RuleCode: "HARASSMENT", DecidedAt: adminNow.Add(-time.Hour), DecidedBy: "mod-b", Appeal: AppealUpheld, CaseID: "c1"},
		{RuleCode: "NONE", DecidedAt: adminNow.Add(-2 * time.Hour), DecidedBy: "mod", CaseID: "c2"},
	}
	res, err := s.GetCase(as("mod"), connect.NewRequest(&moderationv1.GetCaseRequest{CaseId: cs.c.ID}))
	if err != nil {
		t.Fatal(err)
	}
	h := res.Msg.GetAccountHistory()
	if len(h) != 2 || h[0].GetEnforcementKind() != moderationv1.EnforcementKind_ENFORCEMENT_KIND_WARN || h[0].GetDecidedByYou() ||
		h[0].GetAppealState() != moderationv1.AppealState_APPEAL_STATE_UPHELD || h[0].GetRuleCode() != "HARASSMENT" {
		t.Fatalf("history = %v", h)
	}
	if h[1].GetEnforcementKind() != moderationv1.EnforcementKind_ENFORCEMENT_KIND_UNSPECIFIED || !h[1].GetDecidedByYou() ||
		h[1].GetAppealState() != moderationv1.AppealState_APPEAL_STATE_UNSPECIFIED {
		t.Fatalf("dismissed = %v", h[1])
	}
	if strings.Contains(res.Msg.String(), "mod-b") {
		t.Fatalf("another moderator is named: %v", res.Msg)
	}
	cs.historyErr = errors.New("unavailable")
	if _, err := s.GetCase(as("mod"), connect.NewRequest(&moderationv1.GetCaseRequest{CaseId: cs.c.ID})); err == nil {
		t.Fatal("a failed history read looked like a clean account")
	}
}

type lockdownTakedown struct {
	fakeTakedown
	reasons []string
}

func (f *lockdownTakedown) SetPostLockdown(_ context.Context, _ string, _ bool, reason string, _ time.Time) error {
	f.reasons = append(f.reasons, reason)
	return nil
}

// The reason is stored on the post every reader loads, so it is bounded and cleaned like a moderator's note.
func TestSetContentLockdown_ReasonIsBounded(t *testing.T) {
	s, _, _, _ := newAdminFixture()
	td := &lockdownTakedown{}
	s.d.Posts = td
	lock := func(reason string) error {
		_, err := s.SetContentLockdown(as("admin"), connect.NewRequest(&moderationv1.SetContentLockdownRequest{
			IdempotencyKey: "key-0123456789abcdef", PostId: "1000000000000000001", Locked: true, Reason: reason,
		}))
		return err
	}
	if err := lock(strings.Repeat("x", MaxNoteRunes+1)); connect.CodeOf(err) != connect.CodeInvalidArgument && !strings.Contains(err.Error(), "reason") {
		t.Errorf("an over-long reason = %v, want a validation error", err)
	}
	if err := lock("  spreading fast  "); err != nil || len(td.reasons) != 1 || td.reasons[0] != "spreading fast" {
		t.Errorf("stored %q, %v", td.reasons, err)
	}
}
