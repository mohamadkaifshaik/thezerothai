// case_firestore.go stores moderationCases/{caseId} and runs the case transitions. Every transition is one
// transaction that checks the expected version, writes the case with version+1 and writes its audit entry.
//
// Queries (every one has a Limit):
//
//	queue    state == S [AND targetType == T] [AND severity == V] ORDER BY priority DESC, firstReportedAt ASC, __name__ ASC
//	         -> (state, [targetType,] [severity,] priority DESC, firstReportedAt ASC, __name__ ASC) indexes
//	reports  caseId == C ORDER BY createdAt DESC LIMIT 50     -> (caseId ASC, createdAt DESC) index
//	open     caseId == C AND status == OPEN LIMIT 400 (200)    -> single-field indexes (equality merge)
//	backfill status == OPEN ORDER BY __name__ LIMIT n          -> single-field index
package moderation

import (
	"context"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const casesCollection = "moderationCases"

// Audit actions of case transitions.
const (
	AuditCaseClaimed  AuditAction = "CASE_CLAIMED"
	AuditCaseReleased AuditAction = "CASE_RELEASED"
	AuditCaseResolved AuditAction = "CASE_RESOLVED"
)

type caseDoc struct {
	TargetType         string         `firestore:"targetType"`
	TargetID           string         `firestore:"targetId"`
	TargetOwnerID      string         `firestore:"targetOwnerId"`
	State              string         `firestore:"state"`
	Severity           string         `firestore:"severity"`
	Priority           int64          `firestore:"priority"`
	ReporterCount      int            `firestore:"reporterCount"`
	Weighted           float64        `firestore:"weighted"`
	UrgentWeighted     float64        `firestore:"urgentWeighted"`
	UrgentEstablished  int            `firestore:"urgentEstablished"`
	ReasonCounts       map[string]int `firestore:"reasonCounts"`
	FirstReportedAt    time.Time      `firestore:"firstReportedAt"`
	LastReportedAt     time.Time      `firestore:"lastReportedAt"`
	ClaimedBy          string         `firestore:"claimedBy"`
	ClaimExpiresAt     *time.Time     `firestore:"claimExpiresAt"`
	Version            int64          `firestore:"version"`
	Resolution         string         `firestore:"resolution"`
	RuleCode           string         `firestore:"ruleCode"`
	ResolvedAt         *time.Time     `firestore:"resolvedAt"`
	ResolvedBy         string         `firestore:"resolvedBy"`
	LastIdempotencyKey string         `firestore:"lastIdempotencyKey"`
	// ExpireAt (TTL) is set while the case is closed (resolvedAt + Retention) and absent while it is open, like reports,
	// and while it is under a preservation hold.
	ExpireAt *time.Time `firestore:"expireAt,omitempty"`
	// Hold is always written (never omitted) so purgeCases can query hold == false.
	Hold       bool           `firestore:"hold"`
	HoldReason string         `firestore:"holdReason,omitempty"`
	LinkFlags  []string       `firestore:"linkFlags,omitempty"`
	Cluster    ClusterSummary `firestore:"cluster,omitempty"`
}

func optTime(t time.Time) *time.Time {
	if t.IsZero() {
		return nil
	}
	u := t.UTC()
	return &u
}

func fromOpt(t *time.Time) time.Time {
	if t == nil {
		return time.Time{}
	}
	return t.UTC()
}

func toCaseDoc(c Case) caseDoc {
	rc := make(map[string]int, len(c.ReasonCounts))
	for k, v := range c.ReasonCounts {
		rc[string(k)] = v
	}
	d := caseDoc{
		TargetType: string(c.TargetType), TargetID: c.TargetID, TargetOwnerID: c.TargetOwnerID, State: string(c.State),
		Severity: string(c.Severity), Priority: c.Priority, ReporterCount: c.ReporterCount, Weighted: c.Weighted,
		UrgentWeighted: c.UrgentWeighted, UrgentEstablished: c.UrgentEstablished, ReasonCounts: rc,
		FirstReportedAt: c.FirstReportedAt.UTC(), LastReportedAt: c.LastReportedAt.UTC(), ClaimedBy: c.ClaimedBy,
		ClaimExpiresAt: optTime(c.ClaimExpiresAt), Version: c.Version, Resolution: string(c.Resolution), RuleCode: c.RuleCode,
		ResolvedAt: optTime(c.ResolvedAt), ResolvedBy: c.ResolvedBy, LastIdempotencyKey: c.LastIdempotencyKey,
		Hold: c.Hold, HoldReason: c.HoldReason, LinkFlags: flagStrings(c.LinkFlags), Cluster: c.Cluster,
	}
	if !c.State.Open() && !c.ResolvedAt.IsZero() && !c.Hold {
		d.ExpireAt = optTime(c.ResolvedAt.Add(Retention))
	}
	return d
}

func (d caseDoc) toCase(id string) Case {
	rc := make(map[Reason]int, len(d.ReasonCounts))
	for k, v := range d.ReasonCounts {
		rc[Reason(k)] = v
	}
	return Case{
		ID: id, TargetType: TargetType(d.TargetType), TargetID: d.TargetID, TargetOwnerID: d.TargetOwnerID, State: CaseState(d.State),
		Severity: CaseSeverity(d.Severity), Priority: d.Priority, ReporterCount: d.ReporterCount, Weighted: d.Weighted,
		UrgentWeighted: d.UrgentWeighted, UrgentEstablished: d.UrgentEstablished, ReasonCounts: rc,
		FirstReportedAt: d.FirstReportedAt.UTC(), LastReportedAt: d.LastReportedAt.UTC(), ClaimedBy: d.ClaimedBy,
		ClaimExpiresAt: fromOpt(d.ClaimExpiresAt), Version: d.Version, Resolution: CaseAction(d.Resolution), RuleCode: d.RuleCode,
		ResolvedAt: fromOpt(d.ResolvedAt), ResolvedBy: d.ResolvedBy, LastIdempotencyKey: d.LastIdempotencyKey,
		Hold: d.Hold, HoldReason: d.HoldReason, LinkFlags: flagsOf(d.LinkFlags), Cluster: d.Cluster,
	}
}

func (r *FirestoreRepo) caseRef(id string) *firestore.DocumentRef {
	return r.client.Collection(casesCollection).Doc(id)
}

// caseSnapshot is a case read inside a transaction; exists=false for a target with no case yet.
type caseSnapshot struct {
	c      Case
	exists bool
}

func (r *FirestoreRepo) readCaseTx(tx *firestore.Transaction, id string) (caseSnapshot, error) {
	s, err := tx.Get(r.caseRef(id))
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return caseSnapshot{c: Case{ID: id}}, nil
		}
		return caseSnapshot{}, fmt.Errorf("moderation: read case: %w", err)
	}
	var d caseDoc
	if err := s.DataTo(&d); err != nil {
		return caseSnapshot{}, fmt.Errorf("moderation: decode case: %w", err)
	}
	return caseSnapshot{c: d.toCase(id), exists: true}, nil
}

