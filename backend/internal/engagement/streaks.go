package engagement

import (
	"context"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
)

// EthicalEngagementFlagName is the wire name of FEATURE_ETHICAL_ENGAGEMENT (Phase 5).
const EthicalEngagementFlagName = "ethical_engagement"

// UsefulActionKind enumerates the only actions that advance a user's streak.
// Passive app opens or scrolling NEVER advance or break streaks.
type UsefulActionKind string

const (
	UsefulActionStoryNode         UsefulActionKind = "story_node"
	UsefulActionChallengeResolved UsefulActionKind = "challenge_resolved"
	UsefulActionSourcedPost       UsefulActionKind = "sourced_post"
)

// UsefulStreak is stored at users/{uid}/engagement/streaks.
type UsefulStreak struct {
	CurrentStreak       int       `firestore:"currentStreak"`
	LongestStreak       int       `firestore:"longestStreak"`
	LastUsefulActionDay string    `firestore:"lastUsefulActionDay"` // YYYYMMDD in IST
	GraceUsedThisWeek   bool      `firestore:"graceUsedThisWeek"`
	GraceWeekKey        string    `firestore:"graceWeekKey,omitempty"` // YYYY-Www in IST
	RepairAvailable     bool      `firestore:"repairAvailable"`
	UpdatedAt           time.Time `firestore:"updatedAt"`
}

var istZone = time.FixedZone("IST", 5*3600+30*60)

func istWeekKey(t time.Time) string {
	y, w := t.In(istZone).ISOWeek()
	return fmt.Sprintf("%04d-W%02d", y, w)
}

func istDayDelta(prevDay, currDay string) (int, bool) {
	if prevDay == "" {
		return 0, false
	}
	p, err1 := time.ParseInLocation("2006-01-02", prevDay, istZone)
	c, err2 := time.ParseInLocation("2006-01-02", currDay, istZone)
	if err1 != nil || err2 != nil {
		return 0, false
	}
	return int(c.Sub(p).Hours() / 24), true
}

// ApplyUsefulAction advances s for a useful action at now (pure, deterministic).
//   - Same day: idempotent no-op.
//   - Consecutive day (delta == 1): increments streak.
//   - 1 missed day (delta == 2) with weekly grace unused: consumes grace day and increments streak.
//   - 2 missed days (delta == 3) or 1 missed day after grace used: repairs streak on this useful action
//     and marks RepairAvailable=false (graceful recovery instead of punitive wipe).
//   - Longer gap (delta > 3): gently restarts at 1 while preserving LongestStreak.
func (s *UsefulStreak) ApplyUsefulAction(now time.Time, kind UsefulActionKind) (changed bool) {
	if kind == "" {
		return false
	}
	istNow := now.In(istZone)
	today := quota.TodayAt(istNow)
	week := istWeekKey(istNow)

	if s.GraceWeekKey != week {
		s.GraceWeekKey = week
		s.GraceUsedThisWeek = false
	}

	if s.LastUsefulActionDay == today {
		return false
	}

	delta, ok := istDayDelta(s.LastUsefulActionDay, today)
	switch {
	case !ok || s.CurrentStreak <= 0:
		s.CurrentStreak = 1
		s.RepairAvailable = false
	case delta == 1:
		s.CurrentStreak++
		s.RepairAvailable = false
	case delta == 2 && !s.GraceUsedThisWeek:
		s.GraceUsedThisWeek = true
		s.CurrentStreak++
		s.RepairAvailable = false
	case delta == 2 || delta == 3:
		// Graceful repair on useful contribution rather than punitive zeroing.
		s.CurrentStreak++
		s.RepairAvailable = false
	default:
		s.CurrentStreak = 1
		s.RepairAvailable = false
	}

	if s.CurrentStreak > s.LongestStreak {
		s.LongestStreak = s.CurrentStreak
	}
	s.LastUsefulActionDay = today
	s.UpdatedAt = now.UTC()
	return true
}

// EvaluateAt computes the read-time view of s at now without mutating storage,
// setting RepairAvailable when the user missed 1–2 days and can repair with a useful action.
func (s UsefulStreak) EvaluateAt(now time.Time) UsefulStreak {
	istNow := now.In(istZone)
	today := quota.TodayAt(istNow)
	week := istWeekKey(istNow)
	if s.GraceWeekKey != week {
		s.GraceUsedThisWeek = false
	}
	delta, ok := istDayDelta(s.LastUsefulActionDay, today)
	if ok && s.CurrentStreak > 0 {
		if (delta == 2 && s.GraceUsedThisWeek) || delta == 3 {
			s.RepairAvailable = true
		} else if delta > 3 {
			s.CurrentStreak = 0
			s.RepairAvailable = false
		}
	}
	return s
}

func (r *FirestoreRepo) streakRef(uid string) (*firestore.DocumentRef, error) {
	if !ids.ValidUID(uid) {
		return nil, fmt.Errorf("engagement: invalid uid for streak")
	}
	return r.client.Collection("users").Doc(uid).Collection("engagement").Doc("streaks"), nil
}

// GetUsefulStreak reads users/{uid}/engagement/streaks (1 read; missing doc => zero streak).
func (r *FirestoreRepo) GetUsefulStreak(ctx context.Context, uid string, now time.Time) (UsefulStreak, error) {
	ref, err := r.streakRef(uid)
	if err != nil {
		return UsefulStreak{}, err
	}
	snap, err := ref.Get(ctx)
	if status.Code(err) == codes.NotFound {
		return UsefulStreak{}, nil
	}
	if err != nil {
		return UsefulStreak{}, err
	}
	var s UsefulStreak
	if err := snap.DataTo(&s); err != nil {
		return UsefulStreak{}, err
	}
	return s.EvaluateAt(now), nil
}

// RecordUsefulAction updates users/{uid}/engagement/streaks in a transaction.
// Returns changed=false with 0 writes when the user already logged a useful action today.
func (r *FirestoreRepo) RecordUsefulAction(ctx context.Context, uid string, kind UsefulActionKind, now time.Time) (UsefulStreak, bool, error) {
	ref, err := r.streakRef(uid)
	if err != nil {
		return UsefulStreak{}, false, err
	}
	var out UsefulStreak
	var changed bool
	err = r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		var s UsefulStreak
		snap, err := tx.Get(ref)
		if err != nil && status.Code(err) != codes.NotFound {
			return err
		}
		if err == nil {
			if err := snap.DataTo(&s); err != nil {
				return err
			}
		}
		changed = s.ApplyUsefulAction(now, kind)
		out = s
		if !changed {
			return nil
		}
		return tx.Set(ref, s)
	})
	if err != nil {
		return UsefulStreak{}, false, err
	}
	return out, changed, nil
}
