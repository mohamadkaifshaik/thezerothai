// audit.go is the append-only moderation audit log: moderationAudit/{entryId}.
//
// Every report state change (resolve, reopen), every staff role change and every enforcement command writes one
// entry. Entries are written with Create (never Set or Update) and no code path updates or deletes one; they carry no
// expireAt, so no TTL policy removes them. An entry written inside a state change's transaction commits or fails with
// it, so the log cannot miss or invent a transition. A standalone entry (AppendAudit) with an idempotency key has a
// derived id, so a retried command writes it once.
//
// Privacy: an entry names the staff actor, never a reporter (ActorReporter carries no uid), so the account-deletion
// cascade has nothing to erase here. Clients never read this collection (firestore.rules deny all; no RPC returns it).
//
// Queries (every one has a Limit):
//
//	by target  targetKey == K ORDER BY at DESC, __name__ DESC LIMIT n   -> (targetKey ASC, at DESC) index
package moderation

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"strings"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const auditCollection = "moderationAudit"

// AuditAction names what an audit entry records.
type AuditAction string

const (
	AuditReportResolved AuditAction = "REPORT_RESOLVED"
	AuditReportReopened AuditAction = "REPORT_REOPENED"
	AuditStaffGranted   AuditAction = "STAFF_ROLE_GRANTED"
	AuditStaffRevoked   AuditAction = "STAFF_ROLE_REVOKED"
	// AuditEnforcement is an operator enforcement command (takedown, suspend, hide, restore...); Command says which.
	AuditEnforcement AuditAction = "ENFORCEMENT"
)

// AuditTargetStaff is the TargetType of a staff role entry (the target is the staff member's uid).
const AuditTargetStaff TargetType = "STAFF"

// AuditOutcome of a standalone enforcement entry.
const (
	AuditOutcomeOK     = "OK"
	AuditOutcomeFailed = "FAILED"
)

// MaxAuditListLimit bounds one ListAudit page.
const MaxAuditListLimit = 50

// maxAuditNoteRunes bounds the free text kept in an entry (the resolution note, the command line's note).
const maxAuditNoteRunes = 500

// AuditEntry is one moderationAudit document.
type AuditEntry struct {
	ID         string
	Actor      Actor
	Action     AuditAction
	TargetType TargetType
	TargetID   string
	// ReportID is set when the entry is about a report (or an enforcement that resolved one).
	ReportID string
	// Command is the operator command of an AuditEnforcement entry ("takedown-post", "beacon hide"...).
	Command string
	// ReasonCode is the resolution, the role, or the enforcement's reason; PriorState and NewState are the state names
	// before and after ("OPEN", "RESOLVED:TAKEDOWN", "PLATFORM_MODERATOR", "" for none).
	ReasonCode string
	PriorState string
	NewState   string
	Note       string
	// Outcome is AuditOutcomeOK or AuditOutcomeFailed for enforcement entries, "" for state changes (which only exist
	// when they committed).
	Outcome        string
	At             time.Time
	IdempotencyKey string
}

type auditDoc struct {
	ActorUID       string    `firestore:"actorUid"`
	ActorRole      string    `firestore:"actorRole"`
	ActorKind      string    `firestore:"actorKind"`
	Action         string    `firestore:"action"`
	TargetType     string    `firestore:"targetType"`
	TargetID       string    `firestore:"targetId"`
	TargetKey      string    `firestore:"targetKey"`
	ReportID       string    `firestore:"reportId,omitempty"`
	Command        string    `firestore:"command,omitempty"`
	ReasonCode     string    `firestore:"reasonCode,omitempty"`
	PriorState     string    `firestore:"priorState"`
	NewState       string    `firestore:"newState"`
	Note           string    `firestore:"note,omitempty"`
	Outcome        string    `firestore:"outcome,omitempty"`
	At             time.Time `firestore:"at"`
	IdempotencyKey string    `firestore:"idempotencyKey,omitempty"`
}

// AuditTargetKey is the one indexed key of a target: "<TYPE>:<id>".
func AuditTargetKey(t TargetType, id string) string { return string(t) + ":" + id }

