package main

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"strings"
	"testing"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/internal/beacons"
	"github.com/dzeroth/dzeroth/backend/internal/location"
	"github.com/dzeroth/dzeroth/backend/internal/moderation"
)

const testBeaconID = "1234567890123456780"

// fakeBeacons is a beacons.Moderator over one in-memory beacon.
type fakeBeacons struct {
	exists bool
	hidden bool
	err    error
	sets   int
	// area is whether the beacon has a plan area (clear-area); clears counts the writes.
	area   bool
	clears int
}

func (f *fakeBeacons) ClearArea(_ context.Context, _ string, _ time.Time) (bool, error) {
	if f.err != nil {
		return false, f.err
	}
	if !f.exists {
		return false, beacons.ErrNotFound
	}
	if !f.area {
		return false, nil
	}
	f.area = false
	f.clears++
	return true, nil
}

func (f *fakeBeacons) SetHidden(_ context.Context, _ string, hidden bool, _ time.Time) (bool, error) {
	if f.err != nil {
		return false, f.err
	}
	if !f.exists {
		return false, beacons.ErrNotFound
	}
	if f.hidden == hidden {
		return false, nil
	}
	f.hidden = hidden
	f.sets++
	return true, nil
}

func (f *fakeBeacons) Get(_ context.Context, id string) (beacons.Beacon, error) {
	if !f.exists {
		return beacons.Beacon{}, beacons.ErrNotFound
	}
	b := beacons.Beacon{ID: id, Title: "SECRET TITLE", Venue: "SECRET VENUE", OrganiserID: "secret-organiser", Hidden: f.hidden}
	if f.area {
		b.Area = beacons.AreaFields{AreaID: "in.blr.indiranagar", CityID: "in.blr", NearAreaIDs: []string{"in.blr.indiranagar"}}
	}
	return b, nil
}

func runBeacon(f *fakeBeacons, ops *fakeOps, stdin string, args ...string) (code int, stdout, stderr string) {
	var out, errOut bytes.Buffer
	open := func(context.Context, string) (*backends, error) {
		return &backends{beacons: f, beaconAreas: f, reports: ops, staff: &fakeStaff{}, audit: &memAudit{}, close: func() {}}, nil
	}
	now := func() time.Time { return time.Unix(1_000_000, 0) }
	code = run(context.Background(), args, strings.NewReader(stdin), &out, &errOut, open, now)
	return code, out.String(), errOut.String()
}

func TestBeacon_UsageAndValidation(t *testing.T) {
	t.Parallel()
	tests := []struct {
		name string
		args []string
		want string
	}{
		{"no sub-command", []string{"beacon", "--project", "dzeroth-dev"}, "beacon needs a sub-command"},
		{"unknown sub-command", []string{"beacon", "purge", "--project", "dzeroth-dev"}, "beacon needs a sub-command"},
		{"hide without an id", []string{"beacon", "hide", "--project", "dzeroth-dev"}, "needs the beacon id"},
		{"restore without an id", []string{"beacon", "restore", "--project", "dzeroth-dev"}, "needs the beacon id"},
		{"short id", []string{"beacon", "hide", "123", "--project", "dzeroth-dev"}, "19 digits"},
		{"letters in the id", []string{"beacon", "hide", "123456789012345678x", "--project", "dzeroth-dev"}, "19 digits"},
		{"two ids", []string{"beacon", "hide", testBeaconID, testBeaconID, "--project", "dzeroth-dev"}, "unexpected argument"},
		{"no project", []string{"beacon", "hide", testBeaconID}, "--project is required"},
		{"report on restore", []string{"beacon", "restore", testBeaconID, "--report", testListReportID, "--project", "dzeroth-dev"}, "--report is for beacon hide only"},
		{"note without report", []string{"beacon", "hide", testBeaconID, "--note", "x", "--project", "dzeroth-dev"}, "needs --report"},
		{"bad report id", []string{"beacon", "hide", testBeaconID, "--report", "xyz", "--project", "dzeroth-dev"}, "32-character report id"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			f := &fakeBeacons{exists: true}
			code, _, errOut := runBeacon(f, &fakeOps{}, "", tt.args...)
			if code != 2 || !strings.Contains(errOut, tt.want) {
				t.Fatalf("code=%d stderr=%q, want 2 containing %q", code, errOut, tt.want)
			}
			if f.sets != 0 {
				t.Errorf("a usage error did work: sets=%d", f.sets)
			}
		})
	}
}

