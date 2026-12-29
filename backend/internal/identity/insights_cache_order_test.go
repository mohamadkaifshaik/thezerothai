package identity

import (
	"context"
	"errors"
	"sync/atomic"
	"testing"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

type orderedStats struct {
	first, release chan struct{}
	calls          atomic.Int32
	failSecond     bool
	firstErr       error
}

func (s *orderedStats) ReadDailyStats(_ context.Context, _ string, days []string) ([]DailyStats, error) {
	n := s.calls.Add(1)
	if n == 1 {
		close(s.first)
		<-s.release
		if s.firstErr != nil {
			return nil, s.firstErr
		}
	}
	if n == 2 && s.failSecond {
		return nil, errors.New("read failed")
	}
	out := make([]DailyStats, len(days))
	out[len(out)-1].Impressions = 100 * int64(n)
	return out, nil
}

func TestCreatorInsightsCache_LateRead(t *testing.T) {
	for _, tc := range []struct {
		name   string
		window int
		fail   bool
		want   int64
	}{
		{"newer refresh wins", 7, false, 200},
		{"failed refresh preserves success", 7, true, 100},
		{"separate window", 28, false, 100},
	} {
		t.Run(tc.name, func(t *testing.T) {
			reader := &orderedStats{first: make(chan struct{}), release: make(chan struct{}), failSecond: tc.fail}
			svc := NewCreatorInsights(InsightsDeps{Flags: insightsFlags{"creator": true}, Stats: reader, CacheTTL: InsightsCacheTTL, Now: func() time.Time { return insightsNow }})
			ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
			defer cancel()
			done := make(chan error, 1)
			go func() { _, err := svc.GetCreatorInsights(ctx, "creator", 7); done <- err }()
			select {
			case <-reader.first:
			case <-ctx.Done():
				close(reader.release)
				t.Fatal(ctx.Err())
			}
			refreshed, err := svc.GetCreatorInsights(WithInsightsRefresh(ctx), "creator", tc.window)
			close(reader.release)
			if firstErr := <-done; firstErr != nil {
				t.Fatal(firstErr)
			}
			if (err != nil) != tc.fail || (!tc.fail && refreshed.Current.Impressions != 200) {
				t.Fatalf("refresh: %d, %v", refreshed.Current.Impressions, err)
			}
			normal, err := svc.GetCreatorInsights(ctx, "creator", 7)
			if err != nil || normal.Current.Impressions != tc.want || reader.calls.Load() != 2 {
				t.Fatalf("ordinary read: %d, %v, calls=%d", normal.Current.Impressions, err, reader.calls.Load())
			}
		})
	}
}

func TestCreatorInsightsCache_CancelledWaiterDoesNotStartAnotherRead(t *testing.T) {
	reader := &orderedStats{first: make(chan struct{}), release: make(chan struct{})}
	svc := NewCreatorInsights(InsightsDeps{Flags: insightsFlags{"creator": true}, Stats: reader, CacheTTL: InsightsCacheTTL})
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	done := make(chan error, 1)
	go func() { _, err := svc.GetCreatorInsights(ctx, "creator", 7); done <- err }()
	select {
	case <-reader.first:
	case <-ctx.Done():
		close(reader.release)
		t.Fatal(ctx.Err())
	}
	other, stop := context.WithCancel(ctx)
	stop()
	_, err := svc.GetCreatorInsights(other, "creator", 7)
	close(reader.release)
	if firstErr := <-done; firstErr != nil {
		t.Fatal(firstErr)
	}
	if !errors.Is(err, context.Canceled) || reader.calls.Load() != 1 {
		t.Fatalf("waiter: %v calls=%d", err, reader.calls.Load())
	}
}

func TestCreatorInsightsCache_CancelledLeaderGRPCRetriesWaiter(t *testing.T) {
	for _, tc := range []struct {
		name string
		err  error
	}{
		{"grpc canceled", status.Error(codes.Canceled, "context canceled")},
		{"grpc deadline exceeded", status.Error(codes.DeadlineExceeded, "context deadline exceeded")},
	} {
		t.Run(tc.name, func(t *testing.T) {
			reader := &orderedStats{first: make(chan struct{}), release: make(chan struct{}), firstErr: tc.err}
			svc := NewCreatorInsights(InsightsDeps{Flags: insightsFlags{"creator": true}, Stats: reader, CacheTTL: InsightsCacheTTL, Now: func() time.Time { return insightsNow }})
			ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
			defer cancel()
			leaderCtx, cancelLeader := context.WithCancel(ctx)
			defer cancelLeader()

			leaderDone := make(chan error, 1)
			go func() { _, err := svc.GetCreatorInsights(leaderCtx, "creator", 7); leaderDone <- err }()
			select {
			case <-reader.first:
			case <-ctx.Done():
				close(reader.release)
				t.Fatal(ctx.Err())
			}

			type waiterRes struct {
				out CreatorInsights
				err error
			}
			waiterDone := make(chan waiterRes, 1)
			go func() {
				out, err := svc.GetCreatorInsights(ctx, "creator", 7)
				waiterDone <- waiterRes{out, err}
			}()
			// Give waiter a moment to attach to the in-flight leader before cancelling leader.
			time.Sleep(20 * time.Millisecond)
			cancelLeader()
			close(reader.release)

			if err := <-leaderDone; err == nil {
				t.Fatal("leader succeeded, want error")
			}
			got := <-waiterDone
			if got.err != nil || got.out.Current.Impressions != 200 || reader.calls.Load() != 2 {
				t.Fatalf("waiter = %d err=%v calls=%d, want 200 nil calls=2", got.out.Current.Impressions, got.err, reader.calls.Load())
			}
		})
	}
}
