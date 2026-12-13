// staff_firestore.go stores staff roles: staffRoles/{uid} = {role, grantedBy, grantedAt}. Every change is one
// transaction that also writes its moderationAudit entry.
//
// Queries (every one has a Limit):
//
//	admins   role == "ADMIN" LIMIT 1    -> single-field index (bootstrap check)
//	list     ORDER BY __name__ LIMIT n  -> automatic
package moderation

import (
	"context"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const staffCollection = "staffRoles"

// MaxStaffList bounds StaffStore.ListStaff.
const MaxStaffList = 200

// StaffMember is one staffRoles document.
type StaffMember struct {
	UID       string
	Role      StaffRole
	GrantedBy string
	GrantedAt time.Time
}

type staffDoc struct {
	Role      string    `firestore:"role"`
	GrantedBy string    `firestore:"grantedBy"`
	GrantedAt time.Time `firestore:"grantedAt"`
}

// StaffStore is the server-side source of staff roles.
type StaffStore interface {
	// StaffRole returns uid's role, RoleNone when uid is not staff (or the stored role is unknown).
	StaffRole(ctx context.Context, uid string) (StaffRole, error)
	// GrantStaff gives target role. The actor must hold PermManageStaff (checked again here). Granting the role the
	// target already holds writes nothing and returns changed=false. An admin cannot change their own role.
	GrantStaff(ctx context.Context, actor Actor, target string, role StaffRole, note string, now time.Time) (changed bool, err error)
	// RevokeStaff removes target's role (no-op when not staff). Same authorization and self rule as GrantStaff.
	RevokeStaff(ctx context.Context, actor Actor, target string, note string, now time.Time) (changed bool, err error)
	// BootstrapAdmin makes target the first ADMIN. Allowed only while no ADMIN exists (ErrBootstrapClosed); the audit
	// entry's actor is the system.
	BootstrapAdmin(ctx context.Context, target string, now time.Time) error
	// ListStaff returns every staff member, uid order, at most MaxStaffList.
	ListStaff(ctx context.Context) ([]StaffMember, error)
}

var _ StaffStore = (*FirestoreRepo)(nil)

func (r *FirestoreRepo) staffRef(uid string) *firestore.DocumentRef {
	return r.client.Collection(staffCollection).Doc(uid)
}

// StaffRole implements StaffStore.
func (r *FirestoreRepo) StaffRole(ctx context.Context, uid string) (StaffRole, error) {
	if !identity.ValidUserID(uid) {
		return RoleNone, nil
	}
	s, err := r.staffRef(uid).Get(ctx)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return RoleNone, nil
		}
		return RoleNone, fmt.Errorf("moderation: read staff role: %w", err)
	}
	var d staffDoc
	if err := s.DataTo(&d); err != nil {
		return RoleNone, fmt.Errorf("moderation: decode staff role: %w", err)
	}
	if role := StaffRole(d.Role); role.Valid() {
		return role, nil
	}
	return RoleNone, nil
}

// readStaffTx reads target's current role inside tx (RoleNone when absent).
func (r *FirestoreRepo) readStaffTx(tx *firestore.Transaction, uid string) (StaffRole, error) {
	s, err := tx.Get(r.staffRef(uid))
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return RoleNone, nil
		}
		return RoleNone, fmt.Errorf("moderation: read staff role: %w", err)
	}
	var d staffDoc
	if err := s.DataTo(&d); err != nil {
		return RoleNone, fmt.Errorf("moderation: decode staff role: %w", err)
	}
	return StaffRole(d.Role), nil
}

