package moderation

import (
	"context"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"

	moderationv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1"
)

type fakeEnforcements struct {
	mine     []Enforcement
	appealed []string
	enforced []EnforceParams
	decided  []AppealDecision
	err      error
}

func (f *fakeEnforcements) MyEnforcements(context.Context, string) ([]Enforcement, error) {
	return f.mine, f.err
}

func (f *fakeEnforcements) SubmitAppeal(_ context.Context, uid, id, text, _ string, now time.Time) (Enforcement, error) {
	f.appealed = append(f.appealed, text)
	if f.err != nil {
		return Enforcement{}, f.err
	}
	return Enforcement{ID: id, UID: uid, Kind: EnforceWarn, Appeal: AppealPending, AppealedAt: now}, nil
}

func (f *fakeEnforcements) EnforceAccount(_ context.Context, a Actor, p EnforceParams) (Enforcement, bool, error) {
	f.enforced = append(f.enforced, p)
	if f.err != nil {
		return Enforcement{}, false, f.err
	}
	return Enforcement{ID: "e", UID: "subject", Kind: p.Kind, IssuedBy: a.UID, Note: p.Note}, false, nil
}

func (f *fakeEnforcements) ListAppeals(context.Context, int, string) (AppealPage, error) {
	return AppealPage{Appeals: f.mine}, f.err
}

func (f *fakeEnforcements) ResolveAppeal(_ context.Context, _ Actor, id string, d AppealDecision, _ string, _ time.Time) (Enforcement, error) {
	f.decided = append(f.decided, d)
	return Enforcement{ID: id}, f.err
}

const enfID = "0123456789abcdef0123456789abcdef"

func TestMyEnforcements_SubjectViewHidesStaffDetails(t *testing.T) {
	f := &fakeEnforcements{mine: []Enforcement{{ID: enfID, UID: "u", Kind: EnforceRestrictPosting, RuleCode: "SPAM", Note: "internal",
		IssuedBy: "mod-1", CaseID: "c", CreatedAt: enfT0, ExpiresAt: enfT0.Add(time.Hour), Appeal: AppealNone, TargetType: TargetPost, TargetID: "1"}}}
	s := NewServer(nil, nil).WithEnforcements(f, func() time.Time { return enfT0 })
	res, err := s.GetMyEnforcements(as("u"), connect.NewRequest(&moderationv1.GetMyEnforcementsRequest{}))
	if err != nil || len(res.Msg.GetEnforcements()) != 1 {
		t.Fatalf("mine = %v %v", res, err)
	}
	e := res.Msg.GetEnforcements()[0]
	if !e.GetActive() || e.GetKind() != moderationv1.EnforcementKind_ENFORCEMENT_KIND_RESTRICT_POSTING || e.GetRuleCode() != "SPAM" ||
		e.GetTargetType() != moderationv1.ReportTargetType_REPORT_TARGET_TYPE_POST {
		t.Fatalf("enforcement = %v", e)
	}
	if _, err := s.GetMyEnforcements(context.Background(), connect.NewRequest(&moderationv1.GetMyEnforcementsRequest{})); codeOf(err) != connect.CodeUnauthenticated {
		t.Fatalf("anonymous = %v", err)
	}
}

func TestSubmitAppeal_Validates(t *testing.T) {
	f := &fakeEnforcements{}
	s := NewServer(nil, nil).WithEnforcements(f, func() time.Time { return enfT0 })
	key := "appeal-key-0123456789"
	for name, req := range map[string]*moderationv1.SubmitAppealRequest{
		"empty text":   {EnforcementId: enfID, Text: "   ", IdempotencyKey: key},
		"control char": {EnforcementId: enfID, Text: "a\x07b", IdempotencyKey: key},
		"too long":     {EnforcementId: enfID, Text: strings.Repeat("a", MaxAppealLen+1), IdempotencyKey: key},
		"bad key":      {EnforcementId: enfID, Text: "ok", IdempotencyKey: "short"},
	} {
		if _, err := s.SubmitAppeal(as("u"), connect.NewRequest(req)); codeOf(err) != connect.CodeInvalidArgument {
			t.Errorf("%s = %v", name, err)
		}
	}
	if _, err := s.SubmitAppeal(as("u"), connect.NewRequest(&moderationv1.SubmitAppealRequest{EnforcementId: "nope", Text: "ok", IdempotencyKey: key})); codeOf(err) != connect.CodeNotFound {
		t.Errorf("malformed id = %v", err)
	}
	if len(f.appealed) != 0 {
		t.Fatalf("an invalid appeal reached the store: %v", f.appealed)
	}
	res, err := s.SubmitAppeal(as("u"), connect.NewRequest(&moderationv1.SubmitAppealRequest{EnforcementId: enfID, Text: "  I was quoting it to report it  ", IdempotencyKey: key}))
	if err != nil || res.Msg.GetEnforcement().GetAppealState() != moderationv1.AppealState_APPEAL_STATE_PENDING || f.appealed[0] != "I was quoting it to report it" {
		t.Fatalf("appeal = %v %v %v", res, err, f.appealed)
	}
	f.err = ErrAppealState
	if _, err := s.SubmitAppeal(as("u"), connect.NewRequest(&moderationv1.SubmitAppealRequest{EnforcementId: enfID, Text: "again", IdempotencyKey: key})); codeOf(err) != connect.CodeFailedPrecondition {
		t.Fatalf("second appeal = %v", err)
	}
	f.err = ErrEnforcementNotFound
	if _, err := s.SubmitAppeal(as("u"), connect.NewRequest(&moderationv1.SubmitAppealRequest{EnforcementId: enfID, Text: "x", IdempotencyKey: key})); codeOf(err) != connect.CodeNotFound {
		t.Fatalf("someone else's = %v", err)
	}
}