func toAuditDoc(e AuditEntry) auditDoc {
	return auditDoc{
		ActorUID: e.Actor.UID, ActorRole: string(e.Actor.Role), ActorKind: string(e.Actor.Kind), Action: string(e.Action),
		TargetType: string(e.TargetType), TargetID: e.TargetID, TargetKey: AuditTargetKey(e.TargetType, e.TargetID),
		ReportID: e.ReportID, Command: e.Command, ReasonCode: e.ReasonCode, PriorState: e.PriorState, NewState: e.NewState,
		Note: truncateRunes(e.Note, maxAuditNoteRunes), Outcome: e.Outcome, At: e.At.UTC(), IdempotencyKey: e.IdempotencyKey,
	}
}

func (d auditDoc) toEntry(id string) AuditEntry {
	return AuditEntry{
		ID: id, Actor: Actor{UID: d.ActorUID, Role: StaffRole(d.ActorRole), Kind: ActorKind(d.ActorKind)}, Action: AuditAction(d.Action),
		TargetType: TargetType(d.TargetType), TargetID: d.TargetID, ReportID: d.ReportID, Command: d.Command, ReasonCode: d.ReasonCode,
		PriorState: d.PriorState, NewState: d.NewState, Note: d.Note, Outcome: d.Outcome, At: d.At, IdempotencyKey: d.IdempotencyKey,
	}
}

func truncateRunes(s string, n int) string {
	r := []rune(s)
	if len(r) <= n {
		return s
	}
	return string(r[:n])
}

// validateAuditEntry rejects an entry that would be unattributable or unfindable.
func validateAuditEntry(e AuditEntry) error {
	switch e.Actor.Kind {
	case ActorStaff:
		if e.Actor.UID == "" || !e.Actor.Role.Valid() {
			return errors.New("moderation: audit entry: staff actor needs a uid and a role")
		}
	case ActorReporter, ActorSystem, ActorSubject:
		if e.Actor.UID != "" {
			return errors.New("moderation: audit entry: only a staff actor carries a uid")
		}
	default:
		return errors.New("moderation: audit entry: unknown actor kind")
	}
	if e.Action == "" || e.TargetType == "" || e.TargetID == "" || e.At.IsZero() {
		return errors.New("moderation: audit entry: action, target and time are required")
	}
	return nil
}

// auditIDFor derives the entry id of an idempotency key, so a retried AppendAudit writes the entry once.
func auditIDFor(key string) string {
	sum := sha256.Sum256([]byte("moderation-audit|" + key))
	return hex.EncodeToString(sum[:])[:32]
}

func (r *FirestoreRepo) auditCol() *firestore.CollectionRef {
	return r.client.Collection(auditCollection)
}

// writeAudit adds entry e to b (a transaction's batch) with Create. The id is random: the transaction writes the
// entry only on the attempt that commits.
func (r *FirestoreRepo) writeAudit(b store.Batch, e AuditEntry) error {
	if err := validateAuditEntry(e); err != nil {
		return err
	}
	b.Create(r.auditCol().NewDoc(), toAuditDoc(e))
	return nil
}

// AuditLog is the audit seam opsctl and the admin service use.
type AuditLog interface {
	// AppendAudit writes one standalone entry. With an IdempotencyKey the id is derived from it and a repeat is a
	// no-op (the first entry stands, nothing is overwritten).
	AppendAudit(ctx context.Context, e AuditEntry) (AuditEntry, error)
	// ListAudit returns the entries about one target, newest first, at most limit (clamped to 1..MaxAuditListLimit).
	ListAudit(ctx context.Context, t TargetType, targetID string, limit int) ([]AuditEntry, error)
}

var _ AuditLog = (*FirestoreRepo)(nil)

// AppendAudit implements AuditLog.
func (r *FirestoreRepo) AppendAudit(ctx context.Context, e AuditEntry) (AuditEntry, error) {
	if err := validateAuditEntry(e); err != nil {
		return AuditEntry{}, err
	}
	ref := r.auditCol().NewDoc()
	if e.IdempotencyKey != "" {
		ref = r.auditCol().Doc(auditIDFor(e.IdempotencyKey))
	}
	if _, err := ref.Create(ctx, toAuditDoc(e)); err != nil {
		if status.Code(err) == codes.AlreadyExists && e.IdempotencyKey != "" {
			s, gerr := ref.Get(ctx)
			if gerr != nil {
				return AuditEntry{}, fmt.Errorf("moderation: read replayed audit entry: %w", gerr)
			}
			var d auditDoc
			if err := s.DataTo(&d); err != nil {
				return AuditEntry{}, fmt.Errorf("moderation: decode audit entry: %w", err)
			}
			return d.toEntry(ref.ID), nil
		}
		return AuditEntry{}, fmt.Errorf("moderation: append audit entry: %w", err)
	}
	e.ID = ref.ID
	return e, nil
}