// Not parallel: the printed beacon_hash is keyed by CURSOR_HMAC_KEY from the environment.
func TestBeacon_HideRestoreAndOutput(t *testing.T) {
	f := &fakeBeacons{exists: true}
	hash := keyedAuditUIDHash(t, testBeaconID)
	steps := []struct {
		name string
		args []string
		want []string
		not  []string
	}{
		// R18: hidden is invisible, not frozen. The organiser still sees and manages the beacon; the printed line must say so.
		{"hide", []string{"beacon", "hide", testBeaconID}, []string{"hidden: beacon_hash=" + hash, "wrote=true", "everyone but its organiser", "the organiser still sees it"}, []string{"the organiser too"}},
		{"hide again", []string{"beacon", "hide", testBeaconID}, []string{"already hidden", "wrote=false"}, nil},
		{"dry-run restore writes nothing", []string{"beacon", "restore", testBeaconID, "--dry-run"}, []string{"currently hidden=true", "would write"}, []string{"audit:"}},
		{"restore", []string{"beacon", "restore", testBeaconID}, []string{"restored: beacon_hash=" + hash, "wrote=true"}, nil},
		{"restore again", []string{"beacon", "restore", testBeaconID}, []string{"not hidden", "wrote=false"}, nil},
	}
	for _, s := range steps {
		code, out, errOut := runBeacon(f, &fakeOps{}, "", append(s.args, "--project", "dzeroth-dev")...)
		if code != 0 {
			t.Fatalf("%s: code %d stderr %q", s.name, code, errOut)
		}
		for _, w := range s.want {
			if !strings.Contains(out, w) {
				t.Errorf("%s: output lacks %q:\n%s", s.name, w, out)
			}
		}
		for _, n := range s.not {
			if strings.Contains(out, n) {
				t.Errorf("%s: output has %q:\n%s", s.name, n, out)
			}
		}
		// Only hashed ids, and never the beacon's text or organiser.
		for _, secret := range []string{testBeaconID, "SECRET TITLE", "SECRET VENUE", "secret-organiser"} {
			if strings.Contains(out, secret) {
				t.Errorf("%s: output carries %q:\n%s", s.name, secret, out)
			}
		}
	}
	if f.sets != 2 {
		t.Errorf("writes = %d, want 2 (hide, restore)", f.sets)
	}
}

func TestBeacon_MissingBeaconIsRefused(t *testing.T) {
	t.Parallel()
	for _, args := range [][]string{{"beacon", "hide", testBeaconID}, {"beacon", "restore", testBeaconID}, {"beacon", "hide", testBeaconID, "--dry-run"}} {
		f := &fakeBeacons{}
		code, out, errOut := runBeacon(f, &fakeOps{}, "", append(args, "--project", "dzeroth-dev")...)
		if code != 1 || !strings.Contains(errOut, "no such beacon") || strings.Contains(out, "audit:") || f.sets != 0 {
			t.Errorf("%v: code=%d stdout=%q stderr=%q", args, code, out, errOut)
		}
	}
}

func TestBeacon_StoreErrorIsAFailureNotAUsageError(t *testing.T) {
	t.Parallel()
	f := &fakeBeacons{exists: true, err: errors.New("deadline")}
	if code, _, errOut := runBeacon(f, &fakeOps{}, "", "beacon", "hide", testBeaconID, "--project", "dzeroth-dev"); code != 1 || !strings.Contains(errOut, "deadline") {
		t.Errorf("code=%d stderr=%q", code, errOut)
	}
}

func TestBeacon_ProdNeedsTypedConfirmation(t *testing.T) {
	t.Parallel()
	f := &fakeBeacons{exists: true}
	if code, _, _ := runBeacon(f, &fakeOps{}, "nope\n", "beacon", "hide", testBeaconID, "--project", "dzeroth-prod"); code != 1 || f.sets != 0 {
		t.Errorf("wrong confirmation: code=%d sets=%d", code, f.sets)
	}
	if code, _, _ := runBeacon(f, &fakeOps{}, "dzeroth-prod\n", "beacon", "hide", testBeaconID, "--project", "dzeroth-prod"); code != 0 || f.sets != 1 {
		t.Errorf("right confirmation: code=%d sets=%d", code, f.sets)
	}
}

