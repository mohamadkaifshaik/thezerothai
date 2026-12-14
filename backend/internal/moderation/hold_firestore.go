package moderation

import (
	"context"
	"errors"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// Audit actions of the preservation hold.
const (
	AuditHoldPlaced   AuditAction = "CASE_HOLD_PLACED"
	AuditHoldReleased AuditAction = "CASE_HOLD_RELEASED"
)

// holdPage is how many of a case's reports one hold batch touches (each MESSAGE report also has an evidence child).
const holdPage = 200

// ErrHoldNote: placing or releasing a hold by hand needs a note (the request or the reason it no longer applies).
var ErrHoldNote = errors.New("moderation: a preservation hold change needs a note")

// errHoldUnchanged ends a SetHold transaction whose case is already in the asked state (nothing is written).
var errHoldUnchanged = errors.New("moderation: hold unchanged")

// SetHold places (hold) or releases a case's preservation hold for an ADMIN (PermPreservationHold, re-read in the
// transaction), with a CASE_HOLD_PLACED or CASE_HOLD_RELEASED audit entry, then brings the expiries of the case's
// reports and their evidence in line: none while held; on release a resolved report expires Retention from now and a
// message evidence copy MessageEvidenceRetention from now (Retention once resolved). A case already in the asked state
// writes nothing but still re-applies the expiries, so a re-run repairs an interrupted one.
func (r *FirestoreRepo) SetHold(ctx context.Context, actor Actor, id string, hold bool, note string, now time.Time) (Case, error) {
	if note == "" {
		return Case{}, ErrHoldNote
	}
	action, reason := AuditHoldReleased, ""
	if hold {
		action, reason = AuditHoldPlaced, HoldManual
	}
	snap, err := r.caseRef(id).Get(ctx)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return Case{}, ErrCaseNotFound
		}
		return Case{}, fmt.Errorf("moderation: read case: %w", err)
	}
	var d caseDoc
	if err := snap.DataTo(&d); err != nil {
		return Case{}, fmt.Errorf("moderation: decode case: %w", err)
	}
	// The hold is a flag, not a decision on the case: the version read here is only the transaction's guard, and a
	// concurrent change makes it fail with ErrCaseVersion (retry).
	c, err := r.transitionCase(ctx, actor, id, d.Version, PermPreservationHold,
		func(c Case, _ Actor) (Case, error) {
			if c.Hold == hold {
				return c, errHoldUnchanged
			}
			c.Hold, c.HoldReason = hold, reason
			c.Version++
			return c, nil
		},
		func(before, after Case, a Actor) AuditEntry {
			prior, next := "NOT_HELD", "HELD"
			if !hold {
				prior, next = next, prior
			}
			return AuditEntry{Actor: a, Action: action, TargetType: after.TargetType, TargetID: after.TargetID, ReasonCode: reason,
				PriorState: prior, NewState: next, Note: note, At: now.UTC()}
		}, nil, nil)
	if err != nil && !errors.Is(err, errHoldUnchanged) {
		return c, err
	}
	if hold {
		return c, r.applyHold(ctx, id)
	}
	return c, r.releaseHold(ctx, id, now)
}

// applyHold removes the expiry of every report of the case and of their message evidence, a page at a time. Idempotent.
func (r *FirestoreRepo) applyHold(ctx context.Context, caseID string) error {
	return r.eachCaseReportPage(ctx, caseID, func(b store.Batch, reports []*firestore.DocumentSnapshot, children []*firestore.DocumentSnapshot) {
		for _, s := range reports {
			b.Update(s.Ref, []firestore.Update{{Path: "expireAt", Value: firestore.Delete}})
		}
		for _, c := range children {
			b.Update(c.Ref, []firestore.Update{{Path: "expireAt", Value: firestore.Delete}})
		}
	})
}

// releaseHold gives the case's reports and evidence their expiries back, counted from now. It stops if the case was
// held again meanwhile (a new CHILD_SAFETY report): the hold wins.
func (r *FirestoreRepo) releaseHold(ctx context.Context, caseID string, now time.Time) error {
	resolvedExp := now.Add(Retention).UTC()
	openEvidenceExp := now.Add(MessageEvidenceRetention).UTC()
	return r.eachCaseReportPage(ctx, caseID, func(b store.Batch, reports []*firestore.DocumentSnapshot, children []*firestore.DocumentSnapshot) {
		resolved := map[string]bool{}
		for _, s := range reports {
			if st, _ := s.DataAt("status"); st == string(StatusResolved) {
				resolved[s.Ref.ID] = true
				b.Update(s.Ref, []firestore.Update{{Path: "expireAt", Value: resolvedExp}})
			}
		}
		for _, c := range children {
			exp := openEvidenceExp
			if resolved[c.Ref.Parent.Parent.ID] {
				exp = resolvedExp
			}
			b.Update(c.Ref, []firestore.Update{{Path: "expireAt", Value: exp}})
		}
	}, func(c Case) bool { return !c.Hold })
}

// eachCaseReportPage runs fn over the case's reports in id order, holdPage per transaction, with the existing message
// evidence children of the page. Each transaction first re-reads the case and stops when it is gone or when want (if
// given) no longer holds.
func (r *FirestoreRepo) eachCaseReportPage(ctx context.Context, caseID string,
	fn func(b store.Batch, reports, children []*firestore.DocumentSnapshot), want ...func(Case) bool) error {
	after := ""
	for {
		var n int
		var last string
		stop := false
		_, err := store.RunTransaction(ctx, r.client, func(ctx context.Context, tx *firestore.Transaction) error {
			n, last, stop = 0, "", false
			cs, err := r.readCaseTx(tx, caseID)
			if err != nil {
				return err
			}
			if !cs.exists {
				stop = true
				return nil
			}
			for _, w := range want {
				if !w(cs.c) {
					stop = true
					return nil
				}
			}
			q := r.client.Collection(reportsCollection).Where("caseId", "==", caseID).OrderBy(firestore.DocumentID, firestore.Asc).Limit(holdPage)
			if after != "" {
				q = q.StartAfter(after)
			}
			reports, err := tx.Documents(q).GetAll()
			if err != nil {
				return fmt.Errorf("moderation: reports of held case: %w", err)
			}
			var children []*firestore.DocumentSnapshot
			if cs.c.TargetType.hasEvidenceChild() && len(reports) > 0 {
				refs := make([]*firestore.DocumentRef, len(reports))
				for i, s := range reports {
					refs[i] = r.evidenceRef(s.Ref.ID)
				}
				snaps, err := tx.GetAll(refs)
				if err != nil {
					return fmt.Errorf("moderation: evidence of held case: %w", err)
				}
				for _, s := range snaps {
					if s.Exists() {
						children = append(children, s)
					}
				}
			}
			b := store.NewFirestoreTxBatch(tx)
			fn(b, reports, children)
			n = len(reports)
			if n > 0 {
				last = reports[n-1].Ref.ID
			}
			return b.Err()
		})
		if err != nil {
			return err
		}
		if stop || n < holdPage {
			return nil
		}
		after = last
	}
}
