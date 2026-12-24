// case.go is the moderation case: every report about one target grouped into one moderationCases/{caseId} document,
// with a state machine moderators move through the admin service, a trust-weighted reporter count, and a priority
// that orders the queue.
//
// Anti-brigading: reports never take anything down by themselves. Counts and weights only order the queue, and the
// URGENT severity (the one that pages) needs an urgent reason from at least one established reporter, so a burst of
// fresh accounts can at most raise a case to HIGH.
package moderation

import (
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"math"
	"sort"
	"time"
)

// CaseState is the state of a case. The doc stores the upper-case name.
type CaseState string

const (
	CaseStatePending        CaseState = "PENDING"
	CaseStateInReview       CaseState = "IN_REVIEW"
	CaseStateActioned       CaseState = "ACTIONED"
	CaseStateDismissed      CaseState = "DISMISSED"
	CaseStateAppealed       CaseState = "APPEALED"
	CaseStateAppealResolved CaseState = "APPEAL_RESOLVED"
)

// Open reports whether a moderator still has to look at a case in state s.
func (s CaseState) Open() bool { return s == CaseStatePending || s == CaseStateInReview }

// CaseSeverity orders the queue and decides what pages.
type CaseSeverity string

const (
	SeverityNormal CaseSeverity = "NORMAL"
	SeverityHigh   CaseSeverity = "HIGH"
	SeverityUrgent CaseSeverity = "URGENT"
)

func (s CaseSeverity) rank() int64 {
	switch s {
	case SeverityUrgent:
		return 3
	case SeverityHigh:
		return 2
	}
	return 1
}

// CaseAction is how a moderator closes a case.
type CaseAction string

const (
	CaseActionDismiss  CaseAction = "DISMISS"
	CaseActionTakedown CaseAction = "TAKEDOWN_CONTENT"
	// CaseActionEnforced closes a case whose account was warned or restricted under it.
	CaseActionEnforced CaseAction = "ACCOUNT_ENFORCED"
)

// Resolution is the report resolution an action gives every open report of the case.
func (a CaseAction) Resolution() Resolution {
	switch a {
	case CaseActionTakedown:
		return ResolutionTakedown
	case CaseActionEnforced:
		return ResolutionEnforced
	}
	return ResolutionDismissed
}

// Upheld reports whether an action agrees with the reporters: a rule was broken.
func (a CaseAction) Upheld() bool { return a == CaseActionTakedown || a == CaseActionEnforced }

// ReporterAge buckets a reporter's account age at report time; it is all a moderator learns about a reporter.
type ReporterAge string

const (
	ReporterUnderDay  ReporterAge = "UNDER_1_DAY"
	ReporterUnderWeek ReporterAge = "UNDER_1_WEEK"
	ReporterOlder     ReporterAge = "OLDER"
)

// ReporterAgeOf buckets an account created at createdAt, at now. A zero createdAt (a legacy profile) is OLDER.
func ReporterAgeOf(createdAt, now time.Time) ReporterAge {
	if createdAt.IsZero() {
		return ReporterOlder
	}
	switch age := now.Sub(createdAt); {
	case age < 24*time.Hour:
		return ReporterUnderDay
	case age < 7*24*time.Hour:
		return ReporterUnderWeek
	}
	return ReporterOlder
}

// Weight is a reporter's trust weight: an established account counts 1, a week-old one 0.5, a day-old one 0.2.
func (a ReporterAge) Weight() float64 {
	switch a {
	case ReporterUnderDay:
		return 0.2
	case ReporterUnderWeek:
		return 0.5
	}
	return 1
}