func beaconReport(target string, status moderation.Status) *moderation.Report {
	return &moderation.Report{TargetType: moderation.TargetBeacon, TargetID: target, TargetOwnerID: "u2", Status: status}
}

// --report on hide (Review Focus 4): the report must be a BEACON report of exactly this beacon (checked before the write),
// and a success resolves it TAKEDOWN with the note, also when the beacon was already hidden.
func TestBeacon_HideWithReport(t *testing.T) {
	t.Parallel()
	t.Run("resolves TAKEDOWN with the note", func(t *testing.T) {
		t.Parallel()
		f, ops := &fakeBeacons{exists: true}, &fakeOps{report: beaconReport(testBeaconID, moderation.StatusOpen)}
		code, out, errOut := runBeacon(f, ops, "", "beacon", "hide", testBeaconID, "--report", testListReportID, "--note", "fake meetup", "--project", "dzeroth-dev")
		if code != 0 || f.sets != 1 {
			t.Fatalf("code=%d sets=%d stderr=%q", code, f.sets, errOut)
		}
		if ops.resolved[testListReportID] != moderation.ResolutionTakedown || ops.notes[testListReportID] != "fake meetup" {
			t.Errorf("resolved=%v notes=%v", ops.resolved, ops.notes)
		}
		if !strings.Contains(out, "report="+testListReportID) {
			t.Errorf("audit line lacks the report id:\n%s", out)
		}
	})
	t.Run("already hidden still resolves", func(t *testing.T) {
		t.Parallel()
		f, ops := &fakeBeacons{exists: true, hidden: true}, &fakeOps{report: beaconReport(testBeaconID, moderation.StatusOpen)}
		code, _, _ := runBeacon(f, ops, "", "beacon", "hide", testBeaconID, "--report", testListReportID, "--project", "dzeroth-dev")
		if code != 0 || f.sets != 0 || ops.resolved[testListReportID] != moderation.ResolutionTakedown {
			t.Errorf("code=%d sets=%d resolved=%v", code, f.sets, ops.resolved)
		}
	})
	for name, rep := range map[string]*moderation.Report{
		"a LIST report":           {TargetType: moderation.TargetList, TargetID: testBeaconID, Status: moderation.StatusOpen},
		"another beacon's report": beaconReport("0000000000000000001", moderation.StatusOpen),
	} {
		t.Run("refuses "+name+" with 0 writes", func(t *testing.T) {
			t.Parallel()
			f, ops := &fakeBeacons{exists: true}, &fakeOps{report: rep}
			code, _, errOut := runBeacon(f, ops, "", "beacon", "hide", testBeaconID, "--report", testListReportID, "--project", "dzeroth-dev")
			if code != 1 || !strings.Contains(errOut, "refusing (nothing written)") || f.sets != 0 || len(ops.resolved) != 0 {
				t.Errorf("code=%d sets=%d resolved=%v stderr=%q", code, f.sets, ops.resolved, errOut)
			}
		})
	}
	t.Run("dry-run checks but resolves nothing", func(t *testing.T) {
		t.Parallel()
		f, ops := &fakeBeacons{exists: true}, &fakeOps{report: beaconReport(testBeaconID, moderation.StatusOpen)}
		code, out, _ := runBeacon(f, ops, "", "beacon", "hide", testBeaconID, "--report", testListReportID, "--dry-run", "--project", "dzeroth-dev")
		if code != 0 || f.sets != 0 || len(ops.resolved) != 0 || !strings.Contains(out, "would resolve report") {
			t.Errorf("code=%d sets=%d resolved=%v out=%q", code, f.sets, ops.resolved, out)
		}
	})
}

