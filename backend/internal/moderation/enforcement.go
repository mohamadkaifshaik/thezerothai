// enforcement.go is tiered enforcement against an account: a warning, a posting or messaging restriction, a
// leaderboard disqualification, a temporary suspension, or a ban (the account suspended by `opsctl suspend-user`).
// Each decision is one enforcements/{id} document the subject can read and appeal once; the account's live
// restrictions are summarized in accountRestrictions/{uid}, which the API's restriction check reads (cached 60 s).
package moderation

import (
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"slices"
	"time"
)

// EnforcementKind is what an enforcement does. The doc stores the upper-case name.
type EnforcementKind string

const (
	EnforceWarn              EnforcementKind = "WARN"
	EnforceRestrictPosting   EnforcementKind = "RESTRICT_POSTING"
	EnforceRestrictMessaging EnforcementKind = "RESTRICT_MESSAGING"
	EnforceLeaderboard       EnforcementKind = "LEADERBOARD_DISQUALIFY"
	EnforceSuspendTemporary  EnforcementKind = "SUSPEND_TEMPORARY"
	EnforceBan               EnforcementKind = "BAN"
)

// AppealState is the state of an enforcement's one appeal.
type AppealState string

const (
	AppealNone       AppealState = "NONE"
	AppealPending    AppealState = "PENDING"
	AppealUpheld     AppealState = "UPHELD"
	AppealOverturned AppealState = "OVERTURNED"
)

// AppealDecision is how staff decide an appeal.
type AppealDecision string

const (
	AppealUphold   AppealDecision = "UPHOLD"
	AppealOverturn AppealDecision = "OVERTURN"
)

// Lift reasons.
const (
	LiftAppealOverturned = "APPEAL_OVERTURNED"
	LiftUnsuspended      = "UNSUSPENDED"
)

// Limits of enforcements and appeals.
const (
	// MaxAppealLen bounds an appeal's text (code points after NFC and trim).
	MaxAppealLen = 1000
	// MaxMyEnforcements bounds GetMyEnforcements and the active set one transaction recomputes from.
	MaxMyEnforcements = 50
	// EnforcementRetention keeps an ended enforcement (expired, lifted, or a warning) this long for repeat-offence
	// context, then the TTL removes it. An active ban carries no expireAt.
	EnforcementRetention = 365 * 24 * time.Hour
)

// allowedDays are the durations a moderator can choose per kind.
var allowedDays = map[EnforcementKind][]int{
	EnforceRestrictPosting:   {1, 3, 7, 30},
	EnforceRestrictMessaging: {1, 3, 7, 30},
	EnforceLeaderboard:       {1, 3, 7, 30, 90},
	EnforceSuspendTemporary:  {1, 3, 7, 30},
}

// ConsoleKind reports whether a moderator can issue k from the console (BAN is an operator command).
func ConsoleKind(k EnforcementKind) bool {
	_, timed := allowedDays[k]
	return k == EnforceWarn || timed
}

// ValidDuration reports whether days is allowed for k (0 for a warning).
func ValidDuration(k EnforcementKind, days int) bool {
	if k == EnforceWarn {
		return days == 0
	}
	return slices.Contains(allowedDays[k], days)
}

// EnforcementID derives an enforcement's id from its subject and the issuing call's idempotency key, so a retried
// call finds its own earlier write.
func EnforcementID(uid, key string) string {
	sum := sha256.Sum256([]byte("enf|" + uid + "|" + key))
	return hex.EncodeToString(sum[:])[:32]
}

// Enforcement is the domain form of enforcements/{id}.
type Enforcement struct {
	ID       string
	UID      string
	Kind     EnforcementKind
	RuleCode string
	CaseID   string
	// TargetType/TargetID are the reported content ("" for an ACCOUNT case).
	TargetType TargetType
	TargetID   string
	// Note is the moderators' own; Message is what the subject reads. Neither is ever filled from the other.
	Note      string
	Message   string
	IssuedBy  string
	CreatedAt time.Time
	// ExpiresAt is zero for WARN and BAN.
	ExpiresAt    time.Time
	LiftedAt     time.Time
	LiftedReason string
	Appeal       AppealState
	AppealText   string
	AppealedAt   time.Time
	AppealKey    string
	DecidedBy    string
	DecidedAt    time.Time
	DecisionNote string
}

// Active reports whether e restricts its subject at now.
func (e Enforcement) Active(now time.Time) bool {
	switch {
	case e.Kind == EnforceWarn, !e.LiftedAt.IsZero():
		return false
	case e.Kind == EnforceBan:
		return true
	}
	return now.Before(e.ExpiresAt)
}

