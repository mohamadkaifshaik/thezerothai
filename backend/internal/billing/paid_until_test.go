package billing

import (
	"testing"
	"time"
)

func paidUntilSnapshot(grants ...Grant) (Binding, Snapshot) {
	b := testBinding()
	now := b.CreatedAt.Add(time.Hour)
	return b, Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: now, Grants: grants}
}

func TestPaidUntilPicksLatestPaidGrant(t *testing.T) {
	b, s := paidUntilSnapshot()
	early, late := s.VerifiedAt.Add(time.Hour), s.VerifiedAt.Add(48*time.Hour)
	s.Grants = []Grant{{PremiumEntitlement, late}, {PlusEntitlement, early}}
	got, ok := PaidUntil(b, s)
	if !ok || !got.Equal(late) {
		t.Fatalf("PaidUntil = %v, %v; want %v, true", got, ok, late)
	}
	s.Grants = []Grant{{PlusEntitlement, early}, {ProEntitlement, late}}
	if got, ok = PaidUntil(b, s); !ok || !got.Equal(late) {
		t.Fatalf("PaidUntil = %v, %v; want %v, true", got, ok, late)
	}
}

func TestPaidUntilFalseForFree(t *testing.T) {
	b, s := paidUntilSnapshot()
	if got, ok := PaidUntil(b, s); ok || !got.IsZero() {
		t.Fatalf("PaidUntil = %v, %v; want zero, false", got, ok)
	}
	// An expired grant grants nothing, and neither does a mismatched snapshot.
	s.Grants = []Grant{{PlusEntitlement, s.VerifiedAt}}
	if _, ok := PaidUntil(b, s); ok {
		t.Fatal("expired grant counted as paid")
	}
	s.Grants = []Grant{{PlusEntitlement, s.VerifiedAt.Add(time.Hour)}}
	s.UID = "other"
	if _, ok := PaidUntil(b, s); ok {
		t.Fatal("mismatched snapshot counted as paid")
	}
}

func TestPaidUntilIgnoresUnknownEntitlement(t *testing.T) {
	b, s := paidUntilSnapshot()
	plus := s.VerifiedAt.Add(time.Hour)
	s.Grants = []Grant{{"premium", s.VerifiedAt.Add(72 * time.Hour)}, {PlusEntitlement, plus}}
	got, ok := PaidUntil(b, s)
	if !ok || !got.Equal(plus) {
		t.Fatalf("PaidUntil = %v, %v; want %v, true", got, ok, plus)
	}
	s.Grants = s.Grants[:1]
	if _, ok := PaidUntil(b, s); ok {
		t.Fatal("unknown entitlement counted as paid")
	}
}
