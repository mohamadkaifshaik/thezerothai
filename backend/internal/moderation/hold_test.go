package moderation

import (
	"reflect"
	"testing"

	moderationv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1"
)

// CHILD_SAFETY pages from any reporter, however new, and places the hold exactly once.
func TestAddReport_ChildSafetyIsUrgentAndHolds(t *testing.T) {
	var c Case
	if c.addReport(ReasonSpam, ReporterUnderDay, true, caseT0, nil) {
		t.Fatal("a spam report placed a hold")
	}
	if !c.addReport(ReasonChildSafety, ReporterUnderDay, true, caseT0, nil) {
		t.Fatal("the first CHILD_SAFETY report did not report a new hold")
	}
	if c.Severity != SeverityUrgent || !c.Hold || c.HoldReason != HoldChildSafety {
		t.Fatalf("case = %+v", c)
	}
	if c.addReport(ReasonChildSafety, ReporterOlder, true, caseT0, nil) {
		t.Fatal("a second CHILD_SAFETY report reported a new hold")
	}
}

// CREDIBLE_THREAT is urgent like VIOLENCE: it pages from an established reporter, a brigade of new ones reaches HIGH.
func TestAddReport_CredibleThreatNeedsEstablishedReporterToPage(t *testing.T) {
	var brigade Case
	for i := 0; i < 50; i++ {
		brigade.addReport(ReasonCredibleThreat, ReporterUnderDay, true, caseT0, nil)
	}
	if brigade.Severity != SeverityHigh || brigade.Hold {
		t.Fatalf("brigade = %s hold=%t", brigade.Severity, brigade.Hold)
	}
	var one Case
	one.addReport(ReasonCredibleThreat, ReporterOlder, true, caseT0, nil)
	if one.Severity != SeverityUrgent {
		t.Fatalf("established = %s", one.Severity)
	}
}

func TestAddReport_RiskyLinksLiftSpamAndScamToHigh(t *testing.T) {
	var short Case
	short.addReport(ReasonSpam, ReporterOlder, true, caseT0, []LinkFlag{LinkShortener})
	if short.Severity != SeverityNormal {
		t.Fatalf("a shortener alone = %s", short.Severity)
	}
	short.addReport(ReasonSpam, ReporterUnderDay, true, caseT0, []LinkFlag{LinkCredentialBait, LinkShortener})
	if short.Severity != SeverityHigh || !reflect.DeepEqual(short.LinkFlags, []LinkFlag{LinkCredentialBait, LinkShortener}) {
		t.Fatalf("bait behind a shortener = %s %v", short.Severity, short.LinkFlags)
	}
	var harass Case
	harass.addReport(ReasonHarassment, ReporterOlder, true, caseT0, []LinkFlag{LinkUserinfo})
	if harass.Severity != SeverityNormal {
		t.Fatalf("links do not lift a non-spam reason: %s", harass.Severity)
	}
	var scam Case
	scam.addReport(ReasonScam, ReporterOlder, true, caseT0, []LinkFlag{LinkLookalike})
	if scam.Severity != SeverityHigh {
		t.Fatalf("scam with a lookalike = %s", scam.Severity)
	}
}

// A held case never carries an expiry, open or closed.
func TestToCaseDoc_HeldCaseHasNoExpiry(t *testing.T) {
	c := Case{ID: "c", State: CaseStateActioned, ResolvedAt: caseT0}
	if toCaseDoc(c).ExpireAt == nil {
		t.Fatal("a closed case without a hold must expire")
	}
	c.Hold, c.HoldReason, c.LinkFlags = true, HoldManual, []LinkFlag{LinkIPHost}
	d := toCaseDoc(c)
	if d.ExpireAt != nil || !d.Hold || d.HoldReason != HoldManual {
		t.Fatalf("held doc = %+v", d)
	}
	back := d.toCase("c")
	if !back.Hold || back.HoldReason != HoldManual || !reflect.DeepEqual(back.LinkFlags, c.LinkFlags) {
		t.Fatalf("round trip = %+v", back)
	}
}

func TestReasons_RoundTripEveryWireValue(t *testing.T) {
	seen := map[Reason]bool{}
	for v := range moderationv1.ReportReason_name {
		p := moderationv1.ReportReason(v)
		if p == moderationv1.ReportReason_REPORT_REASON_UNSPECIFIED {
			continue
		}
		r := reasonFromProto(p)
		if r == "" || reasonToProto(r) != p {
			t.Fatalf("%v -> %q -> %v", p, r, reasonToProto(r))
		}
		seen[r] = true
	}
	if len(seen) != len(AllReasons) {
		t.Fatalf("AllReasons has %d, the wire %d", len(AllReasons), len(seen))
	}
	for _, r := range AllReasons {
		if !seen[r] {
			t.Fatalf("%s is not on the wire", r)
		}
	}
	for _, r := range []Reason{ReasonChildSafety, ReasonCredibleThreat} {
		if !r.IsUrgent() {
			t.Fatalf("%s must be urgent", r)
		}
	}
	if ReasonScam.IsUrgent() || ReasonPrivacy.IsUrgent() {
		t.Fatal("SCAM and PRIVACY are not urgent")
	}
}

func TestPreservationHold_AdminOnly(t *testing.T) {
	if RolePlatformModerator.Can(PermPreservationHold) || !RoleAdmin.Can(PermPreservationHold) || RoleNone.Can(PermPreservationHold) {
		t.Fatal("only an ADMIN may place or release a hold")
	}
}
