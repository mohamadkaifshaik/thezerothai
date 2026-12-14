package main

import (
	"context"
	"errors"
	"strings"
	"testing"
)

type fakeUnscreened struct {
	n     int64
	err   error
	calls int
}

func (f *fakeUnscreened) CountUnscreened(context.Context) (int64, error) {
	f.calls++
	return f.n, f.err
}

func TestCountUnscreenedMedia(t *testing.T) {
	some := &fakeUnscreened{n: 12}
	code, out, errOut := runMedia(t, &backends{mediaUnscreened: some}, "count-unscreened-media", "--project", "dzeroth-dev")
	if code != 0 || some.calls != 1 || !strings.Contains(out, "ready_unscreened=12") || strings.Contains(out, "none left") {
		t.Fatalf("code %d calls %d out %q err %q", code, some.calls, out, errOut)
	}

	none := &fakeUnscreened{}
	if code, out, _ := runMedia(t, &backends{mediaUnscreened: none}, "count-unscreened-media", "--project", "dzeroth-dev"); code != 0 || !strings.Contains(out, "ready_unscreened=0") || !strings.Contains(out, "none left") {
		t.Fatalf("zero: code %d out %q", code, out)
	}

	failing := &fakeUnscreened{err: errors.New("deadline")}
	if code, _, errOut := runMedia(t, &backends{mediaUnscreened: failing}, "count-unscreened-media", "--project", "dzeroth-dev"); code != 1 || !strings.Contains(errOut, "deadline") {
		t.Fatalf("failure: code %d err %q", code, errOut)
	}

	if code, _, errOut := runMedia(t, &backends{}, "count-unscreened-media", "--project", "dzeroth-dev"); code != 1 || !strings.Contains(errOut, "no media repo configured") {
		t.Fatalf("unwired: code %d err %q", code, errOut)
	}
}

// It is read-only: --dry-run, --after and --uid are refused like on check-t26, and --project is required.
func TestCountUnscreenedMediaFlags(t *testing.T) {
	for _, args := range [][]string{
		{"count-unscreened-media", "--project", "dzeroth-dev", "--dry-run"},
		{"count-unscreened-media", "--project", "dzeroth-dev", "--after", "1"},
		{"count-unscreened-media"},
	} {
		f := &fakeUnscreened{}
		if code, _, _ := runMedia(t, &backends{mediaUnscreened: f}, args...); code != 2 || f.calls != 0 {
			t.Errorf("%v: code %d calls %d, want a usage error and no query", args, code, f.calls)
		}
	}
}
