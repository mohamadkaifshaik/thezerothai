package keys

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// The two IST-day caps on the REMOTE removal's refresh-token revoke (H1 review L6, fix round 2): a fixed per-(uid, cut)
// cap (RevokesPerCutPerDay = 3) and the per-uid backstop (KEYS_SESSION_REVOKES_PER_DAY, default 50, 0 = off). Over
// either cap the removal still succeeds, writes the cut and sweeps the device; only the Admin call is skipped, with one
// WARN in the auth_admin_op family (outcome capped, cap=cut|uid) and sessions_revoked=false on the request line.

// revokeCapRig is newRevokeService with a revoke cap (nil = off) on the service clock.
type revokeCapRig struct {
	svc     Service
	repo    *fakeRepo
	clk     *fakeClock
	cutter  *fakeCutter
	revoker *fakeRevoker
	cap     *ratelimit.DailyCap
	logs    *bytes.Buffer
}

func newRevokeCapRig(t *testing.T, limit int64) *revokeCapRig {
	t.Helper()
	repo, clk := newFakeRepo(), &fakeClock{t: t0}
	r := &revokeCapRig{repo: repo, clk: clk, cutter: &fakeCutter{repo: repo}, revoker: &fakeRevoker{repo: repo}, logs: &bytes.Buffer{}}
	if limit > 0 {
		r.cap = ratelimit.NewDailyCap(limit).WithClock(clk.now)
	}
	r.svc = New(Deps{Repo: repo, Now: clk.now, ReauthMaxAge: testReauthMaxAge, Flags: cutFlags{on: map[string]bool{uidA: true}},
		Sessions: r.cutter, Revoke: r.revoker, RevokeCap: r.cap, Log: slog.New(slog.NewJSONHandler(r.logs, nil))})
	return r
}

// capDevID is the i-th device id of a rig (16-64 characters of [A-Za-z0-9_-]).
func capDevID(i int) string { return fmt.Sprintf("device-revoke-%04d", i) }

// removed is one REMOTE removal's observable result.
type removed struct {
	res     RemoveResult
	err     error
	ops     []string
	revoked any // sessions_revoked on the request line (nil = unset)
	skipped any // sessions_revoke_skipped
}

// cutCap returns the service's internal per-(uid, cut) DailyCap for refund assertions.
func (r *revokeCapRig) cutCap() *ratelimit.DailyCap { return r.svc.(*service).cutCap }

// removeAt registers device i (unless retry) and REMOTE-removes it with the given sign-in time.
func (r *revokeCapRig) removeAt(t *testing.T, i int, authTime time.Time, retry bool) removed {
	t.Helper()
	id := capDevID(i)
	if !retry {
		mustRegister(t, r.svc, id, sigKey(byte(i)))
	}
	r.repo.ops = nil
	ctx, info := signedIn(authTime)
	res, err := r.svc.RemoveDevice(ctx, uidA, id, RemoveRemote)
	v, _ := info.Get(fieldSessionsRevoked)
	s, _ := info.Get(fieldRevokeSkipped)
	return removed{res: res, err: err, ops: slices.Clone(r.repo.ops), revoked: v, skipped: s}
}

// remove registers device i (unless retry) and REMOTE-removes it with a sign-in a minute old (stale on a retry: the id is
// marked, so no sign-in is needed).
func (r *revokeCapRig) remove(t *testing.T, i int, retry bool) removed {
	t.Helper()
	authTime := r.clk.t.Add(-time.Minute).Truncate(time.Second)
	if retry {
		authTime = r.clk.t.Add(-time.Hour)
	}
	return r.removeAt(t, i, authTime, retry)
}

// logLines are the rig's log records.
func (r *revokeCapRig) logLines(t *testing.T) []map[string]any {
	t.Helper()
	var out []map[string]any
	sc := bufio.NewScanner(bytes.NewReader(r.logs.Bytes()))
	for sc.Scan() {
		var m map[string]any
		if err := json.Unmarshal(sc.Bytes(), &m); err != nil {
			t.Fatalf("log line %q: %v", sc.Text(), err)
		}
		out = append(out, m)
	}
	return out
}

