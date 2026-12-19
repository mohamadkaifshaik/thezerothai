package moderation

import (
	"context"
	"errors"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	moderationv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// isReauthRequired is FAILED_PRECONDITION + REAUTH_REQUIRED, the answer the app already turns into "sign in again".
func isReauthRequired(err error) bool {
	var ae *apierr.Error
	return errors.As(err, &ae) && ae.Code == connect.CodeFailedPrecondition && ae.Reason == commonv1.ErrorReason_ERROR_REASON_REAUTH_REQUIRED
}

// staffDecisionCalls are the three console decisions gated by ReauthMaxAge (accounts audit P2-6).
func staffDecisionCalls(s *AdminServer, caseID string) map[string]func(context.Context) error {
	return map[string]func(context.Context) error{
		"ResolveCase": func(ctx context.Context) error {
			_, err := s.ResolveCase(ctx, resolveReq(caseID, 1, moderationv1.CaseAction_CASE_ACTION_DISMISS, "key-0123456789abcdef"))
			return err
		},
		"EnforceAccount": func(ctx context.Context) error {
			_, err := s.EnforceAccount(ctx, connect.NewRequest(&moderationv1.EnforceAccountRequest{CaseId: caseID}))
			return err
		},
		"ResolveAppeal": func(ctx context.Context) error {
			_, err := s.ResolveAppeal(ctx, connect.NewRequest(&moderationv1.ResolveAppealRequest{EnforcementId: enfID,
				Decision: moderationv1.AppealDecision_APPEAL_DECISION_OVERTURN}))
			return err
		},
	}
}

// TestStaffDecisions_NeedARecentSignIn: a staff member whose sign-in is older than ReauthMaxAge gets REAUTH_REQUIRED on
// every decision and nothing is written; a non-staff caller still gets PermissionDenied first.
func TestStaffDecisions_NeedARecentSignIn(t *testing.T) {
	f := &fakeEnforcements{}
	s, _, td, al := newAdminFixture()
	s.d.Enforcements = f
	stale := signedInAt("mod", adminNow.Add(-9*time.Hour))
	for name, call := range staffDecisionCalls(s, CaseID(TargetPost, "1000000000000000001")) {
		if err := call(stale); !isReauthRequired(err) {
			t.Errorf("%s with a 9 h old sign-in = %v, want REAUTH_REQUIRED", name, err)
		}
		if err := call(signedInAt("regular-user", adminNow.Add(-9*time.Hour))); codeOf(err) != connect.CodePermissionDenied {
			t.Errorf("%s as a regular user with an old sign-in = %v, want PermissionDenied", name, err)
		}
		if err := call(signedInAt("mod", time.Time{})); !isReauthRequired(err) {
			t.Errorf("%s with no auth_time = %v, want REAUTH_REQUIRED", name, err)
		}
	}
	if len(f.decided) != 0 || len(f.enforced) != 0 || len(td.calls) != 0 || len(al.entries) != 0 {
		t.Errorf("a refused decision wrote something: decided=%v takedowns=%v audit=%v", f.decided, td.calls, al.entries)
	}
}

// TestStaffDecisions_ReadsAndClaimsAreNotGated: listing, reading and claiming a case keep working with an old sign-in,
// so the console stays usable until the moment of a decision.
func TestStaffDecisions_ReadsAndClaimsAreNotGated(t *testing.T) {
	s, cs, _, _ := newAdminFixture()
	stale := signedInAt("mod", adminNow.Add(-9*time.Hour))
	if _, err := s.GetCase(stale, connect.NewRequest(&moderationv1.GetCaseRequest{CaseId: cs.c.ID})); err != nil {
		t.Fatalf("GetCase with an old sign-in: %v", err)
	}
	if _, err := s.ClaimCase(stale, connect.NewRequest(&moderationv1.ClaimCaseRequest{CaseId: cs.c.ID, ExpectedVersion: 1})); err != nil {
		t.Fatalf("ClaimCase with an old sign-in: %v", err)
	}
}

// TestStaffDecisions_ZeroMaxAgeFailsClosed: an AdminServer wired without ReauthMaxAge refuses every decision.
func TestStaffDecisions_ZeroMaxAgeFailsClosed(t *testing.T) {
	s := adminWithEnforcements(&fakeEnforcements{})
	s.d.ReauthMaxAge = 0
	for name, call := range staffDecisionCalls(s, CaseID(TargetPost, "1000000000000000001")) {
		if err := call(as("mod")); !isReauthRequired(err) {
			t.Errorf("%s with ReauthMaxAge 0 = %v, want REAUTH_REQUIRED", name, err)
		}
	}
}
