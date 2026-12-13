// staff.go is the platform staff role model: who may act on reports and enforce, held server-side in
// staffRoles/{uid} and never derived from anything a client sends.
//
// Roles are granted and revoked only by an ADMIN (StaffStore.Grant / Revoke), except the one bootstrap grant that is
// allowed while no ADMIN exists. Every grant and revoke writes its audit entry in the same transaction.
//
// Community owners and community moderators are NOT staff: they act only inside their own community through
// dzeroth.communities.v1, whose role checks are unchanged. A staff role gives no community role and vice versa.
package moderation

import (
	"errors"
	"fmt"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// StaffRole is a platform staff role. The doc stores the upper-case name.
type StaffRole string

const (
	// RoleNone is "not staff": every Permission is denied.
	RoleNone StaffRole = ""
	// RolePlatformModerator reviews reports and enforces against content and accounts.
	RolePlatformModerator StaffRole = "PLATFORM_MODERATOR"
	// RoleAdmin has every moderator permission and also manages staff.
	RoleAdmin StaffRole = "ADMIN"
)

// Valid reports whether r is a grantable role (RoleNone is not).
func (r StaffRole) Valid() bool { return r == RolePlatformModerator || r == RoleAdmin }

// ParseStaffRole parses a role name; anything else is an error.
func ParseStaffRole(s string) (StaffRole, error) {
	r := StaffRole(s)
	if !r.Valid() {
		return RoleNone, fmt.Errorf("role must be %s or %s", RolePlatformModerator, RoleAdmin)
	}
	return r, nil
}

// Permission is one thing a staff member may do.
type Permission string

const (
	// PermReadReports: list and show reports and their evidence.
	PermReadReports Permission = "read_reports"
	// PermResolveReports: close a report (NO_ACTION, DISMISSED, or with an enforcement outcome).
	PermResolveReports Permission = "resolve_reports"
	// PermEnforceContent: take down or restore content (posts, messages, lists, beacons, communities).
	PermEnforceContent Permission = "enforce_content"
	// PermEnforceAccount: suspend, unsuspend or clear an account's profile fields.
	PermEnforceAccount Permission = "enforce_account"
	// PermReadAudit: read the moderation audit log.
	PermReadAudit Permission = "read_audit"
	// PermManageStaff: grant and revoke staff roles.
	PermManageStaff Permission = "manage_staff"
	// PermPreservationHold: place or release a case's preservation hold (ADMIN only: releasing one lets evidence of
	// child exploitation or a threat expire).
	PermPreservationHold Permission = "preservation_hold"
)

// rolePermissions is the whole authorization matrix. A permission missing from a role's set is denied.
var rolePermissions = map[StaffRole]map[Permission]bool{
	RolePlatformModerator: {
		PermReadReports: true, PermResolveReports: true, PermEnforceContent: true, PermEnforceAccount: true, PermReadAudit: true,
	},
	RoleAdmin: {
		PermReadReports: true, PermResolveReports: true, PermEnforceContent: true, PermEnforceAccount: true, PermReadAudit: true,
		PermManageStaff: true, PermPreservationHold: true,
	},
}

// Can reports whether role r holds permission p. RoleNone and unknown roles hold nothing.
func (r StaffRole) Can(p Permission) bool { return rolePermissions[r][p] }

// Actor is who performs a moderation action: a staff member (UID and the Role read server-side at the time of the
// action), the reporter of a report (ActorReporter, no uid: the audit log never names a reporter, so account deletion
// has nothing to erase there), or the system (ActorSystem).
type Actor struct {
	UID  string
	Role StaffRole
	// Kind is ActorStaff, ActorReporter, ActorSystem or ActorSubject.
	Kind ActorKind
}

// ActorKind says what kind of actor an audit entry records.
type ActorKind string

const (
	ActorStaff    ActorKind = "STAFF"
	ActorReporter ActorKind = "REPORTER"
	ActorSystem   ActorKind = "SYSTEM"
	// ActorSubject is the account an enforcement is about, appealing it (no uid: the entry's target names the account).
	ActorSubject ActorKind = "SUBJECT"
)

// StaffActor is the Actor of staff member uid holding role.
func StaffActor(uid string, role StaffRole) Actor {
	return Actor{UID: uid, Role: role, Kind: ActorStaff}
}

// Errors of the staff model.
var (
	// ErrNotStaff: the actor has no staff role (or the role lacks the permission).
	ErrNotStaff = errors.New("moderation: actor is not authorized for this action")
	// ErrBootstrapClosed: a bootstrap grant was asked for while an ADMIN already exists.
	ErrBootstrapClosed = errors.New("moderation: an ADMIN already exists; use grant as that admin")
	// ErrSelfRevoke: an admin tried to revoke or downgrade their own role (which could leave no admin).
	ErrSelfRevoke = errors.New("moderation: an admin cannot revoke or change their own role")
)

// Authorize checks that a is a staff actor whose role holds p. It is the only authorization decision of the
// staff model; callers must load a.Role from StaffStore, never from a request.
func Authorize(a Actor, p Permission) error {
	if a.Kind != ActorStaff || !identity.ValidUserID(a.UID) || !a.Role.Can(p) {
		return fmt.Errorf("%w (%s)", ErrNotStaff, p)
	}
	return nil
}