// cappedLines are the keys_session_revoke_capped records in the rig's log.
func (r *revokeCapRig) cappedLines(t *testing.T) []map[string]any {
	t.Helper()
	var out []map[string]any
	for _, m := range r.logLines(t) {
		if m["msg"] == "keys_session_revoke_capped" {
			out = append(out, m)
		}
	}
	return out
}

// cappedMetricLines counts the records the alert's log-based metric counts as a capped revoke, whatever their message:
// auth_admin_op="revoke_sessions" AND outcome="capped". The C4 alert counts outcome IN (ok, capped), so a capped removal
// must write exactly one such line (coordination note from the monitoring PR).
func (r *revokeCapRig) cappedMetricLines(t *testing.T) int {
	t.Helper()
	n := 0
	for _, m := range r.logLines(t) {
		if m["auth_admin_op"] == "revoke_sessions" && m["outcome"] == "capped" {
			n++
		}
	}
	return n
}

var (
	opsRevoked = []string{"MarkRemoved", "EndSessionsBefore", "MarkCutDone", "RevokeSessionsAt", "MarkRevokeDone", "Remove"}
	opsCapped  = []string{"MarkRemoved", "EndSessionsBefore", "MarkCutDone", "Remove"}
)

func wantRevoked(t *testing.T, got removed) {
	t.Helper()
	if got.err != nil || !got.res.OtherSessionsEnded || got.revoked != true || got.skipped != nil || !slices.Equal(got.ops, opsRevoked) {
		t.Fatalf("removal = %+v; want revoked (ops %v)", got, opsRevoked)
	}
}

func wantCappedLine(t *testing.T, line map[string]any, wantCap string) {
	t.Helper()
	want := map[string]any{"level": "WARN", "uid_hash": logger.HashUID(uidA), "auth_admin_op": "revoke_sessions", "outcome": "capped",
		"account_job": "session_cut", "actor": "caller", "cap": wantCap}
	for f, v := range want {
		if line[f] != v {
			t.Errorf("capped line %s = %v, want %v", f, line[f], v)
		}
	}
	if len(line) != len(want)+2 { // + time, msg
		t.Errorf("capped line has extra fields: %v", line)
	}
}

// TestRemoveDevice_RevokeCap: under and at the per-uid backstop each removal revokes; over it the removal still succeeds
// with the cut written and noted (other_sessions_ended stays true), the Admin call is skipped, revokeDone stays unset,
// the device is swept, cutCap is rolled back so no unit leaks, and one WARN in the auth_admin_op family carries uid_hash
// and cap="uid". The next IST day revokes again.
func TestRemoveDevice_RevokeCap(t *testing.T) {
	r := newRevokeCapRig(t, 2)
	c1 := r.clk.t.Add(-3 * time.Minute).Truncate(time.Second)
	c2 := r.clk.t.Add(-2 * time.Minute).Truncate(time.Second)
	c3 := r.clk.t.Add(-1 * time.Minute).Truncate(time.Second)
	wantRevoked(t, r.removeAt(t, 1, c1, false)) // under the cap
	wantRevoked(t, r.removeAt(t, 2, c2, false)) // at the cap: the last unit
	if n := len(r.cappedLines(t)); n != 0 {
		t.Fatalf("%d capped lines under and at the cap, want 0", n)
	}

	got := r.removeAt(t, 3, c3, false) // over the per-uid backstop
	if got.err != nil {
		t.Fatalf("an over-cap removal failed: %v", got.err)
	}
	if !slices.Equal(got.ops, opsCapped) {
		t.Errorf("ops = %v, want %v (cut written, no revoke, swept)", got.ops, opsCapped)
	}
	if !got.res.OtherSessionsEnded {
		t.Error("other_sessions_ended = false over the cap; the cut was written")
	}
	if got.revoked != false || got.skipped != revokeSkippedCapped {
		t.Errorf("%s = %v, %s = %v; want false, %q", fieldSessionsRevoked, got.revoked, fieldRevokeSkipped, got.skipped, revokeSkippedCapped)
	}
	k := devKey(uidA, capDevID(3))
	if st := r.repo.cuts[k]; !st.CutDone || st.RevokeDone {
		t.Errorf("mark state = %+v, want the cut done and revokeDone unset", st)
	}
	if r.repo.find(uidA, capDevID(3)) >= 0 {
		t.Error("the over-cap device was not swept")
	}
	if r.revoker.calls != 2 {
		t.Errorf("Admin revokes = %d, want 2", r.revoker.calls)
	}
	if spent := r.cutCap().Spent(revokeCutCapKey(uidA, c3)); spent != 0 {
		t.Errorf("cutCap spent on uid-capped cut = %d, want 0 (rolled back)", spent)
	}
	lines := r.cappedLines(t)
	if len(lines) != 1 {
		t.Fatalf("capped lines = %d, want 1: %s", len(lines), r.logs.String())
	}
	if n := r.cappedMetricLines(t); n != 1 {
		t.Fatalf("lines with auth_admin_op=revoke_sessions outcome=capped = %d, want exactly 1 per capped removal: %s", n, r.logs.String())
	}
	wantCappedLine(t, lines[0], revokeCapUID)
	if out := r.logs.String(); strings.Contains(out, uidA) || strings.Contains(out, capDevID(3)) {
		t.Errorf("the log names the uid or the device: %s", out)
	}

	// A replay of the capped removal is still capped (nothing noted, nothing spent) and still succeeds.
	if again := r.remove(t, 3, true); again.err != nil || again.skipped != revokeSkippedCapped || r.revoker.calls != 2 {
		t.Errorf("replay over the cap = %+v (Admin revokes %d)", again, r.revoker.calls)
	}
	if n := r.cappedMetricLines(t); n != 2 {
		t.Errorf("capped metric lines after two capped calls = %d, want 2 (one each)", n)
	}

	// The next IST day (t0 is 17:30 IST; +7 h is 00:30 IST the day after) revokes again.
	r.clk.t = t0.Add(7 * time.Hour)
	wantRevoked(t, r.remove(t, 4, false))
}