// `reports show` renders the BEACON evidence (R16: the organiser's handle, title, details, venue, creation time as the
// reporter saw them), the only triage surface there is; a report without evidence says so.
func TestReportsShow_BeaconEvidence(t *testing.T) {
	t.Parallel()
	ops := &fakeOps{report: &moderation.Report{
		TargetType: moderation.TargetBeacon, TargetID: testBeaconID, TargetOwnerID: "owner", Status: moderation.StatusOpen,
		Evidence: &moderation.Evidence{AuthorHandle: "mallory", PostCreatedAt: time.Date(2026, 11, 6, 10, 0, 0, 0, time.UTC),
			BeaconTitle: "Fake meetup", BeaconDetails: "bring cash", BeaconVenue: "Platform 9"},
	}}
	f := &modFixture{ops: ops, mod: &fakeModerator{}, acc: &fakeAccounts{}}
	code, out, errOut := f.run("", "reports", "show", "--project", "dzeroth-dev", "--id", testReportID)
	if code != 0 {
		t.Fatalf("code=%d stderr=%q", code, errOut)
	}
	for _, w := range []string{`evidence beacon by @mallory created 2026-11-06T10:00:00Z`, `title "Fake meetup"`, `details "bring cash"`, `venue "Platform 9"`} {
		if !strings.Contains(out, w) {
			t.Errorf("output lacks %q:\n%s", w, out)
		}
	}
	if strings.Contains(out, "evidence post") {
		t.Errorf("beacon evidence rendered as a post:\n%s", out)
	}
	ops.report.Evidence = nil
	if _, out, _ = f.run("", "reports", "show", "--project", "dzeroth-dev", "--id", testReportID); !strings.Contains(out, "evidence none") || strings.Contains(out, "evidence post") {
		t.Errorf("no evidence: %q", out)
	}
}

// fakeBeaconStats is a beacons.Stats answering fixed counts; perr fails ParticipantCounts alone.
type fakeBeaconStats struct {
	counts beacons.Counts
	err    error
	parts  beacons.ParticipantCounts
	perr   error
	calls  int
	pcalls int
}

func (f *fakeBeaconStats) Counts(context.Context) (beacons.Counts, error) {
	f.calls++
	return f.counts, f.err
}

func (f *fakeBeaconStats) ParticipantCounts(context.Context) (beacons.ParticipantCounts, error) {
	f.pcalls++
	return f.parts, f.perr
}

func runBeaconCounts(s *fakeBeaconStats, args ...string) (code int, stdout, stderr string) {
	var out, errOut bytes.Buffer
	open := func(context.Context, string) (*backends, error) {
		return &backends{beacons: &fakeBeacons{exists: true}, beaconStats: s, reports: &fakeOps{}, staff: &fakeStaff{}, audit: &memAudit{}, close: func() {}}, nil
	}
	now := func() time.Time { return time.Unix(1_000_000, 0) }
	code = run(context.Background(), args, strings.NewReader(""), &out, &errOut, open, now)
	return code, out.String(), errOut.String()
}

// TestBeaconCounts_PrintsAggregatesOnly (PR 8 R44): `opsctl beacon counts` prints the five aggregate counts, one
// key=value per line in a fixed order, and nothing else (no id, title, uid or hash).
func TestBeaconCounts_PrintsAggregatesOnly(t *testing.T) {
	t.Parallel()
	s := &fakeBeaconStats{
		counts: beacons.Counts{Open: 3, Full: 1, Cancelled: 2, Hidden: 1, Ended: 2},
		parts:  beacons.ParticipantCounts{Requested: 4, Accepted: 5},
	}
	code, out, errOut := runBeaconCounts(s, "beacon", "counts", "--project", "dzeroth-dev")
	if code != 0 || errOut != "" {
		t.Fatalf("code=%d stderr=%q, want 0 and no stderr", code, errOut)
	}
	want := "beacons_open=3\nbeacons_full=1\nbeacons_cancelled=2\nbeacons_hidden=1\nbeacons_ended=2\nparticipants_requested=4\nparticipants_accepted=5\n"
	if out != want {
		t.Fatalf("output = %q, want %q", out, want)
	}
	if s.calls != 1 || s.pcalls != 1 {
		t.Fatalf("Counts called %d times, ParticipantCounts %d, want 1 each", s.calls, s.pcalls)
	}
}

