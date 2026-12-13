package main

import (
	"context"
	"os"
	"sync"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/moderation"
)

// testActorUID is the staff member every test runs moderator commands as (OPSCTL_ACTOR, set in TestMain).
const testActorUID = "staff-moderator-1"

func TestMain(m *testing.M) {
	_ = os.Setenv(actorEnv, testActorUID)
	os.Exit(m.Run())
}

// fakeStaff is an in-memory StaffStore. A nil roles map makes testActorUID a PLATFORM_MODERATOR.
type fakeStaff struct {
	mu    sync.Mutex
	roles map[string]moderation.StaffRole
	err   error
}

func (f *fakeStaff) role(uid string) moderation.StaffRole {
	if f.roles == nil {
		if uid == testActorUID {
			return moderation.RolePlatformModerator
		}
		return moderation.RoleNone
	}
	return f.roles[uid]
}

func (f *fakeStaff) StaffRole(_ context.Context, uid string) (moderation.StaffRole, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.role(uid), f.err
}

func (f *fakeStaff) set(uid string, r moderation.StaffRole) {
	if f.roles == nil {
		f.roles = map[string]moderation.StaffRole{testActorUID: moderation.RolePlatformModerator}
	}
	if r == moderation.RoleNone {
		delete(f.roles, uid)
		return
	}
	f.roles[uid] = r
}

func (f *fakeStaff) GrantStaff(_ context.Context, a moderation.Actor, uid string, r moderation.StaffRole, _ string, _ time.Time) (bool, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if err := moderation.Authorize(moderation.StaffActor(a.UID, f.role(a.UID)), moderation.PermManageStaff); err != nil {
		return false, err
	}
	if a.UID == uid {
		return false, moderation.ErrSelfRevoke
	}
	changed := f.role(uid) != r
	f.set(uid, r)
	return changed, nil
}

func (f *fakeStaff) RevokeStaff(ctx context.Context, a moderation.Actor, uid string, n string, now time.Time) (bool, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if err := moderation.Authorize(moderation.StaffActor(a.UID, f.role(a.UID)), moderation.PermManageStaff); err != nil {
		return false, err
	}
	if a.UID == uid {
		return false, moderation.ErrSelfRevoke
	}
	changed := f.role(uid) != moderation.RoleNone
	f.set(uid, moderation.RoleNone)
	return changed, nil
}

func (f *fakeStaff) BootstrapAdmin(_ context.Context, uid string, _ time.Time) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	for _, r := range f.roles {
		if r == moderation.RoleAdmin {
			return moderation.ErrBootstrapClosed
		}
	}
	f.set(uid, moderation.RoleAdmin)
	return nil
}

func (f *fakeStaff) ListStaff(context.Context) ([]moderation.StaffMember, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	var out []moderation.StaffMember
	for uid, r := range f.roles {
		out = append(out, moderation.StaffMember{UID: uid, Role: r})
	}
	return out, nil
}

// memAudit is an in-memory AuditLog.
type memAudit struct {
	mu      sync.Mutex
	entries []moderation.AuditEntry
	err     error
}

func (m *memAudit) AppendAudit(_ context.Context, e moderation.AuditEntry) (moderation.AuditEntry, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.err != nil {
		return moderation.AuditEntry{}, m.err
	}
	m.entries = append(m.entries, e)
	return e, nil
}

func (m *memAudit) ListAudit(_ context.Context, t moderation.TargetType, id string, _ int) ([]moderation.AuditEntry, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	var out []moderation.AuditEntry
	for i := len(m.entries) - 1; i >= 0; i-- {
		if e := m.entries[i]; e.TargetType == t && e.TargetID == id {
			out = append(out, e)
		}
	}
	return out, nil
}