// endedAt is when e stopped (or will stop) restricting, for its retention; zero for an active ban.
func (e Enforcement) endedAt() time.Time {
	switch {
	case !e.LiftedAt.IsZero():
		return e.LiftedAt
	case e.Kind == EnforceWarn:
		return e.CreatedAt
	}
	return e.ExpiresAt
}

// Restrictions is accountRestrictions/{uid}: the latest end of each live restriction (zero: none).
type Restrictions struct {
	PostingUntil     time.Time
	MessagingUntil   time.Time
	LeaderboardUntil time.Time
	SuspendedUntil   time.Time
}

// Posting, Messaging, Leaderboard and Suspended report whether each restriction holds at now.
func (r Restrictions) Posting(now time.Time) bool     { return now.Before(r.PostingUntil) }
func (r Restrictions) Messaging(now time.Time) bool   { return now.Before(r.MessagingUntil) }
func (r Restrictions) Leaderboard(now time.Time) bool { return now.Before(r.LeaderboardUntil) }
func (r Restrictions) Suspended(now time.Time) bool   { return now.Before(r.SuspendedUntil) }

// summarize folds the active enforcements of one account into its Restrictions. A ban is recorded for the subject's
// own view and appeal; its effect is the account status, so it adds no restriction here.
func summarize(es []Enforcement, now time.Time) Restrictions {
	var r Restrictions
	later := func(t *time.Time, u time.Time) {
		if u.After(*t) {
			*t = u
		}
	}
	for _, e := range es {
		if !e.Active(now) {
			continue
		}
		switch e.Kind {
		case EnforceRestrictPosting:
			later(&r.PostingUntil, e.ExpiresAt)
		case EnforceRestrictMessaging:
			later(&r.MessagingUntil, e.ExpiresAt)
		case EnforceLeaderboard:
			later(&r.LeaderboardUntil, e.ExpiresAt)
		case EnforceSuspendTemporary:
			later(&r.SuspendedUntil, e.ExpiresAt)
		}
	}
	return r
}

// Errors of enforcements and appeals.
var (
	ErrEnforcementNotFound = errors.New("moderation: enforcement not found")
	// ErrAppealState: already appealed (another key), not appealable (lifted), or the appeal is decided the other way.
	ErrAppealState = errors.New("moderation: appeal not possible in this state")
	// ErrOwnDecision: a moderator may not decide the appeal of their own enforcement.
	ErrOwnDecision = errors.New("moderation: cannot decide the appeal of your own enforcement")
	// ErrNoSubject: the case has no account to enforce against.
	ErrNoSubject = errors.New("moderation: the case has no account to enforce against")
	// ErrBanNeedsOperator: a ban is lifted only by `opsctl unsuspend-user`, which also closes its appeal.
	ErrBanNeedsOperator = errors.New("moderation: lift a ban with opsctl unsuspend-user")
)

// appeal applies SubmitAppeal by the subject at now.
func (e Enforcement) appeal(text, key string, now time.Time) (Enforcement, bool, error) {
	switch {
	case e.Appeal == AppealPending || e.Appeal == AppealUpheld || e.Appeal == AppealOverturned:
		if e.AppealKey == key {
			return e, true, nil
		}
		return e, false, ErrAppealState
	case !e.LiftedAt.IsZero():
		return e, false, ErrAppealState
	}
	e.Appeal, e.AppealText, e.AppealedAt, e.AppealKey = AppealPending, text, now, key
	return e, false, nil
}

// decide applies ResolveAppeal by actor at now.
func (e Enforcement) decide(actor Actor, d AppealDecision, note string, now time.Time) (Enforcement, bool, error) {
	want := AppealUpheld
	if d == AppealOverturn {
		want = AppealOverturned
	}
	switch {
	case e.Appeal == want:
		return e, true, nil
	case e.Appeal != AppealPending:
		return e, false, ErrAppealState
	case e.IssuedBy == actor.UID && actor.Role != RoleAdmin:
		return e, false, ErrOwnDecision
	case want == AppealOverturned && e.Kind == EnforceBan:
		return e, false, ErrBanNeedsOperator
	}
	e.Appeal, e.DecidedBy, e.DecidedAt, e.DecisionNote = want, actor.UID, now, note
	if want == AppealOverturned && e.LiftedAt.IsZero() {
		e.LiftedAt, e.LiftedReason = now, LiftAppealOverturned
	}
	return e, false, nil
}
