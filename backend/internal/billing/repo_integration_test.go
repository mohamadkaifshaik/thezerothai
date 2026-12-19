//go:build integration

package billing

import (
	"bytes"
	"context"
	"log/slog"
	"os"
	"strings"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
)

func TestFirestoreBindingReplayAndErasure(t *testing.T) {
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("requires isolated demo-dzeroth-local emulator")
	}
	ctx := context.Background()
	c, err := firestore.NewClient(ctx, "demo-dzeroth-local")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = c.Close() })
	b := testBinding()
	b.UID = "billing-" + strings.ReplaceAll(t.Name(), "/", "-")
	r := NewFirestoreBindings(c)
	if _, err := c.Collection("users").Doc(b.UID).Set(ctx, map[string]any{"status": "ACTIVE"}); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _, _, _ = r.Run(ctx, b.UID, nil); _, _ = c.Collection("users").Doc(b.UID).Delete(ctx) })
	got, err := r.EnsureBinding(ctx, b)
	if err != nil || got != b {
		t.Fatalf("create: %v", err)
	}
	got, err = r.EnsureBinding(ctx, b)
	if err != nil || got != b {
		t.Fatalf("replay: %v", err)
	}
	var exported strings.Builder
	_, first, err := r.BeginVerification(ctx, b.UID)
	if err != nil {
		t.Fatal(err)
	}
	_, second, err := r.BeginVerification(ctx, b.UID)
	if err != nil || second <= first {
		t.Fatalf("generation not advanced: %v", err)
	}
	snapshot := Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: time.Now().UTC()}
	if err := r.CommitVerification(ctx, b, first, snapshot); err == nil {
		t.Fatal("late provider response overwrote newer attempt")
	}
	if err := r.CommitVerification(ctx, b, second, snapshot); err != nil {
		t.Fatal(err)
	}
	if err := r.WriteSection(ctx, b.UID, &exported); err != nil {
		t.Fatal(err)
	}
	if strings.Contains(exported.String(), b.CustomerID) {
		t.Fatal("export leaked private binding")
	}
	if _, err := c.Collection("users").Doc(b.UID).Update(ctx, []firestore.Update{{Path: "status", Value: "DELETING"}}); err != nil {
		t.Fatal(err)
	}
	if _, err := r.EnsureBinding(ctx, b); err != ErrOwnership {
		t.Fatalf("deleting account: %v", err)
	}
	if _, done, err := r.Run(ctx, b.UID, nil); err != nil || !done {
		t.Fatalf("erase: %v", err)
	}
}

func readPlusFields(t *testing.T, ctx context.Context, c *firestore.Client, uid string) (until, verifiedAt time.Time, hasUntil bool) {
	t.Helper()
	snap, err := c.Collection("users").Doc(uid).Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	data := snap.Data()
	until, hasUntil = data["plusUntil"].(time.Time)
	verifiedAt, _ = data["plusVerifiedAt"].(time.Time)
	return until, verifiedAt, hasUntil
}

func TestCommitVerificationRecordsPlusUntil(t *testing.T) {
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("requires isolated demo-dzeroth-local emulator")
	}
	ctx := context.Background()
	c, err := firestore.NewClient(ctx, "demo-dzeroth-local")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = c.Close() })
	r := NewFirestoreBindings(c)
	setup := func(t *testing.T) Binding {
		b := testBinding()
		b.UID = "billing-" + strings.ReplaceAll(t.Name(), "/", "-")
		if _, err := c.Collection("users").Doc(b.UID).Set(ctx, map[string]any{"status": "ACTIVE"}); err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { _, _, _ = r.Run(ctx, b.UID, nil); _, _ = c.Collection("users").Doc(b.UID).Delete(ctx) })
		if _, err := r.EnsureBinding(ctx, b); err != nil {
			t.Fatal(err)
		}
		return b
	}
	commit := func(t *testing.T, b Binding, s Snapshot) {
		t.Helper()
		_, generation, err := r.BeginVerification(ctx, b.UID)
		if err != nil {
			t.Fatal(err)
		}
		if err := r.CommitVerification(ctx, b, generation, s); err != nil {
			t.Fatal(err)
		}
	}
	now := time.Now().UTC().Truncate(time.Microsecond)

	t.Run("committing a Plus snapshot sets plusUntil and plusVerifiedAt", func(t *testing.T) {
		b := setup(t)
		until := now.Add(30 * 24 * time.Hour)
		commit(t, b, Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: now, Grants: []Grant{{PlusEntitlement, until}}})
		got, verifiedAt, ok := readPlusFields(t, ctx, c, b.UID)
		if !ok || !got.Equal(until) || !verifiedAt.Equal(now) {
			t.Fatalf("plusUntil = %v (%v), plusVerifiedAt = %v; want %v, %v", got, ok, verifiedAt, until, now)
		}
	})

	t.Run("committing a snapshot without a paid grant deletes plusUntil", func(t *testing.T) {
		b := setup(t)
		commit(t, b, Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: now, Grants: []Grant{{PlusEntitlement, now.Add(time.Hour)}}})
		later := now.Add(time.Minute)
		commit(t, b, Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: later})
		_, verifiedAt, ok := readPlusFields(t, ctx, c, b.UID)
		if ok || !verifiedAt.Equal(later) {
			t.Fatalf("plusUntil present = %v, plusVerifiedAt = %v; want absent, %v", ok, verifiedAt, later)
		}
	})

	t.Run("an older verification never overwrites plusUntil", func(t *testing.T) {
		b := setup(t)
		t1, t2 := now.Add(-time.Minute), now
		until2 := t2.Add(30 * 24 * time.Hour)
		commit(t, b, Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: t2, Grants: []Grant{{PremiumEntitlement, until2}}})
		commit(t, b, Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: t1, Grants: []Grant{{PlusEntitlement, t1.Add(time.Hour)}}})
		got, verifiedAt, ok := readPlusFields(t, ctx, c, b.UID)
		if !ok || !got.Equal(until2) || !verifiedAt.Equal(t2) {
			t.Fatalf("plusUntil = %v (%v), plusVerifiedAt = %v; want %v, %v", got, ok, verifiedAt, until2, t2)
		}
		// An older verification without a paid grant must not clear it either.
		commit(t, b, Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: t1})
		if got, _, ok := readPlusFields(t, ctx, c, b.UID); !ok || !got.Equal(until2) {
			t.Fatalf("older free verification cleared plusUntil: %v (%v)", got, ok)
		}
	})
}

