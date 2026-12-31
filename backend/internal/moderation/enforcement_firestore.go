// enforcement_firestore.go stores enforcements/{id} and accountRestrictions/{uid}. Every write that can change what
// restricts an account (issuing, overturning, a ban lifted) re-reads the account's enforcements and rewrites its
// summary in the same transaction, so the summary is never out of step with the decisions.
//
// Queries (every one has a Limit):
//
//	mine     uid == U ORDER BY createdAt DESC LIMIT 50                         -> (uid ASC, createdAt DESC) index
//	active   uid == U LIMIT 50 (inside the transaction; filtered in code)      -> single-field index
//	appeals  appealState == PENDING ORDER BY appealedAt ASC, __name__ ASC      -> (appealState, appealedAt ASC, __name__ ASC)
//	history  the subject's enforcements as in "mine", LIMIT 20; moderationCases targetOwnerId == U AND resolution ==
//	         DISMISSED LIMIT 50 (sorted in code)                               -> single-field indexes
//	ranked   accountRestrictions leaderboardUntil > now LIMIT 1000             -> single-field index
package moderation

import (
	"context"
	"fmt"
	"slices"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	enforcementsCollection = "enforcements"
	restrictionsCollection = "accountRestrictions"
	// maxDisqualified bounds the leaderboard exclusion list one rollup reads.
	maxDisqualified = 1000
	// MaxAppealPage bounds ListAppeals; DefaultAppealPage is its default.
	MaxAppealPage     = 50
	DefaultAppealPage = 25
)

// Audit actions of enforcements and appeals.
const (
	AuditAppealSubmitted AuditAction = "APPEAL_SUBMITTED"
	AuditAppealResolved  AuditAction = "APPEAL_RESOLVED"
)

type enforcementDoc struct {
	UID          string     `firestore:"uid"`
	Kind         string     `firestore:"kind"`
	RuleCode     string     `firestore:"ruleCode"`
	CaseID       string     `firestore:"caseId"`
	TargetType   string     `firestore:"targetType"`
	TargetID     string     `firestore:"targetId"`
	Note         string     `firestore:"note"`
	Message      string     `firestore:"message,omitempty"`
	IssuedBy     string     `firestore:"issuedBy"`
	CreatedAt    time.Time  `firestore:"createdAt"`
	ExpiresAt    *time.Time `firestore:"expiresAt"`
	LiftedAt     *time.Time `firestore:"liftedAt"`
	LiftedReason string     `firestore:"liftedReason"`
	AppealState  string     `firestore:"appealState"`
	AppealText   string     `firestore:"appealText"`
	AppealedAt   *time.Time `firestore:"appealedAt"`
	AppealKey    string     `firestore:"appealKey"`
	DecidedBy    string     `firestore:"decidedBy"`
	DecidedAt    *time.Time `firestore:"decidedAt"`
	DecisionNote string     `firestore:"decisionNote"`
	// ExpireAt (TTL) is the end + EnforcementRetention; absent on an active ban and while an appeal is pending.
	ExpireAt *time.Time `firestore:"expireAt,omitempty"`
}

func toEnforcementDoc(e Enforcement) enforcementDoc {
	d := enforcementDoc{
		UID: e.UID, Kind: string(e.Kind), RuleCode: e.RuleCode, CaseID: e.CaseID, TargetType: string(e.TargetType), TargetID: e.TargetID,
		Note: e.Note, Message: e.Message, IssuedBy: e.IssuedBy, CreatedAt: e.CreatedAt.UTC(), ExpiresAt: optTime(e.ExpiresAt), LiftedAt: optTime(e.LiftedAt),
		LiftedReason: e.LiftedReason, AppealState: string(e.Appeal), AppealText: e.AppealText, AppealedAt: optTime(e.AppealedAt),
		AppealKey: e.AppealKey, DecidedBy: e.DecidedBy, DecidedAt: optTime(e.DecidedAt), DecisionNote: e.DecisionNote,
	}
	if end := e.endedAt(); !end.IsZero() && e.Appeal != AppealPending {
		d.ExpireAt = optTime(end.Add(EnforcementRetention))
	}
	return d
}

