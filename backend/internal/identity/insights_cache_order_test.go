package identity

import (
	"context"
	"errors"
	"sync/atomic"
	"testing"
	"time"
)

type orderedStats struct {
	first, release chan struct{}
	calls          atomic.Int32
	failSecond     bool
}

func (s *orderedStats) ReadDailyStats(_ context.Context, _ string, days []string) ([]DailyStats, error) {
	n := s.calls.Add(1)
	if n == 1 {
		close(s.first)
		<-s.release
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