// The billing audit trail (Premium audit P1-2): one billing_access_changed line per committed tier change, none for a
// repeat or an older verification, and no billing identifiers in it.
func TestCommitVerificationLogsAccessChanges(t *testing.T) {
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("requires isolated demo-dzeroth-local emulator")
	}
	ctx := context.Background()
	c, err := firestore.NewClient(ctx, "demo-dzeroth-local")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = c.Close() })
	var buf bytes.Buffer
	r := NewFirestoreBindings(c).WithLogger(slog.New(slog.NewJSONHandler(&buf, nil)))
	b := testBinding()
	b.UID = "billing-" + strings.ReplaceAll(t.Name(), "/", "-")
	if _, err := c.Collection("users").Doc(b.UID).Set(ctx, map[string]any{"status": "ACTIVE"}); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _, _, _ = r.Run(ctx, b.UID, nil); _, _ = c.Collection("users").Doc(b.UID).Delete(ctx) })
	if _, err := r.EnsureBinding(ctx, b); err != nil {
		t.Fatal(err)
	}
	commit := func(s Snapshot) {
		t.Helper()
		_, generation, err := r.BeginVerification(ctx, b.UID)
		if err != nil {
			t.Fatal(err)
		}
		if err := r.CommitVerification(ctx, b, generation, s); err != nil {
			t.Fatal(err)
		}
	}
	now := time.Now().UTC().Truncate(time.Microsecond)
	snap := func(at time.Time, grants ...Grant) Snapshot {
		return Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: at, Grants: grants}
	}
	commit(snap(now))                                                                // free -> free: nothing
	commit(snap(now.Add(time.Second), Grant{PlusEntitlement, now.Add(time.Hour)}))   // free -> plus
	commit(snap(now.Add(2*time.Second), Grant{PlusEntitlement, now.Add(time.Hour)})) // plus -> plus: nothing
	commit(snap(now.Add(-time.Minute)))                                              // older: nothing
	commit(snap(now.Add(3 * time.Second)))                                           // plus -> free
	out := buf.String()
	if got := strings.Count(out, `"msg":"billing_access_changed"`); got != 2 {
		t.Fatalf("billing_access_changed lines = %d, want 2:\n%s", got, out)
	}
	if !strings.Contains(out, `"from":"free","to":"plus"`) || !strings.Contains(out, `"from":"plus","to":"free"`) {
		t.Fatalf("missing transitions:\n%s", out)
	}
	if strings.Contains(out, b.CustomerID) || strings.Contains(out, b.UID) {
		t.Fatalf("audit line leaks an identifier:\n%s", out)
	}
}

// Premium audit P2-1: LookupVerification returns the binding with the last committed snapshot in one read, a zero
// snapshot before any commit, and ErrNotFound once the binding is erased.
func TestLookupVerificationReturnsTheCommittedSnapshot(t *testing.T) {
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("requires isolated demo-dzeroth-local emulator")
	}
	ctx := context.Background()
	c, err := firestore.NewClient(ctx, "demo-dzeroth-local")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = c.Close() })
	r := NewFirestoreBindings(c)
	b := testBinding()
	b.UID = "billing-" + strings.ReplaceAll(t.Name(), "/", "-")
	if _, err := c.Collection("users").Doc(b.UID).Set(ctx, map[string]any{"status": "ACTIVE"}); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _, _ = c.Collection("users").Doc(b.UID).Delete(ctx) })
	if _, err := r.EnsureBinding(ctx, b); err != nil {
		t.Fatal(err)
	}
	got, s, err := r.LookupVerification(ctx, b.UID)
	if err != nil || got.CustomerID != b.CustomerID || !s.VerifiedAt.IsZero() {
		t.Fatalf("before commit: %v %v %v", got, s, err)
	}
	now := time.Now().UTC().Truncate(time.Microsecond)
	_, generation, err := r.BeginVerification(ctx, b.UID)
	if err != nil {
		t.Fatal(err)
	}
	want := Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: now, Grants: []Grant{{PlusEntitlement, now.Add(time.Hour)}}}
	if err := r.CommitVerification(ctx, b, generation, want); err != nil {
		t.Fatal(err)
	}
	got, s, err = r.LookupVerification(ctx, b.UID)
	if err != nil || !s.VerifiedAt.Equal(now) || len(s.Grants) != 1 || !Reusable(got, s, now.Add(time.Minute)) {
		t.Fatalf("after commit: %v %v %v", got, s, err)
	}
	if _, _, err := r.Run(ctx, b.UID, nil); err != nil {
		t.Fatal(err)
	}
	if _, _, err := r.LookupVerification(ctx, b.UID); err != ErrNotFound {
		t.Fatalf("after erasure: %v", err)
	}
}