// TestBeaconCounts_ParticipantsIndexMissing: while the beaconParticipants.state collection-group index is missing or
// still building (Firestore answers FAILED_PRECONDITION; the repo returns beacons.ErrParticipantsIndex wrapping it), the
// five beacon counts are still printed, the two participant keys read "unavailable", stderr names the index and its
// deploy step, and the command succeeds.
func TestBeaconCounts_ParticipantsIndexMissing(t *testing.T) {
	t.Parallel()
	precondition := status.Error(codes.FailedPrecondition, "The query requires an index.")
	for _, tt := range []struct {
		name string
		perr error
	}{
		{"raw FAILED_PRECONDITION", precondition},
		{"wrapped FAILED_PRECONDITION", fmt.Errorf("beacons: count participants requested: %w", precondition)},
		{"repo sentinel", fmt.Errorf("beacons: count participants requested: %w", errors.Join(beacons.ErrParticipantsIndex, precondition))},
	} {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			s := &fakeBeaconStats{counts: beacons.Counts{Open: 3, Full: 1, Cancelled: 2, Hidden: 1, Ended: 2}, perr: tt.perr}
			code, out, errOut := runBeaconCounts(s, "beacon", "counts", "--project", "dzeroth-dev")
			if code != 0 {
				t.Fatalf("code=%d stderr=%q, want 0", code, errOut)
			}
			want := "beacons_open=3\nbeacons_full=1\nbeacons_cancelled=2\nbeacons_hidden=1\nbeacons_ended=2\nparticipants_requested=unavailable\nparticipants_accepted=unavailable\n"
			if out != want {
				t.Fatalf("output = %q, want %q", out, want)
			}
			for _, part := range []string{"warning:", "beaconParticipants.state collection-group index", "firebase deploy --only firestore:indexes"} {
				if !strings.Contains(errOut, part) {
					t.Errorf("stderr %q does not contain %q", errOut, part)
				}
			}
		})
	}
}

// TestBeaconCounts_ParticipantsOtherErrorFails: any other ParticipantCounts failure is a failure (exit 1) with no
// partial counts on stdout, as a failing beacon count is.
func TestBeaconCounts_ParticipantsOtherErrorFails(t *testing.T) {
	t.Parallel()
	for _, perr := range []error{errors.New("firestore down"), status.Error(codes.Unavailable, "firestore down")} {
		s := &fakeBeaconStats{counts: beacons.Counts{Open: 3}, perr: perr}
		code, out, errOut := runBeaconCounts(s, "beacon", "counts", "--project", "dzeroth-dev")
		if code != 1 || out != "" || !strings.Contains(errOut, "firestore down") || strings.Contains(errOut, "unavailable") {
			t.Fatalf("perr=%v: code=%d stdout=%q stderr=%q, want 1, empty stdout and the error", perr, code, out, errOut)
		}
	}
}

// TestBeaconCounts_StoreErrorPrintsNothing: a failing read is a failure (exit 1) with no partial counts on stdout.
func TestBeaconCounts_StoreErrorPrintsNothing(t *testing.T) {
	t.Parallel()
	s := &fakeBeaconStats{err: errors.New("firestore down")}
	code, out, errOut := runBeaconCounts(s, "beacon", "counts", "--project", "dzeroth-dev")
	if code != 1 || out != "" || !strings.Contains(errOut, "firestore down") {
		t.Fatalf("code=%d stdout=%q stderr=%q, want 1, empty stdout and the error", code, out, errOut)
	}
}

// TestBeaconCounts_Usage: counts takes --project only; an id, --dry-run, --report or --note is a usage error and
// nothing is read.
func TestBeaconCounts_Usage(t *testing.T) {
	t.Parallel()
	tests := []struct {
		name string
		args []string
		want string
	}{
		{"no project", []string{"beacon", "counts"}, "--project is required"},
		{"positional id", []string{"beacon", "counts", testBeaconID, "--project", "dzeroth-dev"}, "unexpected argument"},
		{"dry-run", []string{"beacon", "counts", "--dry-run", "--project", "dzeroth-dev"}, "counts is read-only"},
		{"report", []string{"beacon", "counts", "--report", testListReportID, "--project", "dzeroth-dev"}, "counts is read-only"},
		{"note", []string{"beacon", "counts", "--note", "x", "--project", "dzeroth-dev"}, "counts is read-only"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			s := &fakeBeaconStats{}
			code, _, errOut := runBeaconCounts(s, tt.args...)
			if code != 2 || !strings.Contains(errOut, tt.want) {
				t.Fatalf("code=%d stderr=%q, want 2 containing %q", code, errOut, tt.want)
			}
			if s.calls != 0 {
				t.Errorf("a usage error read the counts: calls=%d", s.calls)
			}
		})
	}
}