// writeCaseForReport folds rep (new or reopened) into its case and sets rep's case id. It runs inside Create's
// transaction, so the report and its case can never disagree.
// writeCaseForReport folds rep into its case and returns whether the case is under a preservation hold afterwards.
func (r *FirestoreRepo) writeCaseForReport(b store.Batch, cs caseSnapshot, rep Report, newReporter bool) (held bool) {
	c := cs.c
	if !cs.exists {
		c.TargetType, c.TargetID, c.TargetOwnerID = rep.TargetType, rep.TargetID, rep.TargetOwnerID
	}
	age := rep.ReporterAge
	if age == "" {
		age = ReporterOlder
	}
	c.addReportWithWeight(rep.Reason, age, rep.ReporterWeight, newReporter, rep.CreatedAt, rep.LinkFlags)
	if newReporter && (rep.DeviceHash != "" || rep.SubnetHash != "" || rep.ReporterWeight > 0) {
		c.Cluster.Record(rep.DeviceHash, rep.SubnetHash, age, rep.CreatedAt)
	}
	c.Version++
	b.Set(r.caseRef(c.ID), toCaseDoc(c))
	// The report document carries the case id (toDoc / reopenUpdates write rep.CaseID); Create sets it before.
	return c.Hold
}

// CaseFilter narrows ListCases.
type CaseFilter struct {
	State      CaseState
	TargetType TargetType
	Severity   CaseSeverity
}

