package main

import (
	"errors"
	"strings"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/moderation"
)

// Not parallel: it changes OPSCTL_ACTOR for the process (sequential top-level tests finish before parallel ones run).
func TestModeratorCommands_RequireAnActor(t *testing.T) {
	t.Setenv(actorEnv, "")
	f := newModFixture()
	for _, args := range [][]string{
		{"takedown-post", "--project", "dzeroth-dev", "--post", testPostID},
		{"reports", "list", "--project", "dzeroth-dev"},
		{"reports", "resolve", "--project", "dzeroth-dev", "--id", testReportID, "--resolution", "DISMISSED"},
		{"suspend-user", "--project", "dzeroth-dev", "--uid", "u2"},
	} {
		code, _, stderr := f.run("", args...)
		if code != 2 || !strings.Contains(stderr, "--actor is required") {
			t.Errorf("%v: code=%d stderr=%q, want usage error naming --actor", args, code, stderr)
		}
	}
	if len(f.mod.takedowns) != 0 || len(f.ops.resolved) != 0 || len(f.audit.entries) != 0 {
		t.Fatalf("a command without an actor did something: takedowns=%v resolved=%v audit=%v", f.mod.takedowns, f.ops.resolved, f.audit.entries)
	}
	// The flag works without the environment.
	code, _, stderr := f.run("", "takedown-post", "--project", "dzeroth-dev", "--post", testPostID, "--actor", testActorUID)
	if code != 0 {
		t.Fatalf("with --actor: code=%d stderr=%q", code, stderr)
	}
}

func TestModeratorCommands_RefuseNonStaff(t *testing.T) {
	t.Parallel()
	f := newModFixture()
	for _, args := range [][]string{
		{"takedown-post", "--project", "dzeroth-dev", "--post", testPostID, "--actor", "random-user"},
		{"reports", "show", "--project", "dzeroth-dev", "--id", testReportID, "--actor", "random-user"},
	} {
		code, _, stderr := f.run("", args...)
		if code != 1 || !strings.Contains(stderr, "may not do this") {
			t.Errorf("%v: code=%d stderr=%q", args, code, stderr)
		}
	}
	if len(f.mod.takedowns) != 0 || len(f.audit.entries) != 0 {
		t.Fatalf("non-staff acted: takedowns=%v audit=%v", f.mod.takedowns, f.audit.entries)
	}
	// A role check failure in the store fails closed.
	f.staff.err = errors.New("firestore down")
	if code, _, _ := f.run("", "takedown-post", "--project", "dzeroth-dev", "--post", testPostID); code != 1 || len(f.mod.takedowns) != 0 {
		t.Fatalf("store error: code=%d takedowns=%v", code, f.mod.takedowns)
	}
}

func TestModeratorCommands_AuditEveryWrite(t *testing.T) {
	t.Parallel()
	f := newModFixture()
	code, _, stderr := f.run("", "takedown-post", "--project", "dzeroth-dev", "--post", testPostID, "--report", testReportID, "--note", "spam")
	if code != 0 {
		t.Fatalf("code=%d stderr=%q", code, stderr)
	}
	if len(f.ops.actors) != 1 || f.ops.actors[0] != moderation.StaffActor(testActorUID, moderation.RolePlatformModerator) {
		t.Fatalf("resolve actors = %+v", f.ops.actors)
	}
	if len(f.audit.entries) != 1 {
		t.Fatalf("audit = %+v, want 1 entry", f.audit.entries)
	}
	e := f.audit.entries[0]
	if e.Action != moderation.AuditEnforcement || e.Command != "takedown-post" || e.TargetType != moderation.TargetPost || e.TargetID != testPostID ||
		e.ReportID != testReportID || e.Outcome != moderation.AuditOutcomeOK || e.Actor.UID != testActorUID || e.Note != "spam" {
		t.Fatalf("entry = %+v", e)
	}
	// A failed command is audited as FAILED.
	f.mod.err = errors.New("boom")
	if code, _, _ := f.run("", "takedown-post", "--project", "dzeroth-dev", "--post", testPostID); code != 1 {
		t.Fatalf("failing takedown code=%d", code)
	}
	if last := f.audit.entries[len(f.audit.entries)-1]; last.Outcome != moderation.AuditOutcomeFailed {
		t.Fatalf("failed run entry = %+v", last)
	}
	// Reads and dry runs write no entry.
	n := len(f.audit.entries)
	f.mod.err = nil
	if code, _, stderr := f.run("", "reports", "list", "--project", "dzeroth-dev"); code != 0 {
		t.Fatalf("list: %d %q", code, stderr)
	}
	if code, _, stderr := f.run("", "suspend-user", "--project", "dzeroth-dev", "--uid", "u2", "--dry-run"); code != 0 {
		t.Fatalf("dry run: %d %q", code, stderr)
	}
	if len(f.audit.entries) != n {
		t.Fatalf("read or dry run was audited: %+v", f.audit.entries[n:])
	}
	// An audit write failure is surfaced even though the action ran.
	f.audit.err = errors.New("audit down")
	code, _, stderr = f.run("", "restore-post", "--project", "dzeroth-dev", "--post", testPostID)
	if code != 1 || !strings.Contains(stderr, "audit entry was not written") {
		t.Fatalf("audit failure: code=%d stderr=%q", code, stderr)
	}
}