// Not parallel: the printed beacon_hash is keyed by CURSOR_HMAC_KEY from the environment.
func TestBeacon_ClearArea(t *testing.T) {
	hash := keyedAuditUIDHash(t, testBeaconID)
	f := &fakeBeacons{exists: true, area: true}
	steps := []struct {
		name string
		args []string
		want []string
		not  []string
	}{
		{"dry-run writes nothing", []string{"beacon", "clear-area", testBeaconID, "--dry-run"}, []string{"has_area=true", "would remove it", "beacon_hash=" + hash}, []string{"audit:"}},
		{"clear", []string{"beacon", "clear-area", testBeaconID}, []string{"area cleared: beacon_hash=" + hash, "wrote=true", "leaves Explore Nearby"}, nil},
		{"clear again", []string{"beacon", "clear-area", testBeaconID}, []string{"no area", "wrote=false"}, nil},
		{"dry-run without an area", []string{"beacon", "clear-area", testBeaconID, "--dry-run"}, []string{"has_area=false", "would write nothing"}, nil},
	}
	for _, s := range steps {
		code, out, errOut := runBeacon(f, &fakeOps{}, "", append(s.args, "--project", "dzeroth-dev")...)
		if code != 0 {
			t.Fatalf("%s: code %d stderr %q", s.name, code, errOut)
		}
		for _, w := range s.want {
			if !strings.Contains(out, w) {
				t.Errorf("%s: output lacks %q:\n%s", s.name, w, out)
			}
		}
		for _, n := range s.not {
			if strings.Contains(out, n) {
				t.Errorf("%s: output has %q:\n%s", s.name, n, out)
			}
		}
		for _, secret := range []string{testBeaconID, "in.blr", "SECRET TITLE", "secret-organiser"} {
			if strings.Contains(out, secret) {
				t.Errorf("%s: output carries %q:\n%s", s.name, secret, out)
			}
		}
	}
	if f.clears != 1 {
		t.Errorf("writes = %d, want 1", f.clears)
	}
}

func TestBeacon_ClearAreaRefusals(t *testing.T) {
	t.Parallel()
	for _, tc := range []struct {
		name string
		args []string
		code int
		want string
	}{
		{"no id", []string{"beacon", "clear-area"}, 2, "needs the beacon id"},
		{"bad id", []string{"beacon", "clear-area", "123"}, 2, "19 digits"},
		{"report", []string{"beacon", "clear-area", testBeaconID, "--report", testListReportID}, 2, "no --report"},
		{"missing beacon", []string{"beacon", "clear-area", testBeaconID}, 1, "no such beacon"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			f := &fakeBeacons{area: true}
			if tc.name != "missing beacon" {
				f.exists = true
			}
			code, _, errOut := runBeacon(f, &fakeOps{}, "", append(tc.args, "--project", "dzeroth-dev")...)
			if code != tc.code || !strings.Contains(errOut, tc.want) || f.clears != 0 {
				t.Errorf("code=%d stderr=%q clears=%d, want %d containing %q", code, errOut, f.clears, tc.code, tc.want)
			}
		})
	}
	f := &fakeBeacons{exists: true, area: true}
	if code, _, _ := runBeacon(f, &fakeOps{}, "nope\n", "beacon", "clear-area", testBeaconID, "--project", "dzeroth-prod"); code != 1 || f.clears != 0 {
		t.Errorf("prod without confirmation: code=%d clears=%d", code, f.clears)
	}
}

// fakeTTLBackfiller serves pages of a fixed size and records each call's cursor and dry-run flag.
type fakeTTLBackfiller struct {
	pages  []beacons.MembershipBackfillPage
	afters []string
	dry    []bool
	err    error
}

