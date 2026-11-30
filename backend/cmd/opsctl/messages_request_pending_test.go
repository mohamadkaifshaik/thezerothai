package main

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"strings"
	"testing"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/internal/messaging"
)

// fakeRequestPending is a messaging.RequestPendingChecker that answers from a script and records the cursors it got.
type fakeRequestPending struct {
	pages  []messaging.RequestPendingPage
	errs   []error // errs[i] is returned by call i+1 instead of a page (nil = the next page)
	afters []string
}

func (f *fakeRequestPending) CheckRequestPendingPage(_ context.Context, after string) (messaging.RequestPendingPage, error) {
	f.afters = append(f.afters, after)
	if n := len(f.afters) - 1; n < len(f.errs) && f.errs[n] != nil {
		return messaging.RequestPendingPage{}, f.errs[n]
	}
	p := f.pages[0]
	f.pages = f.pages[1:]
	return p, nil
}

func runRequestPending(f *fakeRequestPending, in string, args ...string) (code int, stdout, stderr string, opened bool) {
	var out, errOut bytes.Buffer
	open := func(context.Context, string) (*backends, error) {
		opened = true
		return &backends{requestPending: f, close: func() {}}, nil
	}
	code = run(context.Background(), append([]string{"messages", "request-pending-check"}, args...), strings.NewReader(in), &out, &errOut, open, func() time.Time { return istNoon })
	return code, out.String(), errOut.String(), opened
}

const (
	rpCursor1 = "11111111111111111111111111111111"
	rpCursor2 = "22222222222222222222222222222222"
)

func TestRequestPendingCheck_ExitCodes(t *testing.T) {
	t.Parallel()
	tests := []struct {
		name     string
		pages    []messaging.RequestPendingPage
		wantCode int
		want     []string
	}{
		{"clean", []messaging.RequestPendingPage{
			{Last: rpCursor1, More: true, Conversations: 50, Fine: 47, Cleared: 1, RecipientGone: 1, RequesterGone: 1},
			{Last: rpCursor2, Conversations: 3, Fine: 3},
		}, 0, []string{"conversations=53 fine=50 missing=0 absent=0 cleared=1 recipient_gone=1 requester_gone=1 unjudged=0 mismatches=0", "(exit 0)"}},
		{"missing", []messaging.RequestPendingPage{{Last: rpCursor1, Conversations: 2, Fine: 1, Missing: 1}}, 3,
			[]string{"missing=1", "mismatches=1", "exit 3"}},
		{"absent", []messaging.RequestPendingPage{{Last: rpCursor1, Conversations: 1, Absent: 1}}, 3, []string{"absent=1", "mismatches=1"}},
		{"unjudged only", []messaging.RequestPendingPage{{Last: rpCursor1, Conversations: 1, Unjudged: 1}}, 3, []string{"unjudged=1", "mismatches=0", "found missing=0 absent=0 unjudged=1 (exit 3"}},
		{"nothing pending", []messaging.RequestPendingPage{{}}, 0, []string{"conversations=0", "mismatches=0"}},
	}
	for _, tt := range tests {
		f := &fakeRequestPending{pages: tt.pages}
		code, out, stderr, _ := runRequestPending(f, "", "--project", "dzeroth-dev")
		if code != tt.wantCode || stderr != "" {
			t.Errorf("%s: code=%d stderr=%q, want %d", tt.name, code, stderr, tt.wantCode)
		}
		for _, w := range tt.want {
			if !strings.Contains(out, w) {
				t.Errorf("%s: output lacks %q:\n%s", tt.name, w, out)
			}
		}
		if len(tt.pages) == 2 && (len(f.afters) != 2 || f.afters[0] != "" || f.afters[1] != rpCursor1) {
			t.Errorf("%s: cursors %v, want [\"\" %s]", tt.name, f.afters, rpCursor1)
		}
	}
}

// The verdict is the last line, in its fixed wording.
func TestRequestPendingCheck_FinalLine(t *testing.T) {
	t.Parallel()
	tests := []struct {
		name string
		page messaging.RequestPendingPage
		want string
	}{
		{"found", messaging.RequestPendingPage{Last: rpCursor1, Conversations: 6, Fine: 1, Missing: 2, Absent: 1, Unjudged: 2},
			"request-pending-check: found missing=2 absent=1 unjudged=2 (exit 3: look before E2EE flag-on)"},
		{"clean", messaging.RequestPendingPage{Last: rpCursor1, Conversations: 1, Fine: 1},
			"request-pending-check: every pending request's requester entry carries requestPending (exit 0)"},
	}
	for _, tt := range tests {
		_, out, _, _ := runRequestPending(&fakeRequestPending{pages: []messaging.RequestPendingPage{tt.page}}, "", "--project", "dzeroth-dev")
		lines := strings.Split(strings.TrimSuffix(out, "\n"), "\n")
		if got := lines[len(lines)-1]; got != tt.want {
			t.Errorf("%s: last line %q, want %q", tt.name, got, tt.want)
		}
	}
}