// Limits and timings of cases.
const (
	// ClaimLease is how long a claim holds a case for one moderator.
	ClaimLease = 15 * time.Minute
	// highWeightedReporters raises a case to HIGH on volume alone.
	highWeightedReporters = 5.0
	// MaxCasePage bounds ListCases; DefaultCasePage is its default.
	MaxCasePage     = 50
	DefaultCasePage = 25
	// MaxCaseReports bounds the reports one ResolveCase closes in its transaction (each is one write; Firestore allows
	// 500 per transaction, the rest are the case and the audit entry). A MESSAGE report also shortens its copied
	// message's expiry (two writes), so a MESSAGE case takes half as many per transaction. The rest are resolved by
	// follow-up transactions in the same call (resolveLeftovers).
	MaxCaseReports = 400
	// MaxRuleCodeLen bounds a rule code.
	MaxRuleCodeLen = 64
)

// reportsPerTx is how many OPEN reports of a case of type t one transaction resolves.
func reportsPerTx(t TargetType) int {
	if t.hasEvidenceChild() {
		return MaxCaseReports / 2
	}
	return MaxCaseReports
}

// CaseID derives the case id of a target: the first 32 hex characters of SHA-256("case|type|target").
func CaseID(t TargetType, targetID string) string {
	sum := sha256.Sum256([]byte("case|" + string(t) + "|" + targetID))
	return hex.EncodeToString(sum[:])[:32]
}

// Case is the domain form of moderationCases/{caseId}.
type Case struct {
	ID            string
	TargetType    TargetType
	TargetID      string
	TargetOwnerID string
	State         CaseState
	Severity      CaseSeverity
	Priority      int64
	ReporterCount int
	// Weighted is the sum of reporter weights; UrgentEstablished counts urgent-reason reports by established reporters
	// and UrgentWeighted sums the weights of urgent-reason reports.
	Weighted          float64
	UrgentWeighted    float64
	UrgentEstablished int
	ReasonCounts      map[Reason]int
	FirstReportedAt   time.Time
	LastReportedAt    time.Time
	ClaimedBy         string
	ClaimExpiresAt    time.Time
	Version           int64
	Resolution        CaseAction
	RuleCode          string
	ResolvedAt        time.Time
	ResolvedBy        string
	// LastIdempotencyKey is the key of the ResolveCase that closed the case, so a retry is a replay.
	LastIdempotencyKey string
	// Hold is the preservation hold: nothing of the case expires (case_firestore.go writes no expireAt on it, its
	// reports or their evidence) and the target's account deletion keeps it. HoldReason is HoldChildSafety (placed by a
	// report) or HoldManual (an ADMIN, e.g. a law-enforcement preservation request). Only an ADMIN releases it.
	Hold       bool
	HoldReason string
	// LinkFlags is the union of the link signals of every report folded in (sorted).
	LinkFlags []LinkFlag
	// Cluster is the bounded anti-brigading signal summary (FEATURE_REPORT_INTEGRITY).
	Cluster ClusterSummary
}

// Hold reasons.
const (
	HoldChildSafety = "CHILD_SAFETY"
	HoldManual      = "MANUAL"
)

// subject is the account behind c: the reported account, or the author of the reported content. "" when there is none
// or it is gone.
func (c Case) subject() string {
	uid := c.TargetOwnerID
	if c.TargetType == TargetAccount {
		uid = c.TargetID
	}
	if uid == deletedAccount {
		return ""
	}
	return uid
}

// ClaimLive reports whether the case is IN_REVIEW under a lease that has not run out at now.
func (c Case) ClaimLive(now time.Time) bool {
	return c.State == CaseStateInReview && c.ClaimedBy != "" && now.Before(c.ClaimExpiresAt)
}

// addReport folds one new (or reopened) report into c and recomputes severity and priority. A closed case (DISMISSED,
// ACTIONED or APPEAL_RESOLVED) goes back to PENDING, so a moderator sees every new report; the earlier decision stays
// in the audit log. An APPEALED case stays APPEALED until the appeal is decided (appealDecided then reopens it when
// reports arrived meanwhile).
//
// A CHILD_SAFETY report places the preservation hold; addReport returns true when this report placed it.
func (c *Case) addReport(reason Reason, age ReporterAge, newReporter bool, at time.Time, flags []LinkFlag) (newHold bool) {
	return c.addReportWithWeight(reason, age, age.Weight(), newReporter, at, flags)
}