func (f *fakeTTLBackfiller) BackfillMembershipTTL(_ context.Context, after string, _ int, dryRun bool, _ time.Time) (beacons.MembershipBackfillPage, error) {
	f.afters = append(f.afters, after)
	f.dry = append(f.dry, dryRun)
	if f.err != nil {
		return beacons.MembershipBackfillPage{}, f.err
	}
	p := f.pages[0]
	f.pages = f.pages[1:]
	return p, nil
}

func TestBeaconBackfillMembershipTTL_PagesAndPrintsCountsOnly(t *testing.T) {
	f := &fakeTTLBackfiller{pages: []beacons.MembershipBackfillPage{
		{Scanned: 400, Stamped: 10, Dangling: 2, Next: "users/u1/beaconMemberships/0000000000000000001"},
		{Scanned: 7, Stamped: 1},
	}}
	var out bytes.Buffer
	now := func() time.Time { return time.Date(2026, 12, 11, 0, 0, 0, 0, time.UTC) }
	if err := beaconBackfillMembershipTTL(context.Background(), f, "dzeroth-dev", false, &out, now); err != nil {
		t.Fatal(err)
	}
	if fmt.Sprint(f.afters) != "[ users/u1/beaconMemberships/0000000000000000001]" || f.dry[0] || f.dry[1] {
		t.Fatalf("calls = %v dry %v", f.afters, f.dry)
	}
	got := out.String()
	for _, want := range []string{"memberships_scanned=407\n", "memberships_stamped_from_beacon=11\n", "memberships_stamped_dangling=2\n", "dry_run=false"} {
		if !strings.Contains(got, want) {
			t.Errorf("output %q lacks %q", got, want)
		}
	}
	if strings.Contains(got, "u1") || strings.Contains(got, "0000000000000000001") {
		t.Errorf("output leaks an id: %q", got)
	}
}

func TestBeaconBackfillMembershipTTL_DryRunAndErrors(t *testing.T) {
	f := &fakeTTLBackfiller{pages: []beacons.MembershipBackfillPage{{Scanned: 3, Stamped: 3}}}
	var out bytes.Buffer
	if err := beaconBackfillMembershipTTL(context.Background(), f, "p", true, &out, time.Now); err != nil || !f.dry[0] || !strings.Contains(out.String(), "memberships_would_stamp_from_beacon=3") {
		t.Fatalf("dry run: %v %v %q", err, f.dry, out.String())
	}
	if err := beaconBackfillMembershipTTL(context.Background(), &fakeTTLBackfiller{err: errors.New("boom")}, "p", false, &out, time.Now); err == nil {
		t.Fatal("store error swallowed")
	}
	if err := beaconBackfillMembershipTTL(context.Background(), nil, "p", false, &out, time.Now); err == nil {
		t.Fatal("nil backfiller accepted")
	}
	if err := parseBeaconArgs("backfill-membership-ttl", "", modArgs{report: "r"}); err == nil {
		t.Fatal("--report accepted")
	}
	if err := parseBeaconArgs("backfill-membership-ttl", "", modArgs{dryRun: true}); err != nil {
		t.Fatalf("--dry-run refused: %v", err)
	}
}

// fakeRestamper serves pages and records each call's cursor, dry-run flag and catalogue.
type fakeRestamper struct {
	pages  []beacons.AreaRestampPage
	afters []string
	dry    []bool
	cats   []location.Catalog
	err    error
}

func (f *fakeRestamper) RestampAreas(_ context.Context, cat location.Catalog, after string, _ int, dryRun bool, _ time.Time) (beacons.AreaRestampPage, error) {
	f.afters, f.dry, f.cats = append(f.afters, after), append(f.dry, dryRun), append(f.cats, cat)
	if f.err != nil {
		return beacons.AreaRestampPage{}, f.err
	}
	p := f.pages[0]
	f.pages = f.pages[1:]
	return p, nil
}