// CasePage is one page of the queue.
type CasePage struct {
	Cases []Case
	Next  string
}

// ErrBadPageToken: the page token is not one ListCases issued.
var ErrBadPageToken = errors.New("moderation: bad page token")

// ListCases returns one page of the queue, highest priority first, then oldest first.
func (r *FirestoreRepo) ListCases(ctx context.Context, f CaseFilter, pageSize int, token string) (CasePage, error) {
	pageSize = limits.Clamp(pageSize, DefaultCasePage, MaxCasePage)
	q := r.client.Collection(casesCollection).Where("state", "==", string(f.State))
	if f.TargetType != "" {
		q = q.Where("targetType", "==", string(f.TargetType))
	}
	if f.Severity != "" {
		q = q.Where("severity", "==", string(f.Severity))
	}
	q = q.OrderBy("priority", firestore.Desc).OrderBy("firstReportedAt", firestore.Asc).OrderBy(firestore.DocumentID, firestore.Asc)
	binding := "moderation|cases|" + string(f.State) + "|" + string(f.TargetType) + "|" + string(f.Severity)
	if token != "" {
		cur, err := r.openPage(binding, token)
		if err != nil {
			return CasePage{}, err
		}
		p, id, _ := strings.Cut(cur.DocID, ":")
		priority, err := strconv.ParseInt(p, 10, 64)
		if err != nil || id == "" {
			return CasePage{}, ErrBadPageToken
		}
		q = q.StartAfter(priority, cur.CreatedAt, id)
	}
	docs, err := q.Limit(pageSize).Documents(ctx).GetAll()
	if err != nil {
		return CasePage{}, fmt.Errorf("moderation: list cases: %w", err)
	}
	out := CasePage{Cases: make([]Case, 0, len(docs))}
	for _, s := range docs {
		var d caseDoc
		if err := s.DataTo(&d); err != nil {
			return CasePage{}, fmt.Errorf("moderation: decode case %s: %w", s.Ref.ID, err)
		}
		out.Cases = append(out.Cases, d.toCase(s.Ref.ID))
	}
	if len(docs) == pageSize {
		last := out.Cases[len(out.Cases)-1]
		out.Next = r.sealPage(binding, last.FirstReportedAt, strconv.FormatInt(last.Priority, 10)+":"+last.ID)
	}
	return out, nil
}

// CaseDetail is a case with its newest reports and the newest report's evidence.
type CaseDetail struct {
	Case    Case
	Reports []Report
	// Evidence is the newest report's (MESSAGE: with its child), nil when the case has no report with evidence.
	Evidence *Evidence
}

// MaxCaseDetailReports bounds GetCase's report list.
const MaxCaseDetailReports = 50

// GetCase returns one case (ErrCaseNotFound when missing), its newest reports and the newest report's evidence.
func (r *FirestoreRepo) GetCase(ctx context.Context, id string) (CaseDetail, error) {
	if id == "" {
		return CaseDetail{}, ErrCaseNotFound
	}
	s, err := r.caseRef(id).Get(ctx)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return CaseDetail{}, ErrCaseNotFound
		}
		return CaseDetail{}, fmt.Errorf("moderation: get case: %w", err)
	}
	var d caseDoc
	if err := s.DataTo(&d); err != nil {
		return CaseDetail{}, fmt.Errorf("moderation: decode case: %w", err)
	}
	out := CaseDetail{Case: d.toCase(id)}
	docs, err := r.client.Collection(reportsCollection).Where("caseId", "==", id).OrderBy("createdAt", firestore.Desc).
		Limit(MaxCaseDetailReports).Documents(ctx).GetAll()
	if err != nil {
		return CaseDetail{}, fmt.Errorf("moderation: case reports: %w", err)
	}
	for _, rs := range docs {
		var rd reportDoc
		if err := rs.DataTo(&rd); err != nil {
			return CaseDetail{}, fmt.Errorf("moderation: decode report %s: %w", rs.Ref.ID, err)
		}
		out.Reports = append(out.Reports, rd.toReport(rs.Ref.ID))
	}
	if len(out.Reports) > 0 {
		full, err := r.Get(ctx, out.Reports[0].ID) // reads a MESSAGE report's evidence child
		if err != nil {
			return CaseDetail{}, err
		}
		out.Evidence = full.Evidence
	}
	return out, nil
}

