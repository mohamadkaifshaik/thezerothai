package media

import (
	"context"
	"sync"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// monthKey is the usage counter's month (document admin/vision-{yyyymm}), in UTC like Google Cloud billing.
// scripts/cost-vision.sh reads the counter, and so does the monthly ceiling below.
func monthKey(t time.Time) string { return t.UTC().Format("200601") }

const (
	// limitVisionUnitsMonthly is the limit_name / metadata["limit"] of a refusal by the monthly ceiling.
	limitVisionUnitsMonthly = "media_vision_units_monthly"
	// visionMonthCacheTTL is how long an instance trusts its last read of the month's counter. Between reads it adds what it spent
	// itself, so only the other instances' spend is up to this old: at most the Vision project's per-minute quota (90 by default).
	visionMonthCacheTTL = time.Minute
	// visionMonthReadTimeout bounds the counter read so a slow Firestore cannot hold a finalize.
	visionMonthReadTimeout = 2 * time.Second
)

// monthUsage is one instance's view of the month's Vision counter.
type monthUsage struct {
	mu     sync.Mutex
	key    string    // the month units belongs to ("" before the first read)
	units  int64     // the counter as last read, plus what this instance has added since
	readAt time.Time // when units was last read from Firestore (zero: never)
}

// monthCeiling refuses a screening that would take the month's Vision units past VisionUnitsPerMonth. It is the project-wide bill guard
// (audit H1): the per-uid caps are per instance and per account, and the Vision request quota only bounds the rate.
//
// It is checked before the per-uid charge and the claim, so a refusal writes nothing and spends nothing. A failed read admits on the last
// answer this instance has for the month, or on none (fail open, logged): a Firestore outage already fails the claim right after it.
// The answer may lag the other instances by visionMonthCacheTTL, so set the ceiling a little below the units you mean to pay for.
func (s *service) monthCeiling(ctx context.Context, units int64) error {
	if s.VisionUnitsPerMonth <= 0 || units <= 0 {
		return nil
	}
	now := s.Now()
	used, ok := s.monthUnits(ctx, now)
	if !ok || used+units <= s.VisionUnitsPerMonth {
		return nil
	}
	logger.SetRequestField(ctx, fieldMonthRefused, true)
	if info := logger.RequestInfoFromContext(ctx); info != nil {
		info.LimitName = limitVisionUnitsMonthly
	}
	return apierr.New(connect.CodeResourceExhausted, commonv1.ErrorReason_ERROR_REASON_RATE_LIMITED,
		"image checks have reached this month's limit, please try again later").
		WithMeta("limit", limitVisionUnitsMonthly).WithRetryAfter(untilNextMonth(now))
}

// monthUnits is the month's counter, from the cache when it is fresh. ok is false when it was never read this month and the read failed.
func (s *service) monthUnits(ctx context.Context, now time.Time) (int64, bool) {
	key := monthKey(now)
	s.month.mu.Lock()
	cached, fresh := s.month.units, s.month.key == key && now.Sub(s.month.readAt) < visionMonthCacheTTL
	known := s.month.key == key
	s.month.mu.Unlock()
	if fresh {
		return cached, true
	}
	rctx, cancel := context.WithTimeout(ctx, visionMonthReadTimeout)
	defer cancel()
	n, err := s.Repo.VisionUnits(rctx, key)
	if err != nil {
		s.Log.WarnContext(ctx, "vision_counter_read_failed", append([]any{"error", logger.CauseChain(err)}, logger.TraceAttrs(ctx)...)...)
		return cached, known
	}
	s.month.mu.Lock()
	defer s.month.mu.Unlock()
	if s.month.key != key || n > s.month.units {
		s.month.units = n
	}
	s.month.key, s.month.readAt = key, now
	return s.month.units, true
}

// noteMonthUnits adds what this instance just recorded on the counter to its cached view, so its own spend counts at once.
func (s *service) noteMonthUnits(month string, n int64) {
	s.month.mu.Lock()
	defer s.month.mu.Unlock()
	if s.month.key == month {
		s.month.units += n
	}
}

// untilNextMonth is the time from t until the counter's next month starts (UTC, like monthKey).
func untilNextMonth(t time.Time) time.Duration {
	y, m, _ := t.UTC().Date()
	return time.Date(y, m+1, 1, 0, 0, 0, 0, time.UTC).Sub(t)
}
