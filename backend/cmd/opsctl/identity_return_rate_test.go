package main

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// fakeCohort is users ordered by createdAt behind the return-rate command, with ScanReturnCohort's window and paging.
type fakeCohort struct {
	rows  []identity.ReturnCohortRow
	err   error
	calls int
}

func (f *fakeCohort) ScanReturnCohort(_ context.Context, from, to time.Time, after *identity.ReturnCohortRow, limit int) ([]identity.ReturnCohortRow, error) {
	f.calls++
	if f.err != nil {
		return nil, f.err
	}
	var out []identity.ReturnCohortRow
	past := after == nil
	for _, r := range f.rows {
		if r.CreatedAt.Before(from) || !r.CreatedAt.Before(to) {
			continue
		}
		if past && len(out) < limit {
			out = append(out, r)
		}
		past = past || r.UID == after.UID
	}
	return out, nil
}

var (
	returnRateNow  = time.Date(2027, 3, 31, 9, 0, 0, 0, time.UTC)
	returnRateAsOf = time.Date(2027, 3, 31, 0, 0, 0, 0, istZone)
)

// person is an ACTIVE account created age before --as-of and last used seenAfter after that.
func person(n int, age, seenAfter time.Duration) identity.ReturnCohortRow {
	created := returnRateAsOf.Add(-age)
	return identity.ReturnCohortRow{UID: fmt.Sprintf("uidReturn%04dAbCdEfGhIjKl", n), Active: true, CreatedAt: created, LastSeenAt: created.Add(seenAfter)}
}

func runReturnRate(f *fakeCohort, args ...string) (code int, stdout, stderr string, opened bool) {
	var out, errOut bytes.Buffer
	open := func(context.Context, string) (*backends, error) {
		opened = true
		return &backends{returnCohort: f, close: func() {}}, nil
	}
	code = run(context.Background(), append([]string{"identity", "return-rate"}, args...), strings.NewReader(""), &out, &errOut, open,
		func() time.Time { return returnRateNow })
	return code, out.String(), errOut.String(), opened
}

const day = 24 * time.Hour

func TestReturnRate_WindowAndThirtyDays(t *testing.T) {
	f := &fakeCohort{}
	add := func(n, times int, age, seen time.Duration) {
		for i := range times {
			f.rows = append(f.rows, person(n+i, age, seen))
		}
	}
	add(0, 1, 67*day+time.Second, 40*day)   // a moment too old: not counted
	add(1, 40, 67*day, 30*day)              // the first moment of the window, seen on day 30: back
	add(41, 58, 50*day, 30*day-time.Second) // seen on day 29: not back
	add(99, 1, 40*day, 0)                   // only ever signed up
	add(100, 1, 37*day+time.Second, 36*day) // the last moment of the window: back
	add(101, 1, 37*day, 31*day)             // too new: not counted
	never := person(102, 45*day, 0)         // no session known
	never.LastSeenAt = time.Time{}
	suspended := person(103, 45*day, 40*day)
	suspended.Active = false
	f.rows = append(f.rows, never, suspended)

	code, out, errOut, _ := runReturnRate(f, "--project", "demo-x", "--as-of", "2027-03-31")
	if want := "return-rate project=demo-x as_of=2027-03-31 counted=101 returned=41: 40.6 in 100 came back\n"; code != 0 || out != want {
		t.Fatalf("code %d, stdout %q, stderr %q; want %q", code, out, errOut, want)
	}
}

func TestReturnRate_TooFewToJudge(t *testing.T) {
	f := &fakeCohort{}
	for i := range returnRateMinCounted - 1 {
		f.rows = append(f.rows, person(i, 50*day, 45*day))
	}
	code, out, _, _ := runReturnRate(f, "--project", "demo-x", "--as-of", "2027-03-31")
	if code != 0 || !strings.Contains(out, "counted=99 returned=99: too few to judge") || strings.Contains(out, "in 100") {
		t.Fatalf("code %d, stdout %q", code, out)
	}
}

func TestReturnRate_ReadsEveryPage(t *testing.T) {
	f := &fakeCohort{}
	for i := range 2*identity.ReturnCohortPage + 1 {
		f.rows = append(f.rows, person(i, 50*day, 45*day))
	}
	code, out, _, _ := runReturnRate(f, "--project", "demo-x", "--as-of", "2027-03-31")
	if code != 0 || f.calls != 3 || !strings.Contains(out, "counted=601 returned=601: 100.0 in 100") {
		t.Fatalf("code %d after %d calls, stdout %q", code, f.calls, out)
	}
}

func TestReturnRate_ExcludesListedAccountsAndNamesNobody(t *testing.T) {
	f := &fakeCohort{}
	for i := range 103 {
		f.rows = append(f.rows, person(i, 50*day, 45*day))
	}
	file := filepath.Join(t.TempDir(), "starters.txt")
	if err := os.WriteFile(file, []byte("# starter accounts\n"+f.rows[0].UID+"\n\n  "+f.rows[1].UID+"  \n"), 0o600); err != nil {
		t.Fatal(err)
	}
	code, out, errOut, _ := runReturnRate(f, "--project", "demo-x", "--as-of", "2027-03-31", "--exclude-file", file)
	if code != 0 || !strings.Contains(out, "counted=101 returned=101") {
		t.Fatalf("code %d, stdout %q, stderr %q", code, out, errOut)
	}
	if strings.Contains(out+errOut, "uidReturn") {
		t.Fatalf("output names an account: %q %q", out, errOut)
	}
}

func TestReturnRate_ErrorsNameNoAccount(t *testing.T) {
	f := &fakeCohort{err: errors.New("rpc error: users/uidReturn0001AbCdEfGhIjKl is locked")}
	code, out, errOut, _ := runReturnRate(f, "--project", "demo-x", "--as-of", "2027-03-31")
	if code != 1 || out != "" || errOut == "" || strings.Contains(errOut, "uidReturn") {
		t.Fatalf("code %d, stdout %q, stderr %q", code, out, errOut)
	}
}

func TestReturnRate_UsageErrorsOpenNothing(t *testing.T) {
	bad := filepath.Join(t.TempDir(), "handles.txt")
	if err := os.WriteFile(bad, []byte("@someone\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	for _, args := range [][]string{
		{"--as-of", "2027-03-31"},
		{"--project", "demo-x"},
		{"--project", "demo-x", "--as-of", "31-03-2027"},
		{"--project", "demo-x", "--as-of", "2027-04-02"},
		{"--project", "demo-x", "--as-of", "2027-01-31"},
		{"--project", "demo-x", "--as-of", "2027-03-31", "stray"},
		{"--project", "demo-x", "--as-of", "2027-03-31", "--exclude-file", bad},
		{"--project", "demo-x", "--as-of", "2027-03-31", "--exclude-file", bad + ".missing"},
	} {
		f := &fakeCohort{}
		code, _, errOut, opened := runReturnRate(f, args...)
		if code != 2 || opened || f.calls != 0 || strings.Contains(errOut, "someone") {
			t.Errorf("%v: code %d, opened %v, stderr %q; want 2 with nothing opened", args, code, opened, errOut)
		}
	}
}