func (d enforcementDoc) toEnforcement(id string) Enforcement {
	return Enforcement{
		ID: id, UID: d.UID, Kind: EnforcementKind(d.Kind), RuleCode: d.RuleCode, CaseID: d.CaseID, TargetType: TargetType(d.TargetType),
		TargetID: d.TargetID, Note: d.Note, Message: d.Message, IssuedBy: d.IssuedBy, CreatedAt: d.CreatedAt.UTC(), ExpiresAt: fromOpt(d.ExpiresAt),
		LiftedAt: fromOpt(d.LiftedAt), LiftedReason: d.LiftedReason, Appeal: AppealState(d.AppealState), AppealText: d.AppealText,
		AppealedAt: fromOpt(d.AppealedAt), AppealKey: d.AppealKey, DecidedBy: d.DecidedBy, DecidedAt: fromOpt(d.DecidedAt),
		DecisionNote: d.DecisionNote,
	}
}

type restrictionsDoc struct {
	PostingUntil     *time.Time `firestore:"postingUntil"`
	MessagingUntil   *time.Time `firestore:"messagingUntil"`
	LeaderboardUntil *time.Time `firestore:"leaderboardUntil"`
	SuspendedUntil   *time.Time `firestore:"suspendedUntil"`
	UpdatedAt        time.Time  `firestore:"updatedAt"`
}

func (r *FirestoreRepo) enforcementRef(id string) *firestore.DocumentRef {
	return r.client.Collection(enforcementsCollection).Doc(id)
}

func (r *FirestoreRepo) restrictionsRef(uid string) *firestore.DocumentRef {
	return r.client.Collection(restrictionsCollection).Doc(uid)
}

func decodeEnforcement(s *firestore.DocumentSnapshot) (Enforcement, error) {
	var d enforcementDoc
	if err := s.DataTo(&d); err != nil {
		return Enforcement{}, fmt.Errorf("moderation: decode enforcement %s: %w", s.Ref.ID, err)
	}
	return d.toEnforcement(s.Ref.ID), nil
}

// readEnforcementTx reads one enforcement (exists=false when missing).
func (r *FirestoreRepo) readEnforcementTx(tx *firestore.Transaction, id string) (Enforcement, bool, error) {
	s, err := tx.Get(r.enforcementRef(id))
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return Enforcement{}, false, nil
		}
		return Enforcement{}, false, fmt.Errorf("moderation: read enforcement: %w", err)
	}
	e, err := decodeEnforcement(s)
	return e, true, err
}

// readAccountEnforcementsTx reads uid's newest enforcements (at most MaxMyEnforcements; the summary needs only the live
// ones, and an account with more than that many decisions is a ban case). Newest first matters: unordered, old decisions
// could fill the read and a live restriction would drop out of the summary.
func (r *FirestoreRepo) readAccountEnforcementsTx(tx *firestore.Transaction, uid string) ([]Enforcement, error) {
	docs, err := tx.Documents(r.client.Collection(enforcementsCollection).Where("uid", "==", uid).
		OrderBy("createdAt", firestore.Desc).Limit(MaxMyEnforcements)).GetAll()
	if err != nil {
		return nil, fmt.Errorf("moderation: account enforcements: %w", err)
	}
	out := make([]Enforcement, 0, len(docs))
	for _, s := range docs {
		e, err := decodeEnforcement(s)
		if err != nil {
			return nil, err
		}
		out = append(out, e)
	}
	return out, nil
}

// writeRestrictions writes uid's summary of es (with changed replacing its stored version) at now.
func (r *FirestoreRepo) writeRestrictions(b store.Batch, uid string, es []Enforcement, changed Enforcement, now time.Time) {
	merged := make([]Enforcement, 0, len(es)+1)
	found := false
	for _, e := range es {
		if e.ID == changed.ID {
			e, found = changed, true
		}
		merged = append(merged, e)
	}
	if !found {
		merged = append(merged, changed)
	}
	s := summarize(merged, now)
	b.Set(r.restrictionsRef(uid), restrictionsDoc{
		PostingUntil: optTime(s.PostingUntil), MessagingUntil: optTime(s.MessagingUntil),
		LeaderboardUntil: optTime(s.LeaderboardUntil), SuspendedUntil: optTime(s.SuspendedUntil), UpdatedAt: now.UTC(),
	})
}

// EnforceParams is one EnforceAccount.
type EnforceParams struct {
	CaseID   string
	Kind     EnforcementKind
	Days     int
	RuleCode string
	Note     string
	// Message is shown to the subject.
	Message        string
	IdempotencyKey string
	Now            time.Time
}

