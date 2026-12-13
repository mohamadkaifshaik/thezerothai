package main

import (
	"bytes"
	"context"
	"errors"
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/waitlist"
)

type failingPendingWaitlist struct {
	waitlist.Admin
	counts map[waitlist.Platform]int
	err    error
}

func (f failingPendingWaitlist) Counts(context.Context) (map[waitlist.Platform]int, error) {
	return f.counts, nil
}

func (f failingPendingWaitlist) Pending(context.Context, waitlist.Platform) ([]waitlist.Entry, error) {
	return nil, f.err
}

func TestWaitlistCounts_PropagatesErrorsAndUsesSingleScanSummary(t *testing.T) {
	// Fallback Admin implementation: Pending error must NOT be silently dropped.
	var out bytes.Buffer
	err := runWaitlist(context.Background(), failingPendingWaitlist{
		counts: map[waitlist.Platform]int{waitlist.Android: 3},
		err:    errors.New("firestore down"),
	}, waitlistArgs{sub: "counts"}, &out, time.Now)
	if err == nil || !strings.Contains(err.Error(), "firestore down") {
		t.Fatalf("err = %v, want propagated Pending error", err)
	}

	// MemoryStore implements Summary (single scan).
	mem := waitlist.NewMemoryStore()
	now := time.Now().UTC()
	if _, err := mem.Join(context.Background(), waitlist.Signup{Email: "a@example.com", Platform: waitlist.Android, Source: "lp"}, now); err != nil {
		t.Fatal(err)
	}
	if _, err := mem.Join(context.Background(), waitlist.Signup{Email: "b@example.com", Platform: waitlist.Both, Source: "lp"}, now); err != nil {
		t.Fatal(err)
	}
	out.Reset()
	if err := runWaitlist(context.Background(), mem, waitlistArgs{sub: "counts"}, &out, time.Now); err != nil {
		t.Fatal(err)
	}
	got := out.String()
	if !strings.Contains(got, "android_only=1") || !strings.Contains(got, "both=1") || !strings.Contains(got, "pending_android=2") || !strings.Contains(got, "pending_ios=1") {
		t.Fatalf("unexpected summary output:\n%s", got)
	}
}