// TestRemoveDevice_RevokeCapPerCut (fix round 2 R1): the fixed per-(uid, cut) cap of 3 stops repeated removals under
// one cut with cap="cut" without spending the per-uid backstop; a thief's 10 removals at cut C1 never block the owner's
// revoke at a newer cut C2; and distinct cuts are still bounded by the per-uid backstop with cap="uid".
func TestRemoveDevice_RevokeCapPerCut(t *testing.T) {
	t.Run("per-cut limit of 3 logs cap=cut and writes the cut", func(t *testing.T) {
		r := newRevokeCapRig(t, 50)
		c1 := r.clk.t.Add(-2 * time.Minute).Truncate(time.Second)
		for i := 1; i <= int(RevokesPerCutPerDay); i++ {
			wantRevoked(t, r.removeAt(t, i, c1, false))
		}
		got := r.removeAt(t, 4, c1, false)
		if got.err != nil || !got.res.OtherSessionsEnded || got.revoked != false || got.skipped != revokeSkippedCapped || !slices.Equal(got.ops, opsCapped) {
			t.Fatalf("4th removal at same cut = %+v; want capped with cut written", got)
		}
		if r.revoker.calls != int(RevokesPerCutPerDay) || r.cap.Spent(uidA) != RevokesPerCutPerDay {
			t.Errorf("revokes = %d, uid spent = %d; want %d each", r.revoker.calls, r.cap.Spent(uidA), RevokesPerCutPerDay)
		}
		lines := r.cappedLines(t)
		if len(lines) != 1 || r.cappedMetricLines(t) != 1 {
			t.Fatalf("capped lines = %d (metric %d), want 1", len(lines), r.cappedMetricLines(t))
		}
		wantCappedLine(t, lines[0], revokeCapCut)
	})

	t.Run("a thief's 10 removals at cut C1 do not stop a revoke at a newer cut C2", func(t *testing.T) {
		r := newRevokeCapRig(t, 50)
		c1 := r.clk.t.Add(-2 * time.Minute).Truncate(time.Second)
		c2 := r.clk.t.Add(-30 * time.Second).Truncate(time.Second)
		for i := 1; i <= 10; i++ {
			got := r.removeAt(t, i, c1, false)
			if i <= int(RevokesPerCutPerDay) {
				wantRevoked(t, got)
			} else if got.err != nil || !got.res.OtherSessionsEnded || got.revoked != false || got.skipped != revokeSkippedCapped {
				t.Fatalf("thief removal %d at C1 = %+v; want capped", i, got)
			}
		}
		if r.revoker.calls != int(RevokesPerCutPerDay) || r.cap.Spent(uidA) != RevokesPerCutPerDay {
			t.Fatalf("after 10 thief removals: revokes = %d, uid spent = %d; want %d", r.revoker.calls, r.cap.Spent(uidA), RevokesPerCutPerDay)
		}
		if lines := r.cappedLines(t); len(lines) != 10-int(RevokesPerCutPerDay) {
			t.Fatalf("capped lines at C1 = %d, want %d", len(lines), 10-int(RevokesPerCutPerDay))
		} else {
			for _, ln := range lines {
				wantCappedLine(t, ln, revokeCapCut)
			}
		}

		// Owner signs in freshly (cut C2 > C1) and removes the thief's device: it must revoke.
		wantRevoked(t, r.removeAt(t, 11, c2, false))
		if r.revoker.calls != int(RevokesPerCutPerDay)+1 {
			t.Errorf("Admin revokes after C2 = %d, want %d", r.revoker.calls, int(RevokesPerCutPerDay)+1)
		}
		if spent := r.cutCap().Spent(revokeCutCapKey(uidA, c2)); spent != 1 {
			t.Errorf("cutCap spent for C2 = %d, want 1", spent)
		}
		if spent := r.cap.Spent(uidA); spent != RevokesPerCutPerDay+1 {
			t.Errorf("uidCap spent after C2 = %d, want %d", spent, RevokesPerCutPerDay+1)
		}
	})

	t.Run("per-uid backstop caps distinct cuts with cap=uid", func(t *testing.T) {
		r := newRevokeCapRig(t, 4)
		for i := 1; i <= 4; i++ {
			cut := r.clk.t.Add(-time.Duration(10+i) * time.Second).Truncate(time.Second)
			wantRevoked(t, r.removeAt(t, i, cut, false))
		}
		c5 := r.clk.t.Add(-5 * time.Second).Truncate(time.Second)
		got := r.removeAt(t, 5, c5, false)
		if got.err != nil || !got.res.OtherSessionsEnded || got.revoked != false || got.skipped != revokeSkippedCapped {
			t.Fatalf("5th distinct-cut removal = %+v; want uid-capped", got)
		}
		if spent := r.cutCap().Spent(revokeCutCapKey(uidA, c5)); spent != 0 {
			t.Errorf("cutCap spent on uid-capped C5 = %d, want 0", spent)
		}
		lines := r.cappedLines(t)
		if len(lines) != 1 || r.cappedMetricLines(t) != 1 {
			t.Fatalf("capped lines = %d (metric %d), want 1", len(lines), r.cappedMetricLines(t))
		}
		wantCappedLine(t, lines[0], revokeCapUID)
	})
}

