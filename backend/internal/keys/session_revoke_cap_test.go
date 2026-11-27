package keys

import (
	"bufio"
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// The per-uid daily cap on the REMOTE removal's refresh-token revoke (KEYS_SESSION_REVOKES_PER_DAY, H1 review L6). Over
// the cap the removal still succeeds and the cut is still written; only the Admin call is skipped, with a WARN in the
// auth_admin_op family (outcome capped) and sessions_revoked=false on the request line.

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

// remove registers device i (unless retry) and REMOTE-removes it with a sign-in a minute old (stale on a retry: the id is
// marked, so no sign-in is needed).
func (r *revokeCapRig) remove(t *testing.T, i int, retry bool) removed {
	t.Helper()
	id := capDevID(i)
	authTime := r.clk.t.Add(-time.Minute).Truncate(time.Second)
	if retry {
		authTime = r.clk.t.Add(-time.Hour)
	} else {
		mustRegister(t, r.svc, id, sigKey(byte(i)))
	}
	r.repo.ops = nil
	ctx, info := signedIn(authTime)
	res, err := r.svc.RemoveDevice(ctx, uidA, id, RemoveRemote)
	v, _ := info.Get(fieldSessionsRevoked)
	s, _ := info.Get(fieldRevokeSkipped)
	return removed{res: res, err: err, ops: slices.Clone(r.repo.ops), revoked: v, skipped: s}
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

// TestRemoveDevice_RevokeCap: under and at the cap each removal revokes; over it the removal still succeeds with the cut
// written and noted (other_sessions_ended stays true), the Admin call is skipped, revokeDone stays unset, the device is
// swept, and one WARN in the auth_admin_op family carries only the uid hash. The next IST day revokes again.
func TestRemoveDevice_RevokeCap(t *testing.T) {
	r := newRevokeCapRig(t, 2)
	wantRevoked(t, r.remove(t, 1, false)) // under the cap
	wantRevoked(t, r.remove(t, 2, false)) // at the cap: the last unit
	if n := len(r.cappedLines(t)); n != 0 {
		t.Fatalf("%d capped lines under and at the cap, want 0", n)
	}

	got := r.remove(t, 3, false) // over the cap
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
	lines := r.cappedLines(t)
	if len(lines) != 1 {
		t.Fatalf("capped lines = %d, want 1: %s", len(lines), r.logs.String())
	}
	if n := r.cappedMetricLines(t); n != 1 {
		t.Fatalf("lines with auth_admin_op=revoke_sessions outcome=capped = %d, want exactly 1 per capped removal: %s", n, r.logs.String())
	}
	want := map[string]any{"level": "WARN", "uid_hash": logger.HashUID(uidA), "auth_admin_op": "revoke_sessions", "outcome": "capped",
		"account_job": "session_cut", "actor": "caller"}
	for f, v := range want {
		if lines[0][f] != v {
			t.Errorf("capped line %s = %v, want %v", f, lines[0][f], v)
		}
	}
	if len(lines[0]) != len(want)+2 { // + time, msg
		t.Errorf("capped line has extra fields: %v", lines[0])
	}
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

// TestRemoveDevice_RevokeCapRetries: a retry of an already-revoked mark spends nothing (it never reaches the Admin call);
// only a successful revoke counts (Fix 1): no cut to revoke for, a C1 refusal and a failed Admin call (inline retry
// included) all refund their unit, while a revoke whose revokeDone note then fails keeps it (the Admin call did revoke).
func TestRemoveDevice_RevokeCapRetries(t *testing.T) {
	t.Run("retries of a revoked mark spend nothing", func(t *testing.T) {
		r := newRevokeCapRig(t, 2)
		wantRevoked(t, r.remove(t, 1, false))
		for range 5 {
			got := r.remove(t, 1, true)
			if got.err != nil || !got.res.OtherSessionsEnded || slices.Contains(got.ops, "RevokeSessionsAt") || got.skipped != nil {
				t.Fatalf("retry = %+v; want ended, no revoke, not capped", got)
			}
		}
		if spent := r.cap.Spent(uidA); spent != 1 {
			t.Fatalf("spent = %d after one revoke and five retries, want 1", spent)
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
		{"no cut to revoke for: no Admin call, refunded", fmt.Errorf("adapter: %w", ErrNoCutToRevoke), nil, 0, false},
		{"a C1 refusal: no Admin call, refunded", fmt.Errorf("adapter: %w", ErrRevokeRefused), nil, 0, true},
		{"a failed Admin call (and its inline retry) refunds", errors.New("auth down"), nil, 0, true},
		{"a revoke whose revokeDone note fails keeps its unit", nil, errors.New("firestore down"), 1, true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			r := newRevokeCapRig(t, 1)
			r.revoker.err, r.repo.revokeDoneErr = tc.err, tc.markErr
			got := r.remove(t, 1, false)
			if (got.err != nil) != tc.wantErr {
				t.Fatalf("err = %v, want error %v", got.err, tc.wantErr)
			}
			if spent := r.cap.Spent(uidA); spent != tc.wantSpent {
				t.Errorf("spent = %d, want %d", spent, tc.wantSpent)
			}
			if len(r.cappedLines(t)) != 0 {
				t.Error("an attempt under the cap logged capped")
			}
		})
	}
	t.Run("retries through an Auth outage never use up the cap; the retry after it revokes", func(t *testing.T) {
		r := newRevokeCapRig(t, 1)
		r.revoker.err = errors.New("auth down")
		plainUnavailable(t, r.remove(t, 1, false).err)
		for range 10 { // more retries than the cap allows units
			plainUnavailable(t, r.remove(t, 1, true).err)
		}
		if spent := r.cap.Spent(uidA); spent != 0 {
			t.Fatalf("spent = %d after only failed revokes, want 0", spent)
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
		if n := len(r.cappedLines(t)); n != 0 || r.cap.Spent(uidA) != 1 {
			t.Errorf("capped lines = %d, spent = %d; want 0, 1", n, r.cap.Spent(uidA))
		}
	})
}

// TestRemoveDevice_RevokeCapOff: no cap (KEYS_SESSION_REVOKES_PER_DAY=0, a nil cap) revokes on every removal.
func TestRemoveDevice_RevokeCapOff(t *testing.T) {
	r := newRevokeCapRig(t, 0)
	if r.cap != nil {
		t.Fatal("the rig built a cap at 0")
	}
	for i := 1; i <= 12; i++ {
		wantRevoked(t, r.remove(t, i, false))
	}
	if r.revoker.calls != 12 || len(r.cappedLines(t)) != 0 {
		t.Errorf("Admin revokes = %d, capped lines = %d; want 12, 0", r.revoker.calls, len(r.cappedLines(t)))
	}
}