// transitionCase runs one case transition: re-read the actor's role (perm), the case (expected version), apply step,
// write the case and its audit entry. extra may add writes (it runs after every read).
func (r *FirestoreRepo) transitionCase(ctx context.Context, actor Actor, id string, expected int64, perm Permission,
	step func(Case, Actor) (Case, error), audit func(before, after Case, a Actor) AuditEntry,
	pre func(tx *firestore.Transaction, c Case) error, extra func(b store.Batch, before, after Case) error) (Case, error) {
	var out Case
	_, err := store.RunTransaction(ctx, r.client, func(ctx context.Context, tx *firestore.Transaction) error {
		role, err := r.readStaffTx(tx, actor.UID)
		if err != nil {
			return err
		}
		a := StaffActor(actor.UID, role)
		if err := Authorize(a, perm); err != nil {
			return err
		}
		cs, err := r.readCaseTx(tx, id)
		if err != nil {
			return err
		}
		if !cs.exists {
			return ErrCaseNotFound
		}
		out = cs.c
		if pre != nil {
			if err := pre(tx, cs.c); err != nil {
				return err
			}
		}
		if cs.c.Version != expected {
			return ErrCaseVersion
		}
		next, err := step(cs.c, a)
		if err != nil {
			return err
		}
		b := store.NewFirestoreTxBatch(tx)
		b.Set(r.caseRef(id), toCaseDoc(next))
		if err := r.writeAudit(b, audit(cs.c, next, a)); err != nil {
			return err
		}
		if extra != nil {
			if err := extra(b, cs.c, next); err != nil {
				return err
			}
		}
		out = next
		return b.Err()
	})
	return out, err
}

func caseAudit(action AuditAction, reason, note string, now time.Time) func(before, after Case, a Actor) AuditEntry {
	return func(before, after Case, a Actor) AuditEntry {
		return AuditEntry{Actor: a, Action: action, TargetType: after.TargetType, TargetID: after.TargetID, ReasonCode: reason,
			PriorState: string(before.State), NewState: string(after.State), Note: note, At: now}
	}
}

// ClaimCase moves a case to IN_REVIEW for actor with a ClaimLease lease.
func (r *FirestoreRepo) ClaimCase(ctx context.Context, actor Actor, id string, expected int64, now time.Time) (Case, error) {
	return r.transitionCase(ctx, actor, id, expected, PermResolveReports,
		func(c Case, a Actor) (Case, error) { return c.claim(a, now) }, caseAudit(AuditCaseClaimed, "", "", now), nil, nil)
}

// ReleaseCase moves a case back to PENDING.
func (r *FirestoreRepo) ReleaseCase(ctx context.Context, actor Actor, id string, expected int64, now time.Time) (Case, error) {
	return r.transitionCase(ctx, actor, id, expected, PermResolveReports,
		func(c Case, a Actor) (Case, error) { return c.release(a, now) }, caseAudit(AuditCaseReleased, "", "", now), nil, nil)
}

// ResolveCaseParams is one ResolveCase.
type ResolveCaseParams struct {
	ID             string
	Expected       int64
	Action         CaseAction
	RuleCode       string
	Note           string
	IdempotencyKey string
	Now            time.Time
}

// ResolveCaseResult says what ResolveCase did. Replay: the case was already closed by this idempotency key.
type ResolveCaseResult struct {
	Case            Case
	ReportsResolved int
	Replay          bool
}