// ListAudit implements AuditLog.
func (r *FirestoreRepo) ListAudit(ctx context.Context, t TargetType, targetID string, limit int) ([]AuditEntry, error) {
	if t == "" || strings.TrimSpace(targetID) == "" {
		return nil, errors.New("moderation: list audit: target is required")
	}
	limit = limits.Clamp(limit, MaxAuditListLimit, MaxAuditListLimit)
	docs, err := r.auditCol().Where("targetKey", "==", AuditTargetKey(t, targetID)).
		OrderBy("at", firestore.Desc).OrderBy(firestore.DocumentID, firestore.Desc).Limit(limit).Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("moderation: list audit: %w", err)
	}
	out := make([]AuditEntry, 0, len(docs))
	for _, s := range docs {
		var d auditDoc
		if err := s.DataTo(&d); err != nil {
			return nil, fmt.Errorf("moderation: decode audit entry %s: %w", s.Ref.ID, err)
		}
		out = append(out, d.toEntry(s.Ref.ID))
	}
	return out, nil
}

// reportState is the audit name of a report's state: "OPEN" or "RESOLVED:<resolution>".
func reportState(st Status, res Resolution) string {
	if st == StatusResolved {
		return string(StatusResolved) + ":" + string(res)
	}
	return string(st)
}

// deletedAccount replaces a deleted account's uid in the audit log.
const deletedAccount = "deleted"

// purgeStaffAndAudit is the account-deletion part of the audit model (run by PurgeReporter once the account's reports
// are anonymised). It deletes staffRoles/{uid}, purges the account from moderation cases (purgeCases), from
// enforcements (purgeEnforcements) and from reporter scores and challenges (purgeReviewData), and in every audit entry that names the account (as the staff actor, or as an
// ACCOUNT or STAFF target) replaces the uid with "deleted". That is the only update any code path makes to an audit
// entry: the action, states, reason, note and time stay, so the decision record survives without the identity. One
// page per kind per call; updated entries leave the queries, so the step converges and is self-resuming.
func (r *FirestoreRepo) purgeStaffAndAudit(ctx context.Context, uid string, cp Checkpoint) (Checkpoint, bool, error) {
	if _, err := r.client.Collection(staffCollection).Doc(uid).Delete(ctx); err != nil && status.Code(err) != codes.NotFound {
		return cp, false, fmt.Errorf("moderation: purge staff role: %w", err)
	}
	col := r.auditCol()
	queries := []firestore.Query{
		col.Where("actorUid", "==", uid).Limit(opsPage),
		col.Where("targetKey", "in", []string{AuditTargetKey(TargetAccount, uid), AuditTargetKey(AuditTargetStaff, uid)}).Limit(opsPage),
	}
	done := true
	for i, q := range queries {
		docs, err := q.Documents(ctx).GetAll()
		if err != nil {
			return cp, false, fmt.Errorf("moderation: purge audit: query: %w", err)
		}
		if len(docs) == 0 {
			continue
		}
		b := store.NewFirestoreBatch(r.client)
		for _, s := range docs {
			if i == 0 {
				b.Update(s.Ref, []firestore.Update{{Path: "actorUid", Value: deletedAccount}})
				continue
			}
			t, _ := s.DataAt("targetType")
			tt, _ := t.(string)
			b.Update(s.Ref, []firestore.Update{{Path: "targetId", Value: deletedAccount}, {Path: "targetKey", Value: AuditTargetKey(TargetType(tt), deletedAccount)}})
		}
		if err := b.Commit(ctx); err != nil {
			return cp, false, fmt.Errorf("moderation: purge audit: %w", err)
		}
		if len(docs) == opsPage {
			done = false
		}
	}
	_, casesDone, err := r.purgeCases(ctx, uid)
	if err != nil {
		return cp, false, err
	}
	enfDone, err := r.purgeEnforcements(ctx, uid)
	if err != nil {
		return cp, false, err
	}
	reviewDone, err := r.purgeReviewData(ctx, uid)
	if err != nil {
		return cp, false, err
	}
	return cp, done && casesDone && enfDone && reviewDone, nil
}