func TestActorFlag_RejectedOnNonModeratorCommands(t *testing.T) {
	t.Parallel()
	f := newModFixture()
	code, _, stderr := f.run("", "check-t26", "--project", "dzeroth-dev", "--actor", testActorUID)
	if code != 2 || !strings.Contains(stderr, "--actor is not supported") {
		t.Fatalf("code=%d stderr=%q", code, stderr)
	}
}

func TestStaffCommands(t *testing.T) {
	t.Parallel()
	f := newModFixture()
	f.staff.roles = map[string]moderation.StaffRole{}
	run := func(args ...string) (int, string, string) { return f.run("", args...) }

	if code, out, stderr := run("staff", "bootstrap", "--project", "dzeroth-dev", "--uid", "admin-1"); code != 0 || !strings.Contains(out, "ADMIN") {
		t.Fatalf("bootstrap: %d %q %q", code, out, stderr)
	}
	if code, _, stderr := run("staff", "bootstrap", "--project", "dzeroth-dev", "--uid", "admin-2"); code != 1 || !strings.Contains(stderr, "already exists") {
		t.Fatalf("second bootstrap: %d %q", code, stderr)
	}
	if code, _, stderr := run("staff", "grant", "--project", "dzeroth-dev", "--uid", "mod-1", "--role", "platform_moderator", "--actor", "admin-1"); code != 0 {
		t.Fatalf("grant: %d %q", code, stderr)
	}
	if f.staff.roles["mod-1"] != moderation.RolePlatformModerator {
		t.Fatalf("roles = %v", f.staff.roles)
	}
	// A moderator cannot grant.
	if code, _, _ := run("staff", "grant", "--project", "dzeroth-dev", "--uid", "mod-2", "--role", "ADMIN", "--actor", "mod-1"); code != 1 {
		t.Fatalf("grant by moderator: code=%d, want 1", code)
	}
	if code, out, _ := run("staff", "list", "--project", "dzeroth-dev", "--actor", "admin-1"); code != 0 || !strings.Contains(out, "2 staff member(s)") {
		t.Fatalf("list: %d %q", code, out)
	}
	if code, _, _ := run("staff", "revoke", "--project", "dzeroth-dev", "--uid", "admin-1", "--actor", "admin-1"); code != 1 {
		t.Fatalf("self revoke: code=%d, want 1", code)
	}
	if code, _, _ := run("staff", "revoke", "--project", "dzeroth-dev", "--uid", "mod-1", "--actor", "admin-1"); code != 0 || f.staff.roles["mod-1"] != "" {
		t.Fatalf("revoke: code=%d roles=%v", code, f.staff.roles)
	}
	for _, args := range [][]string{
		{"staff", "grant", "--project", "dzeroth-dev", "--uid", "mod-1", "--role", "OWNER", "--actor", "admin-1"},
		{"staff", "nope", "--project", "dzeroth-dev"},
		{"audit", "list", "--project", "dzeroth-dev", "--target", "POST", "--actor", "admin-1"},
	} {
		if code, _, _ := run(args...); code != 2 {
			t.Errorf("%v: code=%d, want 2", args, code)
		}
	}
}

func TestAuditList(t *testing.T) {
	t.Parallel()
	f := newModFixture()
	if code, _, stderr := f.run("", "takedown-post", "--project", "dzeroth-dev", "--post", testPostID); code != 0 {
		t.Fatalf("takedown: %d %q", code, stderr)
	}
	code, out, stderr := f.run("", "audit", "list", "--project", "dzeroth-dev", "--target", "post:"+testPostID)
	if code != 0 || !strings.Contains(out, "1 audit entr(ies)") || !strings.Contains(out, "takedown-post") || !strings.Contains(out, testActorUID) {
		t.Fatalf("audit list: %d %q %q", code, out, stderr)
	}
}