// ResolveCase closes a case under actor's own claim and resolves its OPEN reports with the action's resolution: the
// first reportsPerTx in the same transaction as the case and its one CASE_RESOLVED audit entry, the rest after it. A retry with the same idempotency
// key after success is a replay that writes nothing. It does not perform the enforcement itself (the admin server does
// that before calling, idempotently).
func (r *FirestoreRepo) ResolveCase(ctx context.Context, actor Actor, p ResolveCaseParams) (ResolveCaseResult, error) {
	var res ResolveCaseResult
	var open []*firestore.DocumentSnapshot
	var children map[string]time.Time
	c, err := r.transitionCase(ctx, actor, p.ID, p.Expected, PermResolveReports,
		func(c Case, a Actor) (Case, error) {
			return c.resolve(a, p.Action, p.RuleCode, p.IdempotencyKey, p.Now)
		},
		func(before, after Case, a Actor) AuditEntry {
			e := caseAudit(AuditCaseResolved, string(p.Action)+":"+p.RuleCode, p.Note, p.Now)(before, after, a)
			e.IdempotencyKey = p.IdempotencyKey
			return e
		},
		func(tx *firestore.Transaction, c Case) error {
			if p.IdempotencyKey != "" && c.LastIdempotencyKey == p.IdempotencyKey && !c.State.Open() {
				res.Replay = true
				return errReplay
			}
			if p.Action == CaseActionEnforced {
				if err := r.requireEnforcedTx(tx, c); err != nil {
					return err
				}
			}
			var err error
			open, err = tx.Documents(r.client.Collection(reportsCollection).Where("caseId", "==", c.ID).
				Where("status", "==", string(StatusOpen)).Limit(reportsPerTx(c.TargetType))).GetAll()
			if err != nil {
				return fmt.Errorf("moderation: open reports of case: %w", err)
			}
			children, err = r.readEvidenceExpiry(tx, c.TargetType, open)
			return err
		},
		func(b store.Batch, _, after Case) error {
			r.resolveOpenReports(b, open, children, p.Action, p.RuleCode, p.Now, after.Hold)
			res.ReportsResolved = len(open)
			return nil
		})
	if errors.Is(err, errReplay) {
		res = ResolveCaseResult{Case: c, Replay: true}
	} else if err != nil {
		return ResolveCaseResult{Case: c}, err
	} else {
		res.Case = c
	}
	if res.Replay || res.ReportsResolved == reportsPerTx(res.Case.TargetType) {
		// A brigaded case can hold more OPEN reports than one transaction may write: finish them (a retry of the same
		// call, which replays, finishes them too).
		n, err := r.resolveLeftovers(ctx, p)
		res.ReportsResolved += n
		if err != nil {
			return res, err
		}
	}
	return res, nil
}

// requireEnforcedTx refuses (ErrCaseState) to close c as enforced when no enforcement issued under it stands: the
// record must not say the account was acted on when it was not.
func (r *FirestoreRepo) requireEnforcedTx(tx *firestore.Transaction, c Case) error {
	uid := c.subject()
	if uid == "" {
		return ErrCaseState
	}
	es, err := r.readAccountEnforcementsTx(tx, uid)
	if err != nil {
		return err
	}
	for _, e := range es {
		if e.CaseID == c.ID && e.LiftedAt.IsZero() {
			return nil
		}
	}
	return ErrCaseState
}

// maxLeftoverBatches bounds resolveLeftovers per call (up to 8,000 reports); a retry of ResolveCase continues.
const maxLeftoverBatches = 20