// EnforceAccount issues an enforcement against the account behind a case, under actor's own live claim on it. The
// enforcement, the account's summary and the ENFORCEMENT audit entry commit together; a retry with the same key
// returns the stored enforcement with replay=true.
func (r *FirestoreRepo) EnforceAccount(ctx context.Context, actor Actor, p EnforceParams) (e Enforcement, replay bool, err error) {
	if !ConsoleKind(p.Kind) || !ValidDuration(p.Kind, p.Days) {
		return Enforcement{}, false, fmt.Errorf("moderation: invalid enforcement %s/%d", p.Kind, p.Days)
	}
	_, err = store.RunTransaction(ctx, r.client, func(ctx context.Context, tx *firestore.Transaction) error {
		replay = false
		role, err := r.readStaffTx(tx, actor.UID)
		if err != nil {
			return err
		}
		a := StaffActor(actor.UID, role)
		if err := Authorize(a, PermEnforceAccount); err != nil {
			return err
		}
		cs, err := r.readCaseTx(tx, p.CaseID)
		if err != nil {
			return err
		}
		if !cs.exists {
			return ErrCaseNotFound
		}
		subject := cs.c.subject()
		if subject == "" {
			return ErrNoSubject
		}
		id := EnforcementID(subject, p.IdempotencyKey)
		prev, exists, err := r.readEnforcementTx(tx, id)
		if err != nil {
			return err
		}
		if exists {
			e, replay = prev, true
			return nil
		}
		if !cs.c.ClaimLive(p.Now) || cs.c.ClaimedBy != a.UID {
			return ErrCaseState
		}
		if subject == a.UID {
			return ErrOwnDecision
		}
		es, err := r.readAccountEnforcementsTx(tx, subject)
		if err != nil {
			return err
		}
		e = Enforcement{ID: id, UID: subject, Kind: p.Kind, RuleCode: p.RuleCode, CaseID: cs.c.ID, Note: p.Note, Message: p.Message, IssuedBy: a.UID,
			CreatedAt: p.Now.UTC(), Appeal: AppealNone}
		if cs.c.TargetType != TargetAccount {
			e.TargetType, e.TargetID = cs.c.TargetType, cs.c.TargetID
		}
		if p.Days > 0 {
			e.ExpiresAt = p.Now.Add(time.Duration(p.Days) * 24 * time.Hour).UTC()
		}
		b := store.NewFirestoreTxBatch(tx)
		b.Create(r.enforcementRef(id), toEnforcementDoc(e))
		r.writeRestrictions(b, subject, es, e, p.Now)
		until := ""
		if !e.ExpiresAt.IsZero() {
			until = e.ExpiresAt.Format(time.RFC3339)
		}
		if err := r.writeAudit(b, AuditEntry{Actor: a, Action: AuditEnforcement, TargetType: TargetAccount, TargetID: subject,
			Command: "EnforceAccount", ReasonCode: string(p.Kind) + ":" + p.RuleCode, NewState: until, Note: p.Note, At: p.Now,
			IdempotencyKey: "enforce|" + id}); err != nil {
			return err
		}
		return b.Err()
	})
	if err == nil {
		r.noteRestrictions(e.UID)
	}
	return e, replay, err
}

// MyEnforcements returns uid's enforcements, newest first, at most MaxMyEnforcements.
func (r *FirestoreRepo) MyEnforcements(ctx context.Context, uid string) ([]Enforcement, error) {
	docs, err := r.client.Collection(enforcementsCollection).Where("uid", "==", uid).OrderBy("createdAt", firestore.Desc).
		Limit(MaxMyEnforcements).Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("moderation: my enforcements: %w", err)
	}
	out := make([]Enforcement, 0, len(docs))
	for _, s := range docs {
		e, err := decodeEnforcement(s)
		if err != nil {
			return nil, err
		}
		out = append(out, e)
	}
	return out, nil
}

// HistoryEntry is one earlier decision about an account: an enforcement, or (Kind "") a dismissed case.
type HistoryEntry struct {
	Kind      EnforcementKind
	RuleCode  string
	DecidedAt time.Time
	DecidedBy string
	Appeal    AppealState
	ExpiresAt time.Time
	CaseID    string
}

const (
	// MaxAccountHistory bounds what GetCase says about the account before.
	MaxAccountHistory = 20
	// maxDismissedRead bounds the dismissed cases one history reads; they come unordered (no composite index) and the
	// newest of them are kept.
	maxDismissedRead = 50
)