func TestBeaconRestampAreas_PagesAndPrintsCountsOnly(t *testing.T) {
	cat, err := location.DefaultCatalog()
	if err != nil {
		t.Fatal(err)
	}
	f := &fakeRestamper{pages: []beacons.AreaRestampPage{
		{Scanned: 400, WithArea: 30, Restamped: 4, Unresolved: 1, Next: "0000000000000000001"},
		{Scanned: 9, WithArea: 2, Restamped: 1},
	}}
	var out bytes.Buffer
	now := func() time.Time { return time.Date(2026, 12, 18, 0, 0, 0, 0, time.UTC) }
	if err := beaconRestampAreas(context.Background(), f, cat, "dzeroth-dev", false, &out, now); err != nil {
		t.Fatal(err)
	}
	if fmt.Sprint(f.afters) != "[ 0000000000000000001]" || f.dry[0] || f.dry[1] || f.cats[0] != location.Catalog(cat) {
		t.Fatalf("calls = %v dry %v", f.afters, f.dry)
	}
	got := out.String()
	for _, want := range []string{fmt.Sprintf("catalogue_version=%d\n", cat.Version()), "beacons_scanned=409\n", "plans_live_with_area=32\n", "plans_restamped=5\n", "plans_area_unresolved=1\n", "dry_run=false"} {
		if !strings.Contains(got, want) {
			t.Errorf("output %q lacks %q", got, want)
		}
	}
	if strings.Contains(got, "0000000000000000001") || strings.Contains(got, "in.") {
		t.Errorf("output leaks an id or an area: %q", got)
	}
}

func TestBeaconRestampAreas_DryRunAndErrors(t *testing.T) {
	cat, err := location.DefaultCatalog()
	if err != nil {
		t.Fatal(err)
	}
	f := &fakeRestamper{pages: []beacons.AreaRestampPage{{Scanned: 3, WithArea: 2, Restamped: 2}}}
	var out bytes.Buffer
	if err := beaconRestampAreas(context.Background(), f, cat, "p", true, &out, time.Now); err != nil || !f.dry[0] || !strings.Contains(out.String(), "plans_would_restamp=2") {
		t.Fatalf("dry run: %v %v %q", err, f.dry, out.String())
	}
	if err := beaconRestampAreas(context.Background(), &fakeRestamper{err: errors.New("boom")}, cat, "p", false, &out, time.Now); err == nil {
		t.Fatal("store error swallowed")
	}
	if err := beaconRestampAreas(context.Background(), nil, cat, "p", false, &out, time.Now); err == nil {
		t.Fatal("nil restamper accepted")
	}
	if err := beaconRestampAreas(context.Background(), f, nil, "p", false, &out, time.Now); err == nil {
		t.Fatal("nil catalogue accepted")
	}
	if err := parseBeaconArgs("restamp-areas", "", modArgs{note: "n"}); err == nil {
		t.Fatal("--note accepted")
	}
	if err := parseBeaconArgs("restamp-areas", "", modArgs{dryRun: true}); err != nil {
		t.Fatalf("--dry-run refused: %v", err)
	}
}

// One run reaches the last row however many there are. It used to stop after 500 pages and ask for another run, which began at the
// first row again and so never came further.
func TestBeaconBackfills_FinishInOneRun(t *testing.T) {
	const pages = 750
	ttl, restamp := &fakeTTLBackfiller{}, &fakeRestamper{}
	for i := range pages {
		next := fmt.Sprintf("%019d", i+1)
		if i == pages-1 {
			next = ""
		}
		ttl.pages = append(ttl.pages, beacons.MembershipBackfillPage{Scanned: 1, Next: next})
		restamp.pages = append(restamp.pages, beacons.AreaRestampPage{Scanned: 1, Next: next})
	}
	cat, err := location.DefaultCatalog()
	if err != nil {
		t.Fatal(err)
	}
	var out bytes.Buffer
	if err := beaconBackfillMembershipTTL(context.Background(), ttl, "p", false, &out, time.Now); err != nil {
		t.Fatal(err)
	}
	if err := beaconRestampAreas(context.Background(), restamp, cat, "p", false, &out, time.Now); err != nil {
		t.Fatal(err)
	}
	if len(ttl.pages) != 0 || len(restamp.pages) != 0 {
		t.Fatalf("pages left: %d memberships, %d areas\n%s", len(ttl.pages), len(restamp.pages), out.String())
	}
}