func adminWithEnforcements(f *fakeEnforcements) *AdminServer {
	s, _, _, _ := newAdminFixture()
	s.d.Enforcements = f
	return s
}

func TestEnforceAccount_RBACAndValidation(t *testing.T) {
	f := &fakeEnforcements{}
	s := adminWithEnforcements(f)
	id := CaseID(TargetPost, "1000000000000000001")
	key := "enforce-key-0123456789"
	ok := &moderationv1.EnforceAccountRequest{CaseId: id, Kind: moderationv1.EnforcementKind_ENFORCEMENT_KIND_RESTRICT_POSTING, DurationDays: 7, RuleCode: "SPAM", IdempotencyKey: key}
	if _, err := s.EnforceAccount(as("regular-user"), connect.NewRequest(ok)); codeOf(err) != connect.CodePermissionDenied {
		t.Fatalf("non-staff = %v", err)
	}
	for name, req := range map[string]*moderationv1.EnforceAccountRequest{
		"ban from the console": {CaseId: id, Kind: moderationv1.EnforcementKind_ENFORCEMENT_KIND_BAN, RuleCode: "X", IdempotencyKey: key},
		"no kind":              {CaseId: id, RuleCode: "X", IdempotencyKey: key},
		"bad duration":         {CaseId: id, Kind: moderationv1.EnforcementKind_ENFORCEMENT_KIND_RESTRICT_POSTING, DurationDays: 2, RuleCode: "X", IdempotencyKey: key},
		"warn with duration":   {CaseId: id, Kind: moderationv1.EnforcementKind_ENFORCEMENT_KIND_WARN, DurationDays: 1, RuleCode: "X", IdempotencyKey: key},
		"bad rule":             {CaseId: id, Kind: moderationv1.EnforcementKind_ENFORCEMENT_KIND_WARN, RuleCode: "x y", IdempotencyKey: key},
		"bad case":             {CaseId: "x", Kind: moderationv1.EnforcementKind_ENFORCEMENT_KIND_WARN, RuleCode: "X", IdempotencyKey: key},
	} {
		if _, err := s.EnforceAccount(as("mod"), connect.NewRequest(req)); codeOf(err) != connect.CodeInvalidArgument {
			t.Errorf("%s = %v", name, err)
		}
	}
	if len(f.enforced) != 0 {
		t.Fatalf("an invalid request reached the store: %v", f.enforced)
	}
	res, err := s.EnforceAccount(as("mod"), connect.NewRequest(ok))
	if err != nil || res.Msg.GetEnforcement().GetIssuedBy() != "mod" || f.enforced[0].Days != 7 {
		t.Fatalf("enforce = %v %v", res, err)
	}
	f.err = ErrCaseState
	if _, err := s.EnforceAccount(as("mod"), connect.NewRequest(ok)); codeOf(err) != connect.CodeFailedPrecondition {
		t.Fatalf("without a claim = %v", err)
	}
	f.err = ErrOwnDecision
	if _, err := s.EnforceAccount(as("mod"), connect.NewRequest(ok)); codeOf(err) != connect.CodePermissionDenied {
		t.Fatalf("against yourself = %v", err)
	}
}

