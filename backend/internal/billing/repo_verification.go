package billing

import (
	"context"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

// Verification metadata lives on the private binding so paired erasure also
// removes its access projection. These operations require no collection scans.
type verificationDocument struct {
	bindingDocument
	Generation int64    `firestore:"verificationGeneration"`
	Snapshot   Snapshot `firestore:"verifiedSnapshot"`
	// plusVerifiedAt is read from users/{uid}, not from the binding document;
	// it orders plusUntil writes so an older verification never wins.
	plusVerifiedAt time.Time
}

func (r *FirestoreBindings) readVerification(ctx context.Context, tx *firestore.Transaction, uid string) (verificationDocument, error) {
	var d verificationDocument
	u, err := tx.Get(r.client.Collection("users").Doc(uid))
	if err != nil {
		return d, ErrUnavailable
	}
	if !accountActive(u) {
		return d, ErrOwnership
	}
	d, err = r.readBinding(tx, uid)
	if err != nil {
		return d, err
	}
	if v, err := u.DataAt("plusVerifiedAt"); err == nil {
		if at, ok := v.(time.Time); ok {
			d.plusVerifiedAt = at
		}
	}
	return d, nil
}

// accountActive says whether a users/{uid} snapshot has status ACTIVE.
func accountActive(u *firestore.DocumentSnapshot) bool {
	state, err := u.DataAt("status")
	return err == nil && state == "ACTIVE"
}

// readBinding reads uid's private binding and checks that its reverse mapping points back at uid. It does not look
// at the account: readVerification gates on ACTIVE first, and stageWebhook also reads the binding of an account that
// is not ACTIVE, so a refund still clears its plusUntil.
func (r *FirestoreBindings) readBinding(tx *firestore.Transaction, uid string) (verificationDocument, error) {
	var d verificationDocument
	s, err := tx.Get(r.client.Collection("billingCustomers").Doc(uid))
	if status.Code(err) == codes.NotFound {
		return d, ErrNotFound
	}
	if err != nil {
		return d, ErrUnavailable
	}
	if s.DataTo(&d) != nil {
		return d, ErrUnavailable
	}
	b := Binding{d.UID, d.CustomerID, d.Environment, d.CreatedAt}
	if !validBinding(b) || b.UID != uid {
		return d, ErrOwnership
	}
	owner, err := tx.Get(r.client.Collection("billingCustomerOwners").Doc(bindingKey(b.Environment, b.CustomerID)))
	if err != nil {
		return d, ErrOwnership
	}
	v, err := owner.DataAt("uid")
	if err != nil || v != uid {
		return d, ErrOwnership
	}
	return d, nil
}

func (r *FirestoreBindings) LookupBinding(ctx context.Context, uid string) (Binding, error) {
	if r.client == nil || !validUID(uid) {
		return Binding{}, ErrInvalidInput
	}
	var b Binding
	err := r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		d, err := r.readVerification(ctx, tx, uid)
		if err != nil {
			return err
		}
		b = Binding{d.UID, d.CustomerID, d.Environment, d.CreatedAt}
		return nil
	})
	if err == ErrNotFound {
		return Binding{}, ErrNotFound
	}
	if err != nil {
		return Binding{}, ErrUnavailable
	}
	return b, nil
}

func (r *FirestoreBindings) BeginVerification(ctx context.Context, uid string) (Binding, int64, error) {
	if r.client == nil || !validUID(uid) {
		return Binding{}, 0, ErrInvalidInput
	}
	var b Binding
	var generation int64
	err := r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		d, err := r.readVerification(ctx, tx, uid)
		if err != nil {
			return err
		}
		if d.Generation < 0 || d.Generation == 1<<63-1 {
			return ErrUnavailable
		}
		generation = d.Generation + 1
		b = Binding{d.UID, d.CustomerID, d.Environment, d.CreatedAt}
		return tx.Update(r.client.Collection("billingCustomers").Doc(uid), []firestore.Update{{Path: "verificationGeneration", Value: generation}})
	})
	if err != nil {
		return Binding{}, 0, ErrUnavailable
	}
	return b, generation, nil
}

func (r *FirestoreBindings) CommitVerification(ctx context.Context, b Binding, generation int64, s Snapshot) error {
	if r.client == nil || !validBinding(b) || generation <= 0 {
		return ErrInvalidInput
	}
	// Policy validation belongs here as well as in Reconciler: storage must not
	// become an alternate path for a mismatched identity or environment.
	if _, err := EffectiveTier(b, s, s.VerifiedAt); err != nil {
		return err
	}
	err := r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		d, err := r.readVerification(ctx, tx, b.UID)
		if err != nil {
			return err
		}
		if d.Generation != generation || d.CustomerID != b.CustomerID || d.Environment != b.Environment || !d.CreatedAt.Equal(b.CreatedAt) {
			return ErrOwnership
		}
		if err := tx.Update(r.client.Collection("billingCustomers").Doc(b.UID), []firestore.Update{{Path: "verifiedSnapshot", Value: s}}); err != nil {
			return err
		}
		if d.plusVerifiedAt.After(s.VerifiedAt) {
			return nil
		}
		// readVerification read users/{uid} in this transaction and requires it
		// to exist, so Update (never Set) cannot create a deleted account's doc.
		var until any = firestore.Delete
		if t, ok := PaidUntil(b, s); ok {
			until = t
		}
		return tx.Update(r.client.Collection("users").Doc(b.UID), []firestore.Update{
			{Path: "plusUntil", Value: until},
			{Path: "plusVerifiedAt", Value: s.VerifiedAt},
		})
	})
	if err != nil {
		return ErrUnavailable
	}
	return nil
}