// AccountHistory returns what was decided about the account behind c before, newest first, at most MaxAccountHistory:
// its enforcements, and its other cases that were dismissed. Nil when c has no account to speak of.
func (r *FirestoreRepo) AccountHistory(ctx context.Context, c Case) ([]HistoryEntry, error) {
	uid := c.subject()
	if uid == "" {
		return nil, nil
	}
	enf, err := r.client.Collection(enforcementsCollection).Where("uid", "==", uid).OrderBy("createdAt", firestore.Desc).
		Limit(MaxAccountHistory).Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("moderation: account history: %w", err)
	}
	var out []HistoryEntry
	for _, s := range enf {
		e, err := decodeEnforcement(s)
		if err != nil {
			return nil, err
		}
		out = append(out, HistoryEntry{Kind: e.Kind, RuleCode: e.RuleCode, DecidedAt: e.CreatedAt, DecidedBy: e.IssuedBy, Appeal: e.Appeal,
			ExpiresAt: e.ExpiresAt, CaseID: e.CaseID})
	}
	dismissed, err := r.client.Collection(casesCollection).Where("targetOwnerId", "==", uid).Where("resolution", "==", string(CaseActionDismiss)).
		Limit(maxDismissedRead).Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("moderation: account history: dismissed cases: %w", err)
	}
	for _, s := range dismissed {
		var d caseDoc
		if err := s.DataTo(&d); err != nil {
			return nil, fmt.Errorf("moderation: decode case: %w", err)
		}
		other := d.toCase(s.Ref.ID)
		if other.ID == c.ID || other.State.Open() || other.ResolvedAt.IsZero() {
			continue // this case, or one that new reports opened again
		}
		out = append(out, HistoryEntry{RuleCode: other.RuleCode, DecidedAt: other.ResolvedAt, DecidedBy: other.ResolvedBy, CaseID: other.ID})
	}
	slices.SortStableFunc(out, func(a, b HistoryEntry) int { return b.DecidedAt.Compare(a.DecidedAt) })
	return out[:min(len(out), MaxAccountHistory)], nil
}

// SubmitAppeal records uid's one appeal of enforcement id (ErrEnforcementNotFound when it is missing or someone
// else's), moves its case to APPEALED when the case is closed, and audits APPEAL_SUBMITTED. A retry with the same key
// returns the stored enforcement.
func (r *FirestoreRepo) SubmitAppeal(ctx context.Context, uid, id, text, key string, now time.Time) (Enforcement, error) {
	var out Enforcement
	_, err := store.RunTransaction(ctx, r.client, func(ctx context.Context, tx *firestore.Transaction) error {
		e, exists, err := r.readEnforcementTx(tx, id)
		if err != nil {
			return err
		}
		if !exists || e.UID != uid {
			return ErrEnforcementNotFound
		}
		var cs caseSnapshot
		if e.CaseID != "" {
			if cs, err = r.readCaseTx(tx, e.CaseID); err != nil {
				return err
			}
		}
		next, replay, err := e.appeal(text, key, now)
		out = next
		if err != nil || replay {
			return err
		}
		b := store.NewFirestoreTxBatch(tx)
		b.Set(r.enforcementRef(id), toEnforcementDoc(next))
		if cs.exists {
			if c, moved := cs.c.appealed(); moved {
				b.Set(r.caseRef(c.ID), toCaseDoc(c))
			}
		}
		if err := r.writeAudit(b, AuditEntry{Actor: Actor{Kind: ActorSubject}, Action: AuditAppealSubmitted, TargetType: TargetAccount,
			TargetID: uid, ReasonCode: string(e.Kind), PriorState: string(e.Appeal), NewState: string(next.Appeal), At: now}); err != nil {
			return err
		}
		return b.Err()
	})
	return out, err
}

// AppealPage is one page of the appeals queue.
type AppealPage struct {
	Appeals []Enforcement
	Next    string
}

const appealsBinding = "moderation|appeals"

// ListAppeals returns PENDING appeals, oldest first.
func (r *FirestoreRepo) ListAppeals(ctx context.Context, pageSize int, token string) (AppealPage, error) {
	pageSize = limits.Clamp(pageSize, DefaultAppealPage, MaxAppealPage)
	q := r.client.Collection(enforcementsCollection).Where("appealState", "==", string(AppealPending)).
		OrderBy("appealedAt", firestore.Asc).OrderBy(firestore.DocumentID, firestore.Asc)
	if token != "" {
		cur, err := r.openPage(appealsBinding, token)
		if err != nil {
			return AppealPage{}, err
		}
		q = q.StartAfter(cur.CreatedAt, cur.DocID)
	}
	docs, err := q.Limit(pageSize).Documents(ctx).GetAll()
	if err != nil {
		return AppealPage{}, fmt.Errorf("moderation: list appeals: %w", err)
	}
	out := AppealPage{Appeals: make([]Enforcement, 0, len(docs))}
	for _, s := range docs {
		e, err := decodeEnforcement(s)
		if err != nil {
			return AppealPage{}, err
		}
		out.Appeals = append(out.Appeals, e)
	}
	if len(docs) == pageSize {
		last := out.Appeals[len(out.Appeals)-1]
		out.Next = r.sealPage(appealsBinding, last.AppealedAt, last.ID)
	}
	return out, nil
}