// resolveLeftovers resolves the OPEN reports a closed case still has, MaxCaseReports per transaction. Each batch
// re-reads the case and runs only while it is still closed by this call's idempotency key: a new report reopens the
// case in the same transaction that writes the report, so while that holds every OPEN report of the case predates the
// decision.
func (r *FirestoreRepo) resolveLeftovers(ctx context.Context, p ResolveCaseParams) (int, error) {
	total := 0
	for i := 0; i < maxLeftoverBatches; i++ {
		n, full := 0, false
		_, err := store.RunTransaction(ctx, r.client, func(ctx context.Context, tx *firestore.Transaction) error {
			n, full = 0, false
			cs, err := r.readCaseTx(tx, p.ID)
			if err != nil {
				return err
			}
			if !cs.exists || cs.c.State.Open() || cs.c.LastIdempotencyKey != p.IdempotencyKey {
				return nil
			}
			open, err := tx.Documents(r.client.Collection(reportsCollection).Where("caseId", "==", p.ID).
				Where("status", "==", string(StatusOpen)).Limit(reportsPerTx(cs.c.TargetType))).GetAll()
			if err != nil {
				return fmt.Errorf("moderation: leftover reports of case: %w", err)
			}
			children, err := r.readEvidenceExpiry(tx, cs.c.TargetType, open)
			if err != nil {
				return err
			}
			b := store.NewFirestoreTxBatch(tx)
			r.resolveOpenReports(b, open, children, cs.c.Resolution, cs.c.RuleCode, cs.c.ResolvedAt, cs.c.Hold)
			n, full = len(open), len(open) == reportsPerTx(cs.c.TargetType)
			return b.Err()
		})
		total += n
		if err != nil {
			return total, err
		}
		if !full {
			return total, nil
		}
	}
	return total, nil
}

// readEvidenceExpiry reads the copied-message evidence children of a MESSAGE case's open reports (report id -> the
// child's expireAt; a report without a child is absent). Other target types have no child.
func (r *FirestoreRepo) readEvidenceExpiry(tx *firestore.Transaction, t TargetType, open []*firestore.DocumentSnapshot) (map[string]time.Time, error) {
	if !t.hasEvidenceChild() || len(open) == 0 {
		return nil, nil
	}
	refs := make([]*firestore.DocumentRef, len(open))
	for i, s := range open {
		refs[i] = r.evidenceRef(s.Ref.ID)
	}
	snaps, err := tx.GetAll(refs)
	if err != nil {
		return nil, fmt.Errorf("moderation: read case evidence: %w", err)
	}
	out := make(map[string]time.Time, len(snaps))
	for i, cs := range snaps {
		if !cs.Exists() {
			continue
		}
		var c evidenceChild
		if err := cs.DataTo(&c); err != nil {
			return nil, fmt.Errorf("moderation: decode case evidence %s: %w", open[i].Ref.ID, err)
		}
		out[open[i].Ref.ID] = fromOpt(c.ExpireAt) // zero: no expiry (a preservation hold)
	}
	return out, nil
}

// resolveOpenReports resolves open with the case action's resolution and the rule code as the note, and shortens a
// copied message's expiry to resolvedAt + Retention, exactly as Resolve does for one report. Under a preservation hold
// (held) the reports get no expiry and the evidence keeps none.
func (r *FirestoreRepo) resolveOpenReports(b store.Batch, open []*firestore.DocumentSnapshot, children map[string]time.Time,
	action CaseAction, rule string, at time.Time, held bool) {
	exp := at.Add(Retention).UTC()
	var expVal any = exp
	if held {
		expVal = firestore.Delete
	}
	for _, s := range open {
		b.Update(s.Ref, []firestore.Update{
			{Path: "status", Value: string(StatusResolved)}, {Path: "resolvedAt", Value: at.UTC()},
			{Path: "resolution", Value: string(action.Resolution())}, {Path: "resolutionNote", Value: rule},
			{Path: "expireAt", Value: expVal},
		})
		if ce, ok := children[s.Ref.ID]; ok && !held && (ce.IsZero() || ce.After(exp)) {
			b.Update(r.evidenceRef(s.Ref.ID), []firestore.Update{{Path: "expireAt", Value: exp}})
		}
	}
}

// errReplay ends a ResolveCase transaction that found its own earlier success.
var errReplay = errors.New("moderation: replay")

