package beacons

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"regexp"
	"strconv"
	"time"

	"cloud.google.com/go/firestore"

	beaconsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/beacons/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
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
	day := r.DayOfWeek
	if day < 0 || day > 6 {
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
		DayOfWeek: int32(day),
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
	MaterializeDue(ctx context.Context, now time.Time, limit int) (int, error)
}

func (r Recurrence) matches(start time.Time) bool {
	t := start.UTC()
	return r.Validate() == nil && int(t.Weekday()) == r.DayOfWeek && t.Format("15:04") == r.TimeUTC && t.Second() == 0 && t.Nanosecond() == 0
}

// Keep the original fortnight parity even when the worker missed several runs.
func (r Recurrence) nextAfter(anchor, after time.Time) (time.Time, error) {
	if !r.matches(anchor) {
		return time.Time{}, errors.New("beacons: invalid schedule anchor")
	}
	next, err := r.NextOccurrence(anchor)
	if err != nil {
		return time.Time{}, err
	}
	step := next.Sub(anchor)
	return anchor.UTC().Add(max(1, after.Sub(anchor)/step+1) * step), nil
}

type OccurrenceStore struct {
	Repo    *FirestoreRepo
	Service Service
	Flags   FlagChecker
	// OrganiserBlocked reports whether a moderation restriction keeps uid from posting now (as the API's restriction check,
	// which no call reaches here). Required: without it no plan is created.
	OrganiserBlocked func(ctx context.Context, uid string) (bool, error)
}

// One indexed, bounded page. The transaction consumes the parent's marker and creates
// the next plan with fresh membership. Defer failed items so they cannot starve the page, and those of an organiser who
// may not post now: the series goes on when the restriction ends.
func (s OccurrenceStore) MaterializeDue(ctx context.Context, now time.Time, limit int) (int, error) {
	if s.OrganiserBlocked == nil {
		return 0, errors.New("beacons: the recurring sweep has no restriction check")
	}
	if limit <= 0 || limit > RecurringSweepMax {
		limit = RecurringSweepMax
	}
	docs, err := s.Repo.client.Collection(beaconsCollection).Where("recurrenceDue", "<=", now.UTC()).OrderBy("recurrenceDue", firestore.Asc).Limit(limit).Documents(ctx).GetAll()
	if err != nil {
		return 0, err
	}
	var failures []error
	count := 0
	putOff := func(snap *firestore.DocumentSnapshot) {
		if _, err := snap.Ref.Update(ctx, []firestore.Update{{Path: "recurrenceDue", Value: now.Add(12 * time.Hour)}}, firestore.LastUpdateTime(snap.UpdateTime)); err != nil {
			failures = append(failures, err)
		}
	}
	for _, snap := range docs {
		var d beaconDoc
		if err := snap.DataTo(&d); err != nil { // put off like any other failure, or it would head the queue and stop every later plan
			failures = append(failures, logger.RedactErr(fmt.Errorf("beacons: decode recurring plan: %w", err), snap.Ref.ID))
			putOff(snap)
			continue
		}
		if d.Recurrence == nil || d.Hidden || d.Status == string(StatusCancelled) || d.CommunityID == "" {
			_, err := snap.Ref.Update(ctx, []firestore.Update{{Path: "recurrenceDue", Value: firestore.Delete}}, firestore.LastUpdateTime(snap.UpdateTime))
			if err != nil {
				failures = append(failures, err)
			}
			continue
		}
		start, err := d.Recurrence.nextAfter(d.StartAt, now.Add(MinStartLead+time.Minute))
		if err == nil {
			err = Guard(ctx, s.Flags, d.OrganiserID)
		}
		blocked := false
		if err == nil {
			blocked, err = s.OrganiserBlocked(ctx, d.OrganiserID)
		}
		if err == nil && !blocked {
			_, err = s.Service.CreateBeacon(ctx, d.OrganiserID, CreateInput{
				previousID: snap.Ref.ID, Key: idempotency.HashRequest("series:" + snap.Ref.ID), Recurrence: d.Recurrence,
				CommunityID: d.CommunityID, Activity: Activity(d.Activity), Title: d.Title, Details: d.Details, Venue: d.Venue, AreaID: d.AreaID,
				StartAt: start, DurationMin: d.DurationMin, OpenSpots: d.OpenSpots, Cost: Cost(d.Cost), ChatPref: ChatPref(d.ChatPref)})
		}
		if err != nil || blocked {
			if err != nil {
				failures = append(failures, err)
			}
			putOff(snap)
			continue
		}
		count++
	}
	return count, errors.Join(failures...)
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
	due, err := s.Store.MaterializeDue(ctx, now(), RecurringSweepMax)
	if err != nil {
		return err
	}
	if s.Log != nil {
		s.Log.InfoContext(ctx, "ethical_recurring_beacons_sweep", "created", due)
	}
	return nil
}
