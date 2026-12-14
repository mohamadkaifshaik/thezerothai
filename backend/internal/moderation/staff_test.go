package moderation

import (
	"errors"
	"testing"
	"time"
)

func TestAuthorize_Matrix(t *testing.T) {
	t.Parallel()
	all := []Permission{PermReadReports, PermResolveReports, PermEnforceContent, PermEnforceAccount, PermReadAudit, PermManageStaff}
	for _, p := range all {
		if err := Authorize(StaffActor("admin-1", RoleAdmin), p); err != nil {
			t.Errorf("ADMIN %s: %v", p, err)
		}
		want := p != PermManageStaff
		if err := Authorize(StaffActor("mod-1", RolePlatformModerator), p); (err == nil) != want {
			t.Errorf("PLATFORM_MODERATOR %s: err=%v, want allowed=%t", p, err, want)
		}
		for _, a := range []Actor{
			StaffActor("user-1", RoleNone),
			StaffActor("user-1", StaffRole("OWNER")),
			StaffActor("", RoleAdmin),
			StaffActor("bad/uid", RoleAdmin),
			{UID: "admin-1", Role: RoleAdmin, Kind: ActorReporter},
			{Kind: ActorSystem, Role: RoleAdmin},
		} {
			if err := Authorize(a, p); !errors.Is(err, ErrNotStaff) {
				t.Errorf("%+v %s: err=%v, want ErrNotStaff", a, p, err)
			}
		}
	}
}

func TestParseStaffRole(t *testing.T) {
	t.Parallel()
	for in, ok := range map[string]bool{"ADMIN": true, "PLATFORM_MODERATOR": true, "": false, "admin": false, "COMMUNITY_MODERATOR": false} {
		if _, err := ParseStaffRole(in); (err == nil) != ok {
			t.Errorf("ParseStaffRole(%q) err=%v, want ok=%t", in, err, ok)
		}
	}
}

func TestValidateAuditEntry(t *testing.T) {
	t.Parallel()
	at := time.Date(2026, 12, 1, 0, 0, 0, 0, time.UTC)
	good := AuditEntry{Actor: StaffActor("mod-1", RolePlatformModerator), Action: AuditEnforcement, TargetType: TargetPost, TargetID: "1", At: at}
	if err := validateAuditEntry(good); err != nil {
		t.Fatal(err)
	}
	bad := []AuditEntry{
		{Actor: Actor{Kind: ActorStaff, UID: "mod-1"}, Action: AuditEnforcement, TargetType: TargetPost, TargetID: "1", At: at},       // no role
		{Actor: Actor{Kind: ActorReporter, UID: "rep-1"}, Action: AuditReportReopened, TargetType: TargetPost, TargetID: "1", At: at}, // reporter named
		{Actor: Actor{}, Action: AuditEnforcement, TargetType: TargetPost, TargetID: "1", At: at},                                     // no kind
		{Actor: good.Actor, TargetType: TargetPost, TargetID: "1", At: at},                                                            // no action
		{Actor: good.Actor, Action: AuditEnforcement, TargetID: "1", At: at},                                                          // no target type
		{Actor: good.Actor, Action: AuditEnforcement, TargetType: TargetPost, At: at},                                                 // no target id
		{Actor: good.Actor, Action: AuditEnforcement, TargetType: TargetPost, TargetID: "1"},                                          // no time
	}
	for i, e := range bad {
		if err := validateAuditEntry(e); err == nil {
			t.Errorf("bad[%d] accepted: %+v", i, e)
		}
	}
}

func TestAuditDoc_RoundTripAndNoteBound(t *testing.T) {
	t.Parallel()
	long := make([]rune, maxAuditNoteRunes+10)
	for i := range long {
		long[i] = 'é'
	}
	e := AuditEntry{Actor: StaffActor("mod-1", RolePlatformModerator), Action: AuditReportResolved, TargetType: TargetAccount, TargetID: "u2",
		ReportID: "r", ReasonCode: "SUSPENDED", PriorState: "OPEN", NewState: "RESOLVED:SUSPENDED", Note: string(long), At: time.Unix(5, 0)}
	d := toAuditDoc(e)
	if d.TargetKey != "ACCOUNT:u2" || len([]rune(d.Note)) != maxAuditNoteRunes || !d.At.Equal(e.At) {
		t.Fatalf("doc = %+v", d)
	}
	back := d.toEntry("id1")
	if back.ID != "id1" || back.Actor != e.Actor || back.NewState != e.NewState || back.ReportID != "r" {
		t.Fatalf("round trip = %+v", back)
	}
	if reportState(StatusOpen, "") != "OPEN" || reportState(StatusResolved, ResolutionTakedown) != "RESOLVED:TAKEDOWN" {
		t.Fatal("reportState")
	}
	if auditIDFor("a") == auditIDFor("b") || len(auditIDFor("a")) != 32 {
		t.Fatal("auditIDFor")
	}
}