func TestResolveAppeal_Validation(t *testing.T) {
	f := &fakeEnforcements{}
	s := adminWithEnforcements(f)
	if _, err := s.ResolveAppeal(as("regular-user"), connect.NewRequest(&moderationv1.ResolveAppealRequest{EnforcementId: enfID,
		Decision: moderationv1.AppealDecision_APPEAL_DECISION_OVERTURN})); codeOf(err) != connect.CodePermissionDenied {
		t.Fatalf("non-staff = %v", err)
	}
	if _, err := s.ResolveAppeal(as("mod"), connect.NewRequest(&moderationv1.ResolveAppealRequest{EnforcementId: enfID})); codeOf(err) != connect.CodeInvalidArgument {
		t.Fatalf("no decision = %v", err)
	}
	if _, err := s.ResolveAppeal(as("mod"), connect.NewRequest(&moderationv1.ResolveAppealRequest{EnforcementId: enfID,
		Decision: moderationv1.AppealDecision_APPEAL_DECISION_OVERTURN})); err != nil || f.decided[0] != AppealOverturn {
		t.Fatalf("overturn = %v %v", err, f.decided)
	}
	for err, want := range map[error]connect.Code{ErrOwnDecision: connect.CodePermissionDenied, ErrBanNeedsOperator: connect.CodeFailedPrecondition,
		ErrAppealState: connect.CodeFailedPrecondition, ErrEnforcementNotFound: connect.CodeNotFound} {
		f.err = err
		if _, got := s.ResolveAppeal(as("mod"), connect.NewRequest(&moderationv1.ResolveAppealRequest{EnforcementId: enfID,
			Decision: moderationv1.AppealDecision_APPEAL_DECISION_UPHOLD})); codeOf(got) != want {
			t.Errorf("%v -> %v, want %v", err, codeOf(got), want)
		}
	}
	if _, err := s.ListAppeals(as("regular-user"), connect.NewRequest(&moderationv1.ListAppealsRequest{})); codeOf(err) != connect.CodePermissionDenied {
		t.Fatalf("non-staff list = %v", err)
	}
}

// The two texts of a decision never mix: the note stays with the staff, the message is what the person reads, and one
// missing is not filled from the other.
func TestEnforceAccount_MessageToAuthorIsApartFromTheNote(t *testing.T) {
	f := &fakeEnforcements{}
	s := adminWithEnforcements(f)
	req := func(note, message string) *connect.Request[moderationv1.EnforceAccountRequest] {
		return connect.NewRequest(&moderationv1.EnforceAccountRequest{CaseId: CaseID(TargetPost, "1000000000000000001"),
			Kind: moderationv1.EnforcementKind_ENFORCEMENT_KIND_WARN, RuleCode: "SPAM", IdempotencyKey: "enforce-key-0123456789",
			Note: note, MessageToAuthor: message})
	}
	for _, tt := range []struct{ note, message, wantNote, wantMessage string }{
		{"third time", "  Please don't repost it.\r\nThanks ", "third time", "Please don't repost it.\nThanks"},
		{"only for us", "", "only for us", ""},
		{"", "only for you", "", "only for you"},
	} {
		if _, err := s.EnforceAccount(as("mod"), req(tt.note, tt.message)); err != nil {
			t.Fatal(err)
		}
		got := f.enforced[len(f.enforced)-1]
		if got.Note != tt.wantNote || got.Message != tt.wantMessage {
			t.Errorf("stored note %q message %q, want %q and %q", got.Note, got.Message, tt.wantNote, tt.wantMessage)
		}
	}
	n := len(f.enforced)
	for name, message := range map[string]string{"too long": strings.Repeat("a", MaxNoteRunes+1), "control": "a\x07b", "bidi": "a\u202eb"} {
		if _, err := s.EnforceAccount(as("mod"), req("", message)); codeOf(err) != connect.CodeInvalidArgument || !strings.Contains(err.Error(), "message_to_author") {
			t.Errorf("%s = %v", name, err)
		}
	}
	if len(f.enforced) != n {
		t.Fatal("an invalid message reached the store")
	}
	mine := enforcementToProto(Enforcement{ID: enfID, Note: "internal", Message: "for you", Kind: EnforceWarn}, enfT0)
	if mine.GetMessage() != "for you" || strings.Contains(mine.String(), "internal") {
		t.Fatalf("the subject sees %v", mine)
	}
	if e := enforcementToProto(Enforcement{ID: enfID, Note: "internal", Kind: EnforceWarn}, enfT0); e.GetMessage() != "" {
		t.Fatalf("the note became the message: %v", e)
	}
}