// driveLoop's call-cap error names the command's label, not "purge".
func TestDriveLoop_CapNamesLabel(t *testing.T) {
	t.Parallel()
	err := driveLoop(context.Background(), io.Discard, 0,
		func(_ context.Context, n int) (int, bool, error) { return n + 1, false, nil },
		func(n int) string { return fmt.Sprintf("page=%d", n) }, "request-pending-check")
	if err == nil || err.Error() != "request-pending-check: did not finish within the call limit" {
		t.Errorf("got %v", err)
	}
}

// A failed page is retried with the same cursor and is not counted twice; five failures in a row exit 1.
func TestRequestPendingCheck_RetryAndFailure(t *testing.T) {
	t.Parallel()
	f := &fakeRequestPending{
		pages: []messaging.RequestPendingPage{{Last: rpCursor1, More: true, Conversations: 50, Fine: 50}, {Last: rpCursor2, Conversations: 1, Fine: 1}},
		errs:  []error{nil, errors.New("unavailable")},
	}
	code, out, _, _ := runRequestPending(f, "", "--project", "dzeroth-dev")
	if code != 0 || len(f.afters) != 3 || f.afters[1] != rpCursor1 || f.afters[2] != rpCursor1 || !strings.Contains(out, "conversations=51 fine=51") {
		t.Errorf("retry: code=%d afters=%v out=%s", code, f.afters, out)
	}
	boom := errors.New("unavailable")
	f = &fakeRequestPending{errs: []error{boom, boom, boom, boom, boom}}
	if code, _, stderr, _ := runRequestPending(f, "", "--project", "dzeroth-dev"); code != 1 || !strings.Contains(stderr, "giving up") {
		t.Errorf("failure: code=%d stderr=%q", code, stderr)
	}
}

// leakUID and leakConv stand for a uid and a conversation id inside a Firestore client error (GetAll names the full
// document path, users/{uid}/dmInbox/{convId}).
const (
	leakUID  = "LeakUid0000000000000000000ab"
	leakConv = "feedfacefeedfacefeedfacefeedface"
)

// leakErr is a client-style error naming a document path, wrapped the way redactErr would leave it (a keyed hash next to
// the clear path a GetAll error can carry).
func leakErr() error {
	return status.Error(codes.Unavailable, "rpc error: document projects/p/databases/(default)/documents/users/"+leakUID+"/dmInbox/"+leakConv+" (hash 9f86d081884c7d65)")
}

// assertNoLeak fails when the fake ids, or the hash the fake error carried, reach stdout or stderr.
func assertNoLeak(t *testing.T, name, out, stderr string) {
	t.Helper()
	for _, s := range []string{leakUID, leakConv, "9f86d081884c7d65", "users/", "dmInbox"} {
		if strings.Contains(out, s) || strings.Contains(stderr, s) {
			t.Errorf("%s: %q reached the output:\nstdout:\n%s\nstderr:\n%s", name, s, out, stderr)
		}
	}
}

// A repo error naming ids is printed as its gRPC code only, on every retry and in the final error.
func TestRequestPendingCheck_ErrorsCarryNoIDs(t *testing.T) {
	t.Parallel()
	e := leakErr()
	f := &fakeRequestPending{errs: []error{e, e, e, e, e}}
	code, out, stderr, _ := runRequestPending(f, "", "--project", "dzeroth-dev")
	if code != 1 || !strings.Contains(stderr, "giving up") || !strings.Contains(out+stderr, "Unavailable") {
		t.Errorf("code=%d stdout=%q stderr=%q, want exit 1 with the code", code, out, stderr)
	}
	assertNoLeak(t, "request-pending-check", out, stderr)
}