// GetEnforcement returns one enforcement (ErrEnforcementNotFound when missing).
func (r *FirestoreRepo) GetEnforcement(ctx context.Context, id string) (Enforcement, error) {
	s, err := r.enforcementRef(id).Get(ctx)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return Enforcement{}, ErrEnforcementNotFound
		}
		return Enforcement{}, fmt.Errorf("moderation: get enforcement: %w", err)
	}
	return decodeEnforcement(s)
}

// ResolveAppeal decides a PENDING appeal as actor. OVERTURN lifts the enforcement and rewrites the account's summary
// in the same transaction; the case moves APPEALED -> APPEAL_RESOLVED (PENDING when reports arrived meanwhile).
// Deciding it again the same way returns the stored enforcement.
func (r *FirestoreRepo) ResolveAppeal(ctx context.Context, actor Actor, id string, d AppealDecision, note string, now time.Time) (Enforcement, error) {
	var out Enforcement
	_, err := store.RunTransaction(ctx, r.client, func(ctx context.Context, tx *firestore.Transaction) error {
		role, err := r.readStaffTx(tx, actor.UID)
		if err != nil {
			return err
		}
		a := StaffActor(actor.UID, role)
		if err := Authorize(a, PermEnforceAccount); err != nil {
			return err
		}
		e, exists, err := r.readEnforcementTx(tx, id)
		if err != nil {
			return err
		}
		if !exists {
			return ErrEnforcementNotFound
		}
		var cs caseSnapshot
		if e.CaseID != "" {
			if cs, err = r.readCaseTx(tx, e.CaseID); err != nil {
				return err
			}
		}
		var es []Enforcement
		if d == AppealOverturn {
			if es, err = r.readAccountEnforcementsTx(tx, e.UID); err != nil {
				return err
			}
		}
		next, replay, err := e.decide(a, d, note, now)
		out = next
		if err != nil || replay {
			return err
		}
		b := store.NewFirestoreTxBatch(tx)
		b.Set(r.enforcementRef(id), toEnforcementDoc(next))
		if d == AppealOverturn {
			r.writeRestrictions(b, e.UID, es, next, now)
		}
		if cs.exists {
			if c, moved := cs.c.appealDecided(); moved {
				b.Set(r.caseRef(c.ID), toCaseDoc(c))
			}
		}
		if err := r.writeAudit(b, AuditEntry{Actor: a, Action: AuditAppealResolved, TargetType: TargetAccount, TargetID: e.UID,
			ReasonCode: string(d) + ":" + string(e.Kind), PriorState: string(e.Appeal), NewState: string(next.Appeal), Note: note, At: now}); err != nil {
			return err
		}
		return b.Err()
	})
	if err == nil && d == AppealOverturn {
		r.noteRestrictions(out.UID)
	}
	return out, err
}

// RecordBan records a BAN against uid after `opsctl suspend-user` suspended the account, so the subject sees it and
// can appeal it. Re-running is safe: an account with an active BAN record gets no second one (that one is returned).
func (r *FirestoreRepo) RecordBan(ctx context.Context, actor Actor, uid, rule string, now time.Time) (Enforcement, error) {
	var out Enforcement
	_, err := store.RunTransaction(ctx, r.client, func(ctx context.Context, tx *firestore.Transaction) error {
		role, err := r.readStaffTx(tx, actor.UID)
		if err != nil {
			return err
		}
		a := StaffActor(actor.UID, role)
		if err := Authorize(a, PermEnforceAccount); err != nil {
			return err
		}
		es, err := r.readAccountEnforcementsTx(tx, uid)
		if err != nil {
			return err
		}
		for _, e := range es {
			if e.Kind == EnforceBan && e.Active(now) {
				out = e
				return nil
			}
		}
		out = Enforcement{ID: EnforcementID(uid, fmt.Sprintf("ban-%d", now.UnixNano())), UID: uid, Kind: EnforceBan, RuleCode: rule,
			IssuedBy: a.UID, CreatedAt: now.UTC(), Appeal: AppealNone}
		b := store.NewFirestoreTxBatch(tx)
		b.Create(r.enforcementRef(out.ID), toEnforcementDoc(out))
		return b.Err()
	})
	return out, err
}

