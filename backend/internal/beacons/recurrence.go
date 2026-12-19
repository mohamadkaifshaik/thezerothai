package beacons

import (
	"context"
	"fmt"
	"log/slog"
	"regexp"
	"strconv"
	"time"

	"google.golang.org/api/iterator"

	beaconsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/beacons/v1"
)

// EthicalEngagementFlagName is the wire name of FEATURE_ETHICAL_ENGAGEMENT (Phase 5).
const EthicalEngagementFlagName = "ethical_engagement"

// RecurringSweepMax bounds how many recurring community beacons are checked per daily-maintenance tick.
const RecurringSweepMax = 50

// RecurrenceFrequency is the cadence of a recurring community beacon.
type RecurrenceFrequency string

const (
	RecurrenceWeekly   RecurrenceFrequency = "weekly"
	RecurrenceBiweekly RecurrenceFrequency = "biweekly"
)

// Recurrence defines an optional recurring schedule on a community beacon.
type Recurrence struct {
	Frequency RecurrenceFrequency `firestore:"frequency"`
	DayOfWeek int                 `firestore:"dayOfWeek"` // 0 = Sunday .. 6 = Saturday
	TimeUTC   string              `firestore:"timeUtc"`   // "HH:MM" (24-hour)
}

var utcTimePattern = regexp.MustCompile(`^([01]\d|2[0-3]):([0-5]\d)$`)

// Validate checks that r has a valid frequency, day of week (0-6), and HH:MM UTC time.
func (r Recurrence) Validate() error {
	if r.Frequency != RecurrenceWeekly && r.Frequency != RecurrenceBiweekly {
		return fmt.Errorf("beacons: invalid recurrence frequency %q", r.Frequency)
	}
	if r.DayOfWeek < 0 || r.DayOfWeek > 6 {
		return fmt.Errorf("beacons: recurrence day_of_week must be 0..6")
	}
	if !utcTimePattern.MatchString(r.TimeUTC) {
		return fmt.Errorf("beacons: recurrence time_utc must be HH:MM (24-hour UTC)")
	}
	return nil
}

// NextOccurrence computes the next UTC start time strictly after `after` matching r.
func (r Recurrence) NextOccurrence(after time.Time) (time.Time, error) {
	if err := r.Validate(); err != nil {
		return time.Time{}, err
	}
	m := utcTimePattern.FindStringSubmatch(r.TimeUTC)
	hour, _ := strconv.Atoi(m[1])
	min, _ := strconv.Atoi(m[2])

	base := after.UTC()
	daysAhead := (r.DayOfWeek - int(base.Weekday()) + 7) % 7
	candidate := time.Date(base.Year(), base.Month(), base.Day()+daysAhead, hour, min, 0, 0, time.UTC)
	if !candidate.After(base) {
		step := 7
		if r.Frequency == RecurrenceBiweekly {
			step = 14
		}
		candidate = candidate.AddDate(0, 0, step)
	}
	return candidate, nil
}

// RecurrenceToProto converts a domain Recurrence to its wire form.
func RecurrenceToProto(r *Recurrence) *beaconsv1.BeaconRecurrence {
	if r == nil {
		return nil
	}
	freq := beaconsv1.RecurrenceFrequency_RECURRENCE_FREQUENCY_UNSPECIFIED
	switch r.Frequency {
	case RecurrenceWeekly:
		freq = beaconsv1.RecurrenceFrequency_RECURRENCE_FREQUENCY_WEEKLY
	case RecurrenceBiweekly:
		freq = beaconsv1.RecurrenceFrequency_RECURRENCE_FREQUENCY_BIWEEKLY
	}
	return &beaconsv1.BeaconRecurrence{
		Frequency: freq,
		DayOfWeek: int32(r.DayOfWeek), //nolint:gosec // validated 0..6
		TimeUtc:   r.TimeUTC,
	}
}

// RecurrenceFromProto converts a wire BeaconRecurrence to its domain form.
func RecurrenceFromProto(m *beaconsv1.BeaconRecurrence) *Recurrence {
	if m == nil || m.GetFrequency() == beaconsv1.RecurrenceFrequency_RECURRENCE_FREQUENCY_UNSPECIFIED {
		return nil
	}
	var freq RecurrenceFrequency
	switch m.GetFrequency() {
	case beaconsv1.RecurrenceFrequency_RECURRENCE_FREQUENCY_WEEKLY:
		freq = RecurrenceWeekly
	case beaconsv1.RecurrenceFrequency_RECURRENCE_FREQUENCY_BIWEEKLY:
		freq = RecurrenceBiweekly
	}
	return &Recurrence{
		Frequency: freq,
		DayOfWeek: int(m.GetDayOfWeek()),
		TimeUTC:   m.GetTimeUtc(),
	}
}

// RecurringStore is the storage seam for RecurringSweep.
type RecurringStore interface {
	CountDueRecurringBeacons(ctx context.Context, now time.Time, limit int) (int, error)
}

// CountDueRecurringBeacons scans up to limit active recurring community beacons whose current
// occurrence has ended and are ready for next-occurrence materialization.
func (r *FirestoreRepo) CountDueRecurringBeacons(ctx context.Context, now time.Time, limit int) (int, error) {
	if limit <= 0 {
		limit = RecurringSweepMax
	}
	iter := r.client.Collection(beaconsCollection).
		Where("recurrence.frequency", "in", []string{string(RecurrenceWeekly), string(RecurrenceBiweekly)}).
		Where("endAt", "<=", now.UTC()).
		Limit(limit).
		Documents(ctx)
	defer iter.Stop()
	count := 0
	for {
		_, err := iter.Next()
		if err == iterator.Done {
			break
		}
		if err != nil {
			return count, err
		}
		count++
	}
	return count, nil
}

// RecurringSweep piggybacks on /internal/cron/daily-maintenance (0 new Cloud Scheduler jobs).
type RecurringSweep struct {
	Store       RecurringStore
	GloballyOff func() bool
	ReadOnly    bool
	Log         *slog.Logger
	Now         func() time.Time
}

// Refresh satisfies the daily-maintenance step interface.
func (s RecurringSweep) Refresh(ctx context.Context) error {
	if s.ReadOnly || (s.GloballyOff != nil && s.GloballyOff()) || s.Store == nil {
		return nil
	}
	now := time.Now
	if s.Now != nil {
		now = s.Now
	}
	due, err := s.Store.CountDueRecurringBeacons(ctx, now(), RecurringSweepMax)
	if err != nil {
		return err
	}
	if s.Log != nil {
		s.Log.InfoContext(ctx, "ethical_recurring_beacons_sweep", "due", due)
	}
	return nil
}
