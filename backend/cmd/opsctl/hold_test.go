package main

import (
	"context"
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/moderation"
)

// fakeCases records SetHold calls. It checks the role the way the repo does (re-read, ADMIN only).
type fakeCases struct {
	staff *fakeStaff
	calls []string
}

func (f *fakeCases) BackfillCases(context.Context, string, int) (string, int, error) {
	return "", 0, nil
}

func (f *fakeCases) SetHold(_ context.Context, a moderation.Actor, id string, hold bool, note string, _ time.Time) (moderation.Case, error) {
	role := f.staff.role(a.UID)
	if err := moderation.Authorize(moderation.StaffActor(a.UID, role), moderation.PermPreservationHold); err != nil {
		return moderation.Case{}, err
	}
	f.calls = append(f.calls, id+"|"+map[bool]string{true: "hold", false: "release"}[hold]+"|"+note)
	reason := ""
	if hold {
		reason = moderation.HoldManual
	}
	return moderation.Case{ID: id, Hold: hold, HoldReason: reason}, nil
}

func TestReportsHold(t *testing.T) {
	f := newModFixture()
	f.staff.roles = map[string]moderation.StaffRole{testActorUID: moderation.RolePlatformModerator, "the-admin": moderation.RoleAdmin}
	f.cases = &fakeCases{staff: f.staff}
	base := []string{"--project", "dzeroth-dev", "--id", testReportID}

	// A platform moderator is refused before anything runs.
	code, _, stderr := f.run("", append([]string{"reports", "release-hold"}, append(base, "--note", "x", "--actor", testActorUID)...)...)
	if code != 1 || !strings.Contains(stderr, "may not do this") || len(f.cases.calls) != 0 {
		t.Fatalf("moderator: code=%d stderr=%q calls=%v", code, stderr, f.cases.calls)
	}
	for _, tc := range []struct {
		args []string
		want string
	}{
		{[]string{"reports", "hold", "--project", "dzeroth-dev", "--id", "short", "--note", "x"}, "--id must be a 32-character case id"},
		{append([]string{"reports", "hold"}, base...), "--note is required"},
		{append([]string{"reports", "hold"}, append(base, "--note", "   ")...), "--note is required"},
	} {
		code, _, stderr := f.run("", append(tc.args, "--actor", "the-admin")...)
		if code != 2 || !strings.Contains(stderr, tc.want) {
			t.Errorf("%v: code=%d stderr=%q", tc.args, code, stderr)
		}
	}
	code, out, stderr := f.run("", append([]string{"reports", "hold"}, append(base, "--note", " preservation request 42 ", "--actor", "the-admin")...)...)
	if code != 0 || !strings.Contains(out, "hold=true (MANUAL)") {
		t.Fatalf("hold: code=%d out=%q stderr=%q", code, out, stderr)
	}
	code, out, _ = f.run("", append([]string{"reports", "release-hold"}, append(base, "--note", "closed", "--actor", "the-admin")...)...)
	if code != 0 || !strings.Contains(out, "hold=false") {
		t.Fatalf("release: code=%d out=%q", code, out)
	}
	want := []string{testReportID + "|hold|preservation request 42", testReportID + "|release|closed"}
	if strings.Join(f.cases.calls, ",") != strings.Join(want, ",") {
		t.Fatalf("calls = %v", f.cases.calls)
	}
	// SetHold writes its own CASE_HOLD_* entry; opsctl adds no ENFORCEMENT entry.
	if len(f.audit.entries) != 0 {
		t.Fatalf("audit = %v", f.audit.entries)
	}
}