// BackfillCases folds up to limit OPEN reports that have no case into their cases, in id order after `after`, and
// returns the last id read ("" when done). Re-running converges: a report with a case id is skipped.
func (r *FirestoreRepo) BackfillCases(ctx context.Context, after string, limit int) (next string, folded int, err error) {
	if limit <= 0 || limit > 100 {
		limit = 100
	}
	q := r.client.Collection(reportsCollection).Where("status", "==", string(StatusOpen)).OrderBy(firestore.DocumentID, firestore.Asc)
	if after != "" {
		q = q.StartAfter(after)
	}
	docs, err := q.Limit(limit).Documents(ctx).GetAll()
	if err != nil {
		return "", 0, fmt.Errorf("moderation: backfill cases: %w", err)
	}
	for _, s := range docs {
		_, err := store.RunTransaction(ctx, r.client, func(ctx context.Context, tx *firestore.Transaction) error {
			rs, err := tx.Get(s.Ref)
			if err != nil {
				return err
			}
			var d reportDoc
			if err := rs.DataTo(&d); err != nil {
				return err
			}
			if d.CaseID != "" || Status(d.Status) != StatusOpen {
				return errReplay
			}
			rep := d.toReport(s.Ref.ID)
			cs, err := r.readCaseTx(tx, CaseID(rep.TargetType, rep.TargetID))
			if err != nil {
				return err
			}
			b := store.NewFirestoreTxBatch(tx)
			rep.CaseID = cs.c.ID
			r.writeCaseForReport(b, cs, rep, true)
			b.Update(s.Ref, []firestore.Update{{Path: "caseId", Value: cs.c.ID}})
			return b.Err()
		})
		switch {
		case errors.Is(err, errReplay):
		case err != nil:
			return "", folded, fmt.Errorf("moderation: backfill report %s: %w", s.Ref.ID, err)
		default:
			folded++
		}
	}
	if len(docs) < limit {
		return "", folded, nil
	}
	return docs[len(docs)-1].Ref.ID, folded, nil
}

// purgeCases is the account-deletion part of cases, run by PurgeReporter's last page: cases about the account (its
// content or the account itself) are deleted, since the content is erased with the account and the reports keep
// their own evidence until their TTL; the account's uid as a claimant or resolver is replaced, and a live claim it
// held is released (version bumped, so a moderator holding the old version reloads). One page per kind per call.
func (r *FirestoreRepo) purgeCases(ctx context.Context, uid string) (cleared int, done bool, err error) {
	col := r.client.Collection(casesCollection)
	done = true
	for _, field := range []string{"targetOwnerId", "targetId", "claimedBy", "resolvedBy"} {
		q := col.Where(field, "==", uid)
		if field == "targetOwnerId" || field == "targetId" {
			// A case under a preservation hold is kept, target uid included: it is the evidence the hold preserves
			// (legal obligation), released only by an ADMIN; its reporters are still pseudonymised by PurgeReporter.
			q = q.Where("hold", "==", false)
		}
		docs, err := q.Limit(opsPage).Documents(ctx).GetAll()
		if err != nil {
			return cleared, false, fmt.Errorf("moderation: purge cases by %s: %w", field, err)
		}
		if len(docs) == 0 {
			continue
		}
		b := store.NewFirestoreBatch(r.client)
		for _, s := range docs {
			switch field {
			case "targetOwnerId", "targetId":
				b.Delete(s.Ref)
			case "claimedBy":
				up := []firestore.Update{{Path: "claimedBy", Value: ""}, {Path: "claimExpiresAt", Value: nil}, {Path: "version", Value: firestore.Increment(1)}}
				if st, _ := s.DataAt("state"); st == string(CaseStateInReview) {
					up = append(up, firestore.Update{Path: "state", Value: string(CaseStatePending)})
				}
				b.Update(s.Ref, up)
			default:
				b.Update(s.Ref, []firestore.Update{{Path: "resolvedBy", Value: deletedAccount}})
			}
		}
		if err := b.Commit(ctx); err != nil {
			return cleared, false, fmt.Errorf("moderation: purge cases: %w", err)
		}
		cleared += len(docs)
		if len(docs) == opsPage {
			done = false
		}
	}
	return cleared, done, nil
}