func (c *Case) addReportWithWeight(reason Reason, age ReporterAge, weight float64, newReporter bool, at time.Time, flags []LinkFlag) (newHold bool) {
	w := weight
	if w <= 0 {
		w = age.Weight()
	}
	if newReporter {
		c.ReporterCount++
		c.Weighted += w
	}
	if c.ReasonCounts == nil {
		c.ReasonCounts = map[Reason]int{}
	}
	c.ReasonCounts[reason]++
	if reason.IsUrgent() {
		c.UrgentWeighted += w
		if age == ReporterOlder {
			c.UrgentEstablished++
		}
	}
	if c.FirstReportedAt.IsZero() || at.Before(c.FirstReportedAt) {
		c.FirstReportedAt = at
	}
	if at.After(c.LastReportedAt) {
		c.LastReportedAt = at
	}
	if !c.State.Open() && c.State != CaseStateAppealed {
		c.State = CaseStatePending
		c.ClaimedBy, c.ClaimExpiresAt = "", time.Time{}
		c.Resolution, c.RuleCode, c.ResolvedAt, c.ResolvedBy, c.LastIdempotencyKey = "", "", time.Time{}, "", ""
	}
	c.LinkFlags = unionFlags(c.LinkFlags, flags)
	if reason == ReasonChildSafety && !c.Hold {
		c.Hold, c.HoldReason, newHold = true, HoldChildSafety, true
	}
	c.recompute()
	return newHold
}

// unionFlags merges b into a, sorted and without duplicates.
func unionFlags(a, b []LinkFlag) []LinkFlag {
	if len(b) == 0 {
		return a
	}
	set := make(map[LinkFlag]bool, len(a)+len(b))
	for _, f := range a {
		set[f] = true
	}
	for _, f := range b {
		set[f] = true
	}
	out := make([]LinkFlag, 0, len(set))
	for f := range set {
		out = append(out, f)
	}
	sort.Slice(out, func(i, j int) bool { return out[i] < out[j] })
	return out
}

// recompute derives Severity and Priority from the counts. Priority = severity rank * 1e6 + weighted reporters * 100
// (capped below the next rank), so severity always dominates and volume orders within it.
//
// CHILD_SAFETY is URGENT from any reporter, however new: missing one costs more than a brigade's false page, and the
// reports quota still bounds a brigade. A SPAM or SCAM case whose links score linkRiskHigh is at least HIGH.
func (c *Case) recompute() {
	scammy := c.ReasonCounts[ReasonSpam]+c.ReasonCounts[ReasonScam] > 0 && LinkRisk(c.LinkFlags) >= linkRiskHigh
	switch {
	case c.UrgentEstablished > 0 || c.ReasonCounts[ReasonChildSafety] > 0:
		c.Severity = SeverityUrgent
	case c.UrgentWeighted > 0 || c.Weighted >= highWeightedReporters || scammy:
		c.Severity = SeverityHigh
	default:
		c.Severity = SeverityNormal
	}
	vol := int64(math.Round(c.Weighted * 100))
	if vol > 999_999 {
		vol = 999_999
	}
	c.Priority = c.Severity.rank()*1_000_000 + vol
}

// Errors of the case state machine. The admin server maps them to wire errors.
var (
	// ErrCaseNotFound: no such case.
	ErrCaseNotFound = errors.New("moderation: case not found")
	// ErrCaseVersion: expected_version is not the stored version (someone else changed the case).
	ErrCaseVersion = errors.New("moderation: case changed since it was read")
	// ErrCaseClaimed: another moderator holds a live claim.
	ErrCaseClaimed = errors.New("moderation: case is claimed by another moderator")
	// ErrCaseState: the case is not in a state that allows the transition (resolved, or not claimed by the caller).
	ErrCaseState = errors.New("moderation: case is not in a state that allows this")
	// ErrCaseAction: the action is not supported for this target.
	ErrCaseAction = errors.New("moderation: action not supported for this target")
)

