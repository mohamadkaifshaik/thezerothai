package apiserver

import (
	"slices"
	"testing"

	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1/identityv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1/moderationv1connect"
)

// TestRestrictedAllowedProcedures_IsExactlyTheEnforcementSet is the guard: the interceptor exemption for SUSPENDED
// and DELETING callers (and for a temporary suspension) is DeleteAccount plus the caller's own enforcements and an
// appeal of them. Design decision (moderation PR 3, docs/runbooks/moderation-staff-and-audit.md "Enforcement"): a
// restricted account must be able to see why and appeal; both RPCs read or write only the caller's own enforcement
// records, are bounded and idempotent. Adding anything else needs a recorded design decision (security-auditor).
func TestRestrictedAllowedProcedures_IsExactlyTheEnforcementSet(t *testing.T) {
	got := RestrictedAllowedProcedures()
	want := []string{
		identityv1connect.IdentityServiceDeleteAccountProcedure,
		moderationv1connect.ModerationServiceGetMyEnforcementsProcedure,
		moderationv1connect.ModerationServiceSubmitAppealProcedure,
	}
	if !slices.Equal(got, want) {
		t.Fatalf("RestrictedAllowedProcedures() = %v, want exactly %v", got, want)
	}
}

// TestSuspendedAllowedProcedures_IsExactlyTheExport: a suspended account, for good or for a time, may also take a copy
// of its own data (the owner's decision, docs/runbooks/moderation-staff-and-audit.md "Enforcement"). An account being
// deleted may not: its data is being erased.
func TestSuspendedAllowedProcedures_IsExactlyTheExport(t *testing.T) {
	want := []string{
		identityv1connect.IdentityServiceRequestAccountExportProcedure,
		identityv1connect.IdentityServiceGetAccountExportProcedure,
	}
	if got := SuspendedAllowedProcedures(); !slices.Equal(got, want) {
		t.Fatalf("SuspendedAllowedProcedures() = %v, want exactly %v", got, want)
	}
}