// TestRemoveDevice_RevokeCapRetries: a retry of an already-revoked mark spends nothing (it never reaches the Admin call);
// only a successful revoke counts (Fix 1 & Fix 2): no cut to revoke for, a C1 refusal and a failed Admin call (inline
// retry included) all refund BOTH caps (cutCap and revokeCap), while a revoke whose revokeDone note then fails keeps
// both (the Admin call did revoke).
func TestRemoveDevice_RevokeCapRetries(t *testing.T) {
	t.Run("retries of a revoked mark spend nothing", func(t *testing.T) {
		r := newRevokeCapRig(t, 2)
		cut := r.clk.t.Add(-time.Minute).Truncate(time.Second)
		wantRevoked(t, r.removeAt(t, 1, cut, false))
		for range 5 {
			got := r.remove(t, 1, true)
			if got.err != nil || !got.res.OtherSessionsEnded || slices.Contains(got.ops, "RevokeSessionsAt") || got.skipped != nil {
				t.Fatalf("retry = %+v; want ended, no revoke, not capped", got)
			}
		}
		if spent := r.cap.Spent(uidA); spent != 1 {
			t.Fatalf("uid spent = %d after one revoke and five retries, want 1", spent)
		}
		if spent := r.cutCap().Spent(revokeCutCapKey(uidA, cut)); spent != 1 {
			t.Fatalf("cut spent = %d after one revoke and five retries, want 1", spent)
		}
		wantRevoked(t, r.remove(t, 2, false)) // the second unit is still there
	})
	for _, tc := range []struct {
		name      string
		err       error
		markErr   error
		wantSpent int64
		wantErr   bool
	}{
		{"no cut to revoke for: no Admin call, refunds both caps", fmt.Errorf("adapter: %w", ErrNoCutToRevoke), nil, 0, false},
		{"a C1 refusal: no Admin call, refunds both caps", fmt.Errorf("adapter: %w", ErrRevokeRefused), nil, 0, true},
		{"a failed Admin call (and its inline retry) refunds both caps", errors.New("auth down"), nil, 0, true},
		{"a revoke whose revokeDone note fails keeps both caps", nil, errors.New("firestore down"), 1, true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			r := newRevokeCapRig(t, 1)
			cut := r.clk.t.Add(-time.Minute).Truncate(time.Second)
			r.revoker.err, r.repo.revokeDoneErr = tc.err, tc.markErr
			got := r.removeAt(t, 1, cut, false)
			if (got.err != nil) != tc.wantErr {
				t.Fatalf("err = %v, want error %v", got.err, tc.wantErr)
			}
			if spent := r.cap.Spent(uidA); spent != tc.wantSpent {
				t.Errorf("uid spent = %d, want %d", spent, tc.wantSpent)
			}
			if spent := r.cutCap().Spent(revokeCutCapKey(uidA, cut)); spent != tc.wantSpent {
				t.Errorf("cut spent = %d, want %d", spent, tc.wantSpent)
			}
			if len(r.cappedLines(t)) != 0 {
				t.Error("an attempt under the cap logged capped")
			}
		})
	}
	t.Run("retries through an Auth outage never use up either cap; the retry after it revokes", func(t *testing.T) {
		r := newRevokeCapRig(t, 1)
		cut := r.clk.t.Add(-time.Minute).Truncate(time.Second)
		r.revoker.err = errors.New("auth down")
		plainUnavailable(t, r.removeAt(t, 1, cut, false).err)
		for range 10 { // more retries than either cap allows
			plainUnavailable(t, r.remove(t, 1, true).err)
		}
		if uidSpent, cutSpent := r.cap.Spent(uidA), r.cutCap().Spent(revokeCutCapKey(uidA, cut)); uidSpent != 0 || cutSpent != 0 {
			t.Fatalf("spent after only failed revokes = uid:%d cut:%d, want 0/0", uidSpent, cutSpent)
		}
		r.revoker.err = nil
		got := r.remove(t, 1, true)
		if got.err != nil || got.revoked != true || got.skipped != nil || !got.res.OtherSessionsEnded {
			t.Fatalf("retry after the outage = %+v; want the removal finished with the revoke made", got)
		}
		if st := r.repo.cuts[devKey(uidA, capDevID(1))]; !st.RevokeDone {
			t.Errorf("mark state = %+v, want revokeDone", st)
		}
		if r.repo.find(uidA, capDevID(1)) >= 0 {
			t.Error("the retry did not sweep the device")
		}
		if n := len(r.cappedLines(t)); n != 0 || r.cap.Spent(uidA) != 1 || r.cutCap().Spent(revokeCutCapKey(uidA, cut)) != 1 {
			t.Errorf("capped lines = %d, uid spent = %d, cut spent = %d; want 0, 1, 1", n, r.cap.Spent(uidA), r.cutCap().Spent(revokeCutCapKey(uidA, cut)))
		}
	})
}

