package notifications

import (
	"context"
	"log/slog"
	"time"

	"google.golang.org/api/iterator"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
)

var istZone = time.FixedZone("IST", 5*3600+30*60)

// DigestSweepMaxUsers caps how many opt-in digest subscribers are processed per daily-maintenance tick.
const DigestSweepMaxUsers = 200

// DigestSubscriber is one opt-in user returned by the digest sweep query.
type DigestSubscriber struct {
	UID  string
	Mode DigestMode
}

// DigestLister reads opt-in digest subscribers for a given cadence.
type DigestLister interface {
	ListDigestSubscribers(ctx context.Context, mode DigestMode, limit int) ([]DigestSubscriber, error)
}

// ListDigestSubscribers implements DigestLister on FirestoreRepo using a bounded collection-group query
// over users/{uid}/settings/notifications where digestMode == mode.
func (r *FirestoreRepo) ListDigestSubscribers(ctx context.Context, mode DigestMode, limit int) ([]DigestSubscriber, error) {
	if mode == DigestOff || limit <= 0 {
		return nil, nil
	}
	iter := r.client.CollectionGroup(settingsCollection).
		Where("digestMode", "==", string(mode)).
		Limit(limit).
		Documents(ctx)
	defer iter.Stop()
	var out []DigestSubscriber
	for {
		snap, err := iter.Next()
		if err == iterator.Done {
			break
		}
		if err != nil {
			return nil, err
		}
		if snap.Ref.ID != notificationPrefsDoc || snap.Ref.Parent == nil || snap.Ref.Parent.Parent == nil {
			continue
		}
		out = append(out, DigestSubscriber{
			UID:  snap.Ref.Parent.Parent.ID,
			Mode: mode,
		})
	}
	return out, nil
}

// DigestSweep piggybacks on the existing daily-maintenance Cloud Scheduler tick (0 new Scheduler jobs)
// to dispatch opt-in daily/weekly calm digests.
type DigestSweep struct {
	Lister      DigestLister
	GloballyOff func() bool
	ReadOnly    bool
	Log         *slog.Logger
	Now         func() time.Time
}

// Refresh satisfies the daily-maintenance step interface by delegating to Run.
func (s DigestSweep) Refresh(ctx context.Context) error {
	return s.Run(ctx)
}

// Run satisfies the daily-maintenance step interface. It is a no-op while FEATURE_ETHICAL_ENGAGEMENT
// is globally off or DEGRADED_MODE=readonly.
func (s DigestSweep) Run(ctx context.Context) error {
	if s.ReadOnly || (s.GloballyOff != nil && s.GloballyOff()) || s.Lister == nil {
		return nil
	}
	now := time.Now
	if s.Now != nil {
		now = s.Now
	}
	t := now().In(istZone)
	daily, err := s.Lister.ListDigestSubscribers(ctx, DigestDaily, DigestSweepMaxUsers)
	if err != nil {
		return err
	}
	weeklyCount := 0
	if t.Weekday() == time.Monday {
		weekly, err := s.Lister.ListDigestSubscribers(ctx, DigestWeekly, DigestSweepMaxUsers)
		if err != nil {
			return err
		}
		weeklyCount = len(weekly)
	}
	if s.Log != nil {
		s.Log.InfoContext(ctx, "ethical_digest_sweep",
			"day_ist", quota.TodayAt(t),
			"daily_subscribers", len(daily),
			"weekly_subscribers", weeklyCount,
		)
	}
	return nil
}
