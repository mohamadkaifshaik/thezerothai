package apiserver

import (
	"slices"
	"testing"

	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1/identityv1connect"
)

// TestRestrictedAllowedProcedures_IsExactlyDeleteAccount is the guard: the interceptor exemption
// for SUSPENDED and DELETING callers is one procedure, DeleteAccount. Adding a second needs a recorded design decision (security-auditor).
func TestRestrictedAllowedProcedures_IsExactlyDeleteAccount(t *testing.T) {
	got := RestrictedAllowedProcedures()
	if want := []string{identityv1connect.IdentityServiceDeleteAccountProcedure}; !slices.Equal(got, want) {
		t.Fatalf("RestrictedAllowedProcedures() = %v, want exactly %v", got, want)
	}
}