// TestRemoveDevice_RevokeCapOff: KEYS_SESSION_REVOKES_PER_DAY=0 (nil RevokeCap) turns off the per-uid backstop so
// distinct cuts are uncapped, while the fixed per-(uid, cut) cap of 3 still applies.
func TestRemoveDevice_RevokeCapOff(t *testing.T) {
	r := newRevokeCapRig(t, 0)
	if r.cap != nil {
		t.Fatal("the rig built a cap at 0")
	}
	for i := 1; i <= 12; i++ {
		cut := r.clk.t.Add(-time.Duration(i+10) * time.Second).Truncate(time.Second)
		wantRevoked(t, r.removeAt(t, i, cut, false))
	}
	if r.revoker.calls != 12 || len(r.cappedLines(t)) != 0 {
		t.Errorf("distinct cuts: Admin revokes = %d, capped lines = %d; want 12, 0", r.revoker.calls, len(r.cappedLines(t)))
	}
	// Same cut is still capped at RevokesPerCutPerDay (3) even with the per-uid backstop off.
	sameCut := r.clk.t.Add(-5 * time.Second).Truncate(time.Second)
	for i := 13; i <= 12+int(RevokesPerCutPerDay); i++ {
		wantRevoked(t, r.removeAt(t, i, sameCut, false))
	}
	got := r.removeAt(t, 20, sameCut, false)
	if got.err != nil || got.revoked != false || got.skipped != revokeSkippedCapped {
		t.Fatalf("4th removal at same cut with backstop off = %+v; want cut-capped", got)
	}
	lines := r.cappedLines(t)
	if len(lines) != 1 {
		t.Fatalf("capped lines = %d, want 1", len(lines))
	}
	wantCappedLine(t, lines[0], revokeCapCut)
}