// The same for plaintext-count (aggregation and walk) and purge-plaintext (a failing page, retried to the cap).
func TestPlaintext_ErrorsCarryNoIDs(t *testing.T) {
	t.Parallel()
	code, out, stderr, _ := runPlaintext(&fakePlaintext{countErr: leakErr()}, "", istNoon, "plaintext-count", "--project", "dzeroth-dev")
	if code != 1 || !strings.Contains(stderr, "Unavailable") {
		t.Errorf("count aggregation: code=%d stderr=%q", code, stderr)
	}
	assertNoLeak(t, "plaintext-count aggregation", out, stderr)

	p := &fakePlaintext{totals: messaging.PlaintextTotals{Conversations: 1, Messages: 1}, pageErr: leakErr()}
	code, out, stderr, _ = runPlaintext(p, "", istNoon, "plaintext-count", "--project", "dzeroth-dev")
	if code != 1 || len(p.afters) != maxConsecutiveErrors {
		t.Errorf("count walk: code=%d calls=%d stderr=%q", code, len(p.afters), stderr)
	}
	assertNoLeak(t, "plaintext-count walk", out, stderr)

	args, _ := purgeArgs(t)
	p = &fakePlaintext{pageErr: leakErr()}
	code, out, stderr, _ = runPlaintext(p, "", istNoon, args...)
	if code != 1 || len(p.afters) != maxConsecutiveErrors || !strings.Contains(out+stderr, "Unavailable") {
		t.Errorf("purge: code=%d calls=%d stderr=%q", code, len(p.afters), stderr)
	}
	assertNoLeak(t, "purge-plaintext", out, stderr)
}

// The repo's own fixed code-only messages pass through with their code; anything else is reduced to the code.
func TestPageErr(t *testing.T) {
	t.Parallel()
	tests := []struct {
		name string
		err  error
		want string
	}{
		{"fixed phrase", status.Error(codes.Unavailable, "messaging: request-pending read entries"), "messaging: request-pending read entries (Unavailable)"},
		{"path in the message", leakErr(), "repo call failed (Unavailable)"},
		{"wrapped fixed phrase", fmt.Errorf("x %s: %w", leakConv, status.Error(codes.Internal, "messaging: plaintext read entries")), "repo call failed (Internal)"},
		{"plain error", errors.New("conversation " + leakConv), "repo call failed (Unknown)"},
		{"deadline", fmt.Errorf("wrapped: %w", context.DeadlineExceeded), "repo call failed (DeadlineExceeded)"},
	}
	for _, tt := range tests {
		if got := pageErr(tt.err).Error(); got != tt.want {
			t.Errorf("%s: got %q, want %q", tt.name, got, tt.want)
		}
	}
}

// Read-only: no write-style flag is accepted, and nothing is opened on a usage error.
func TestRequestPendingCheck_RejectsFlags(t *testing.T) {
	t.Parallel()
	tests := []struct {
		name string
		args []string
		want string
	}{
		{"dry-run", []string{"--project", "dzeroth-dev", "--dry-run"}, "read-only"},
		{"confirm", []string{"--project", "dzeroth-dev", "--confirm", "2026-11-26"}, "--confirm is for messages purge-plaintext only"},
		{"checkpoint", []string{"--project", "dzeroth-dev", "--checkpoint", "x.json"}, "--checkpoint is not supported"},
		{"resume", []string{"--project", "dzeroth-dev", "--resume"}, "--resume is not supported"},
		{"force", []string{"--project", "dzeroth-dev", "--force"}, "--force is not supported"},
		{"after", []string{"--project", "dzeroth-dev", "--after", rpCursor1}, "--after is not supported"},
		{"no project", nil, "--project is required"},
	}
	for _, tt := range tests {
		code, _, stderr, opened := runRequestPending(&fakeRequestPending{}, "", tt.args...)
		if code != 2 || opened || !strings.Contains(stderr, tt.want) {
			t.Errorf("%s: code=%d opened=%v stderr=%q, want exit 2 with %q", tt.name, code, opened, stderr, tt.want)
		}
	}
}

// Prod asks for the typed project id like every command; no ids reach the output.
func TestRequestPendingCheck_ProdAndNoIDs(t *testing.T) {
	t.Parallel()
	if code, _, _, opened := runRequestPending(&fakeRequestPending{}, "dzeroth-dev\n", "--project", "dzeroth-prod"); code != 1 || opened {
		t.Errorf("wrong typed id: code=%d opened=%v", code, opened)
	}
	f := &fakeRequestPending{pages: []messaging.RequestPendingPage{{Last: rpCursor1, More: true, Conversations: 50, Fine: 49, Missing: 1}, {Last: rpCursor2, Conversations: 1, Fine: 1}}}
	code, out, stderr, _ := runRequestPending(f, "dzeroth-prod\n", "--project", "dzeroth-prod")
	if code != 3 {
		t.Errorf("prod: code=%d stderr=%q", code, stderr)
	}
	for _, id := range []string{rpCursor1, rpCursor2} {
		if strings.Contains(out, id) || strings.Contains(stderr, id) {
			t.Errorf("a conversation id reached the output:\n%s%s", out, stderr)
		}
	}
}