// claim applies ClaimCase at now for actor (PermResolveReports already checked), returning the new case.
func (c Case) claim(actor Actor, now time.Time) (Case, error) {
	switch {
	case !c.State.Open():
		return c, ErrCaseState
	case c.ClaimLive(now) && c.ClaimedBy != actor.UID:
		return c, ErrCaseClaimed
	}
	c.State, c.ClaimedBy, c.ClaimExpiresAt = CaseStateInReview, actor.UID, now.Add(ClaimLease)
	c.Version++
	return c, nil
}

// release applies ReleaseCase: the claimant, an ADMIN, or anyone once the lease ran out.
func (c Case) release(actor Actor, now time.Time) (Case, error) {
	if c.State != CaseStateInReview {
		return c, ErrCaseState
	}
	if c.ClaimLive(now) && c.ClaimedBy != actor.UID && actor.Role != RoleAdmin {
		return c, ErrCaseClaimed
	}
	c.State, c.ClaimedBy, c.ClaimExpiresAt = CaseStatePending, "", time.Time{}
	c.Version++
	return c, nil
}

// resolve applies ResolveCase: the case must be IN_REVIEW under the caller's own live claim.
func (c Case) resolve(actor Actor, action CaseAction, rule, key string, now time.Time) (Case, error) {
	if !c.ClaimLive(now) || c.ClaimedBy != actor.UID {
		return c, ErrCaseState
	}
	c.State = CaseStateDismissed
	if action.Upheld() {
		c.State = CaseStateActioned
	}
	c.Resolution, c.RuleCode, c.ResolvedAt, c.ResolvedBy, c.LastIdempotencyKey = action, rule, now, actor.UID, key
	c.ClaimedBy, c.ClaimExpiresAt = "", time.Time{}
	c.Version++
	return c, nil
}

// closeByReport closes the case when its last OPEN report is resolved one by one (opsctl reports resolve, or an
// enforcement command's --report). An enforcing resolution (TAKEDOWN, SUSPENDED, PROFILE_CLEARED) makes it ACTIONED,
// any other DISMISSED; the report resolution is the rule code. Any claim is dropped and the version bumped, so a
// moderator still holding the case gets a version conflict and reloads.
func (c Case) closeByReport(actor Actor, res Resolution, now time.Time) Case {
	c.State, c.Resolution = CaseStateDismissed, CaseActionDismiss
	switch res {
	case ResolutionTakedown:
		c.State, c.Resolution = CaseStateActioned, CaseActionTakedown
	case ResolutionSuspended, ResolutionProfileCleared:
		c.State, c.Resolution = CaseStateActioned, ""
	}
	c.RuleCode, c.ResolvedAt, c.ResolvedBy, c.LastIdempotencyKey = string(res), now, actor.UID, ""
	c.ClaimedBy, c.ClaimExpiresAt = "", time.Time{}
	c.Version++
	return c
}

// appealed moves a closed case to APPEALED when the subject appeals one of its enforcements. An open case (still
// PENDING or IN_REVIEW) is left as it is: the appeal waits in the appeals queue.
func (c Case) appealed() (Case, bool) {
	if c.State != CaseStateActioned && c.State != CaseStateDismissed && c.State != CaseStateAppealResolved {
		return c, false
	}
	c.State = CaseStateAppealed
	c.Version++
	return c, true
}

// appealDecided closes an APPEALED case: APPEAL_RESOLVED, or PENDING when reports arrived after the case was closed.
func (c Case) appealDecided() (Case, bool) {
	if c.State != CaseStateAppealed {
		return c, false
	}
	c.State = CaseStateAppealResolved
	if c.LastReportedAt.After(c.ResolvedAt) {
		c.State = CaseStatePending
	}
	c.Version++
	return c, true
}