// changeStaff is GrantStaff (role valid) and RevokeStaff (role RoleNone).
func (r *FirestoreRepo) changeStaff(ctx context.Context, actor Actor, target string, role StaffRole, note string, now time.Time) (bool, error) {
	if !identity.ValidUserID(target) {
		return false, fmt.Errorf("moderation: invalid staff uid")
	}
	if actor.UID == target {
		return false, ErrSelfRevoke
	}
	changed := false
	_, err := store.RunTransaction(ctx, r.client, func(ctx context.Context, tx *firestore.Transaction) error {
		changed = false
		// The actor's role is re-read inside the transaction: a revoked admin cannot finish a grant that started earlier.
		actorRole, err := r.readStaffTx(tx, actor.UID)
		if err != nil {
			return err
		}
		if err := Authorize(Actor{UID: actor.UID, Role: actorRole, Kind: ActorStaff}, PermManageStaff); err != nil {
			return err
		}
		prior, err := r.readStaffTx(tx, target)
		if err != nil {
			return err
		}
		if prior == role {
			return nil
		}
		b := store.NewFirestoreTxBatch(tx)
		action := AuditStaffGranted
		if role == RoleNone {
			action = AuditStaffRevoked
			b.Delete(r.staffRef(target))
		} else {
			b.Set(r.staffRef(target), staffDoc{Role: string(role), GrantedBy: actor.UID, GrantedAt: now.UTC()})
		}
		if err := r.writeAudit(b, AuditEntry{
			Actor: Actor{UID: actor.UID, Role: actorRole, Kind: ActorStaff}, Action: action, TargetType: AuditTargetStaff, TargetID: target,
			ReasonCode: string(role), PriorState: string(prior), NewState: string(role), Note: note, At: now,
		}); err != nil {
			return err
		}
		changed = true
		return b.Err()
	})
	return changed, err
}

// GrantStaff implements StaffStore.
func (r *FirestoreRepo) GrantStaff(ctx context.Context, actor Actor, target string, role StaffRole, note string, now time.Time) (bool, error) {
	if !role.Valid() {
		return false, fmt.Errorf("moderation: invalid staff role %q", role)
	}
	return r.changeStaff(ctx, actor, target, role, note, now)
}

// RevokeStaff implements StaffStore.
func (r *FirestoreRepo) RevokeStaff(ctx context.Context, actor Actor, target string, note string, now time.Time) (bool, error) {
	return r.changeStaff(ctx, actor, target, RoleNone, note, now)
}

// BootstrapAdmin implements StaffStore.
func (r *FirestoreRepo) BootstrapAdmin(ctx context.Context, target string, now time.Time) error {
	if !identity.ValidUserID(target) {
		return fmt.Errorf("moderation: invalid staff uid")
	}
	_, err := store.RunTransaction(ctx, r.client, func(ctx context.Context, tx *firestore.Transaction) error {
		admins, err := tx.Documents(r.client.Collection(staffCollection).Where("role", "==", string(RoleAdmin)).Limit(1)).GetAll()
		if err != nil {
			return fmt.Errorf("moderation: look for an admin: %w", err)
		}
		if len(admins) > 0 {
			return ErrBootstrapClosed
		}
		prior, err := r.readStaffTx(tx, target)
		if err != nil {
			return err
		}
		b := store.NewFirestoreTxBatch(tx)
		b.Set(r.staffRef(target), staffDoc{Role: string(RoleAdmin), GrantedBy: "", GrantedAt: now.UTC()})
		if err := r.writeAudit(b, AuditEntry{
			Actor: Actor{Kind: ActorSystem}, Action: AuditStaffGranted, TargetType: AuditTargetStaff, TargetID: target,
			ReasonCode: string(RoleAdmin), PriorState: string(prior), NewState: string(RoleAdmin), Note: "bootstrap", At: now,
		}); err != nil {
			return err
		}
		return b.Err()
	})
	return err
}

// ListStaff implements StaffStore.
func (r *FirestoreRepo) ListStaff(ctx context.Context) ([]StaffMember, error) {
	docs, err := r.client.Collection(staffCollection).OrderBy(firestore.DocumentID, firestore.Asc).Limit(MaxStaffList).Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("moderation: list staff: %w", err)
	}
	out := make([]StaffMember, 0, len(docs))
	for _, s := range docs {
		var d staffDoc
		if err := s.DataTo(&d); err != nil {
			return nil, fmt.Errorf("moderation: decode staff %s: %w", s.Ref.ID, err)
		}
		out = append(out, StaffMember{UID: s.Ref.ID, Role: StaffRole(d.Role), GrantedBy: d.GrantedBy, GrantedAt: d.GrantedAt})
	}
	return out, nil
}
