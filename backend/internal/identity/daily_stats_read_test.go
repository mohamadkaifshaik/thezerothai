package identity

import (
	"context"
	"net"
	"strings"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
)

// statsDays returns n consecutive yyyymmdd keys from 1 Nov 2026, oldest first.
func statsDays(n int) []string {
	start := time.Date(2026, 11, 1, 0, 0, 0, 0, time.UTC)
	out := make([]string, n)
	for i := range out {
		out[i] = start.AddDate(0, 0, i).Format("20060102")
	}
	return out
}

// TestReadDailyStats_RejectsLongWindows (Phase B): more than 2 x MaxInsightsWindowDays days fails before any read,
// so a bad caller can never turn one call into an unbounded query; no days reads nothing.
func TestReadDailyStats_RejectsLongWindows(t *testing.T) {
	r := NewDailyStatsRepo(nil, nil) // a nil client: any read would panic, so these must not read

	got, err := r.ReadDailyStats(context.Background(), "uid", nil)
	if err != nil || got != nil {
		t.Fatalf("no days = %+v, %v; want nil, nil", got, err)
	}

	limit := 2 * MaxInsightsWindowDays
	got, err = r.ReadDailyStats(context.Background(), "uid", statsDays(limit+1))
	if err == nil || got != nil {
		t.Fatalf("%d days = %+v, %v; want an error and no stats", limit+1, got, err)
	}
	if !strings.Contains(err.Error(), "57 days is above 56") {
		t.Errorf("error = %q, want it to name the count and the limit", err)
	}
}

// blackHole is a TCP listener that accepts connections and never answers: a Firestore that hangs.
func blackHole(t *testing.T) string {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	var conns []net.Conn
	done := make(chan struct{})
	go func() {
		defer close(done)
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			conns = append(conns, c)
		}
	}()
	t.Cleanup(func() {
		_ = ln.Close()
		<-done
		for _, c := range conns {
			_ = c.Close()
		}
	})
	return ln.Addr().String()
}

func hangingClient(t *testing.T) *firestore.Client {
	t.Helper()
	t.Setenv("FIRESTORE_EMULATOR_HOST", blackHole(t))
	client, err := firestore.NewClient(context.Background(), "demo-phase-b")
	if err != nil {
		t.Fatalf("firestore.NewClient: %v", err)
	}
	t.Cleanup(func() { _ = client.Close() })
	return client
}

// TestReadDailyStats_StopsWithTheCaller (Phase B): when Firestore never answers, the read returns an error as soon
// as the caller's context ends (cancelled or past its deadline) instead of holding the request open.
func TestReadDailyStats_StopsWithTheCaller(t *testing.T) {
	for _, tc := range []struct {
		name string
		ctx  func() (context.Context, context.CancelFunc)
	}{
		{"cancelled", func() (context.Context, context.CancelFunc) {
			ctx, cancel := context.WithCancel(context.Background())
			cancel()
			return ctx, cancel
		}},
		{"deadline", func() (context.Context, context.CancelFunc) {
			return context.WithTimeout(context.Background(), 200*time.Millisecond)
		}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			r := NewDailyStatsRepo(hangingClient(t), nil)
			ctx, cancel := tc.ctx()
			defer cancel()
			start := time.Now()
			got, err := r.ReadDailyStats(ctx, "uid", statsDays(MaxInsightsWindowDays))
			if err == nil {
				t.Fatalf("read = %+v, want an error once the context ended", got)
			}
			if took := time.Since(start); took > 3*time.Second {
				t.Fatalf("read took %v after the context ended, want it to return promptly", took)
			}
			if got != nil {
				t.Errorf("stats = %+v alongside the error, want none", got)
			}
		})
	}
}