// concCutter and concRevoker are thread-safe seams for TestRemoveDevice_RevokeCapConcurrent under -race.
type concCutter struct{}

func (concCutter) EndSessionsBefore(context.Context, string, time.Time) error { return nil }

type concRevoker struct{ calls atomic.Int64 }

func (c *concRevoker) RevokeSessionsAt(context.Context, string, time.Time) error {
	c.calls.Add(1)
	return nil
}

// TestRemoveDevice_RevokeCapConcurrent (fix round 2 R4): concurrent REMOTE removals racing through both caps never
// exceed the per-(uid, cut) limit or the per-uid backstop, and log the exact count of capped WARN lines under -race.
func TestRemoveDevice_RevokeCapConcurrent(t *testing.T) {
	run := func(t *testing.T, uidLimit int64, distinctCuts bool, wantRevokes int64, wantCap string) {
		t.Helper()
		const workers = 20
		repo := newFakeRepo()
		clk := &fakeClock{t: t0}
		revoker := &concRevoker{}
		uidCap := ratelimit.NewDailyCap(uidLimit).WithClock(clk.now)
		var logs bytes.Buffer
		svc := New(Deps{Repo: repo, Now: clk.now, ReauthMaxAge: testReauthMaxAge, Flags: cutFlags{on: map[string]bool{uidA: true}},
			Sessions: concCutter{}, Revoke: revoker, RevokeCap: uidCap, Log: slog.New(slog.NewJSONHandler(&logs, nil))})

		start := make(chan struct{})
		var wg sync.WaitGroup
		errs := make([]error, workers)
		for i := range workers {
			wg.Add(1)
			go func(idx int) {
				defer wg.Done()
				authTime := t0.Add(-time.Minute).Truncate(time.Second)
				if distinctCuts {
					authTime = t0.Add(-time.Duration(idx+1) * time.Second).Truncate(time.Second)
				}
				ctx, _ := signedIn(authTime)
				<-start
				res, err := svc.RemoveDevice(ctx, uidA, capDevID(idx+1), RemoveRemote)
				if err == nil && !res.OtherSessionsEnded {
					err = errors.New("OtherSessionsEnded = false")
				}
				errs[idx] = err
			}(i)
		}
		close(start)
		wg.Wait()

		for i, err := range errs {
			if err != nil {
				t.Errorf("worker %d: %v", i, err)
			}
		}
		if got := revoker.calls.Load(); got != wantRevokes {
			t.Errorf("concurrent Admin revokes = %d, want %d", got, wantRevokes)
		}
		if got := uidCap.Spent(uidA); got != wantRevokes {
			t.Errorf("uidCap spent = %d, want %d", got, wantRevokes)
		}
		var capped int
		sc := bufio.NewScanner(bytes.NewReader(logs.Bytes()))
		for sc.Scan() {
			var m map[string]any
			if err := json.Unmarshal(sc.Bytes(), &m); err != nil {
				t.Fatalf("log line %q: %v", sc.Text(), err)
			}
			if m["msg"] == "keys_session_revoke_capped" {
				capped++
				wantCappedLine(t, m, wantCap)
			}
		}
		if wantCapped := workers - int(wantRevokes); capped != wantCapped {
			t.Errorf("capped WARN lines = %d, want %d", capped, wantCapped)
		}
	}

	t.Run("same cut respects per-cut cap under race", func(t *testing.T) {
		run(t, 50, false, RevokesPerCutPerDay, revokeCapCut)
	})
	t.Run("distinct cuts respect per-uid backstop under race", func(t *testing.T) {
		run(t, 5, true, 5, revokeCapUID)
	})
}