// LiftBans lifts uid's active BAN records after `opsctl unsuspend-user`; a pending appeal of one is closed as
// OVERTURNED by actor. Returns how many were lifted.
func (r *FirestoreRepo) LiftBans(ctx context.Context, actor Actor, uid string, now time.Time) (int, error) {
	n := 0
	_, err := store.RunTransaction(ctx, r.client, func(ctx context.Context, tx *firestore.Transaction) error {
		n = 0
		role, err := r.readStaffTx(tx, actor.UID)
		if err != nil {
			return err
		}
		a := StaffActor(actor.UID, role)
		if err := Authorize(a, PermEnforceAccount); err != nil {
			return err
		}
		es, err := r.readAccountEnforcementsTx(tx, uid)
		if err != nil {
			return err
		}
		b := store.NewFirestoreTxBatch(tx)
		for _, e := range es {
			if e.Kind != EnforceBan || !e.LiftedAt.IsZero() {
				continue
			}
			e.LiftedAt, e.LiftedReason = now.UTC(), LiftUnsuspended
			if e.Appeal == AppealPending {
				e.Appeal, e.DecidedBy, e.DecidedAt = AppealOverturned, a.UID, now.UTC()
			}
			b.Set(r.enforcementRef(e.ID), toEnforcementDoc(e))
			n++
		}
		return b.Err()
	})
	return n, err
}

// Restrictions reads uid's summary (zero when the account has none).
func (r *FirestoreRepo) Restrictions(ctx context.Context, uid string) (Restrictions, error) {
	s, err := r.restrictionsRef(uid).Get(ctx)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return Restrictions{}, nil
		}
		return Restrictions{}, fmt.Errorf("moderation: restrictions: %w", err)
	}
	var d restrictionsDoc
	if err := s.DataTo(&d); err != nil {
		return Restrictions{}, fmt.Errorf("moderation: decode restrictions: %w", err)
	}
	return Restrictions{PostingUntil: fromOpt(d.PostingUntil), MessagingUntil: fromOpt(d.MessagingUntil),
		LeaderboardUntil: fromOpt(d.LeaderboardUntil), SuspendedUntil: fromOpt(d.SuspendedUntil)}, nil
}

// LeaderboardDisqualified returns the accounts disqualified from the leaderboards at now (at most maxDisqualified;
// rankings.Disqualifier).
func (r *FirestoreRepo) LeaderboardDisqualified(ctx context.Context, now time.Time) (map[string]struct{}, error) {
	docs, err := r.client.Collection(restrictionsCollection).Where("leaderboardUntil", ">", now.UTC()).Limit(maxDisqualified).Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("moderation: disqualified: %w", err)
	}
	out := make(map[string]struct{}, len(docs))
	for _, s := range docs {
		out[s.Ref.ID] = struct{}{}
	}
	return out, nil
}

// purgeEnforcements is the account-deletion part of enforcements: the account's own enforcements and summary are
// deleted, and its uid as an issuing or deciding moderator replaced. One page per kind per call.
func (r *FirestoreRepo) purgeEnforcements(ctx context.Context, uid string) (bool, error) {
	if _, err := r.restrictionsRef(uid).Delete(ctx); err != nil && status.Code(err) != codes.NotFound {
		return false, fmt.Errorf("moderation: purge restrictions: %w", err)
	}
	col := r.client.Collection(enforcementsCollection)
	done := true
	for _, field := range []string{"uid", "issuedBy", "decidedBy"} {
		docs, err := col.Where(field, "==", uid).Limit(opsPage).Documents(ctx).GetAll()
		if err != nil {
			return false, fmt.Errorf("moderation: purge enforcements by %s: %w", field, err)
		}
		if len(docs) == 0 {
			continue
		}
		b := store.NewFirestoreBatch(r.client)
		for _, s := range docs {
			if field == "uid" {
				b.Delete(s.Ref)
			} else {
				b.Update(s.Ref, []firestore.Update{{Path: field, Value: deletedAccount}})
			}
		}
		if err := b.Commit(ctx); err != nil {
			return false, fmt.Errorf("moderation: purge enforcements: %w", err)
		}
		if len(docs) == opsPage {
			done = false
		}
	}
	return done, nil
}
