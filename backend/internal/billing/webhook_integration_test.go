//go:build integration

package billing

import (
	"cloud.google.com/go/firestore"
	"context"
	"errors"
	"fmt"
	"os"
	"reflect"
	"strings"
	"testing"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

func TestWebhookDurabilityFencingRecoveryAndErasure(t *testing.T) {
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("requires isolated demo-dzeroth-local emulator")
	}
	ctx := context.Background()
	client, err := firestore.NewClient(ctx, "demo-dzeroth-local")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = client.Close() })
	store := NewFirestoreBindings(client)
	b := testBinding()
	b.UID = "billing-webhook-recovery"
	if _, err = client.Collection("users").Doc(b.UID).Set(ctx, map[string]any{"status": "ACTIVE"}); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _, _, _ = store.Run(ctx, b.UID, nil); _, _ = client.Collection("users").Doc(b.UID).Delete(ctx) })
	if _, err = store.EnsureBinding(ctx, b); err != nil {
		t.Fatal(err)
	}
	_, generation, err := store.BeginVerification(ctx, b.UID)
	if err != nil {
		t.Fatal(err)
	}
	event := InboxEvent{ID: "event-1", CustomerID: b.CustomerID, Environment: b.Environment, BodyHash: strings.Repeat("a", 64)}
	if _, err = store.stageWebhook(ctx, event, b.CustomerID); err != nil {
		t.Fatal(err)
	}
	snapshot := Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: time.Now().UTC(), Grants: []Grant{{Entitlement: ProEntitlement, AccessUntil: time.Now().Add(time.Hour)}}}
	if err = store.CommitVerification(ctx, b, generation, snapshot); err == nil {
		t.Fatal("webhook did not fence old response")
	}
	var duringReadback func()
	fail := true
	calls := 0
	provider := providerFunc(func(context.Context, Binding) (Snapshot, error) {
		calls++
		if duringReadback != nil {
			hook := duringReadback
			duringReadback = nil
			hook()
		}
		if fail {
			return Snapshot{}, ErrUnavailable
		}
		snapshot.VerifiedAt = time.Now().UTC()
		return snapshot, nil
	})
	reconciler, _ := NewReconciler(store, provider, nil)
	processor, _ := NewWebhookProcessor(store, reconciler)
	if err = processor.AcceptEvent(ctx, event); err == nil {
		t.Fatal("provider outage acknowledged")
	}
	fail = false
	if err = processor.Refresh(ctx); err != nil {
		t.Fatal(err)
	}
	previous := calls
	if err = processor.AcceptEvent(ctx, event); err != nil || calls != previous {
		t.Fatal("completed duplicate reprocessed")
	}
	// A revocation is read back from provider state, irrespective of event type
	// or ordering; signed event bodies never directly supply access grants.
	snapshot.Grants = nil
	event.ID = "revocation"
	if err = processor.AcceptEvent(ctx, event); err != nil {
		t.Fatal(err)
	}
	revoked, _ := client.Collection("billingCustomers").Doc(b.UID).Get(ctx)
	var rev verificationDocument
	if revoked.DataTo(&rev) != nil {
		t.Fatal("revocation snapshot missing")
	}
	if tier, err := EffectiveTier(b, rev.Snapshot, time.Now()); err != nil || tier != TierFree {
		t.Fatal("revocation retained paid access")
	}
	event.ID = "racing-verification"
	duringReadback = func() {
		next := event
		next.ID = "newer-event"
		if _, err := store.stageWebhook(ctx, next, b.CustomerID); err != nil {
			t.Fatal(err)
		}
	}
	if err = processor.AcceptEvent(ctx, event); err == nil {
		t.Fatal("late readback overwrote newer webhook")
	}
	if err = processor.Refresh(ctx); err != nil {
		t.Fatal(err)
	}
	conflict := event
	conflict.BodyHash = strings.Repeat("b", 64)
	if err = processor.AcceptEvent(ctx, conflict); !errors.Is(err, ErrInvalidInput) {
		t.Fatalf("event ID conflict = %v, want ErrInvalidInput", err)
	}
	for i := 0; i < webhookReceiptLimit+2; i++ {
		event.ID = fmt.Sprint(i)
		if _, err = store.stageWebhook(ctx, event, b.CustomerID); err != nil {
			t.Fatal(err)
		}
	}
	doc, err := client.Collection("billingCustomers").Doc(b.UID).Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	var work webhookDocument
	if doc.DataTo(&work) != nil || len(work.Receipts) != webhookReceiptLimit || !work.Pending {
		t.Fatal("unbounded receipts or lost work")
	}
	if _, _, err = store.Run(ctx, b.UID, nil); err != nil {
		t.Fatal(err)
	}
	if err = processor.AcceptEvent(ctx, event); err != nil {
		t.Fatal("deleted identity was recreated or retried")
	}
	if _, err = store.LookupBinding(ctx, b.UID); err != ErrNotFound {
		t.Fatal("deleted binding recreated")
	}
}

func TestWebhookIntakeClearsPlusUntil(t *testing.T) {
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("requires isolated demo-dzeroth-local emulator")
	}
	ctx := context.Background()
	client, err := firestore.NewClient(ctx, "demo-dzeroth-local")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = client.Close() })
	store := NewFirestoreBindings(client)
	// setup binds a Plus subscriber whose plusUntil is recorded.
	setup := func(t *testing.T) (Binding, InboxEvent) {
		b := testBinding()
		b.UID = "billing-" + strings.ReplaceAll(t.Name(), "/", "-")
		if _, err := client.Collection("users").Doc(b.UID).Set(ctx, map[string]any{"status": "ACTIVE"}); err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { _, _, _ = store.Run(ctx, b.UID, nil); _, _ = client.Collection("users").Doc(b.UID).Delete(ctx) })
		if _, err := store.EnsureBinding(ctx, b); err != nil {
			t.Fatal(err)
		}
		_, generation, err := store.BeginVerification(ctx, b.UID)
		if err != nil {
			t.Fatal(err)
		}
		now := time.Now().UTC()
		paid := Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: now, Grants: []Grant{{PlusEntitlement, now.Add(time.Hour)}}}
		if err := store.CommitVerification(ctx, b, generation, paid); err != nil {
			t.Fatal(err)
		}
		if !hasPlusUntil(t, ctx, client, b.UID) {
			t.Fatal("setup: plusUntil not recorded")
		}
		return b, InboxEvent{ID: "event-" + b.UID, CustomerID: b.CustomerID, Environment: b.Environment, BodyHash: strings.Repeat("a", 64)}
	}

	t.Run("webhook intake clears plusUntil", func(t *testing.T) {
		b, event := setup(t)
		uid, err := store.stageWebhook(ctx, event, b.CustomerID)
		if err != nil || uid != b.UID {
			t.Fatalf("stage: %q, %v", uid, err)
		}
		if hasPlusUntil(t, ctx, client, b.UID) {
			t.Fatal("plusUntil survived webhook intake")
		}
	})

	t.Run("webhook intake clears plusUntil even if processing fails", func(t *testing.T) {
		b, event := setup(t)
		provider := providerFunc(func(context.Context, Binding) (Snapshot, error) { return Snapshot{}, ErrUnavailable })
		reconciler, _ := NewReconciler(store, provider, nil)
		processor, _ := NewWebhookProcessor(store, reconciler)
		if err := processor.AcceptEvent(ctx, event); err == nil {
			t.Fatal("provider outage acknowledged")
		}
		if hasPlusUntil(t, ctx, client, b.UID) {
			t.Fatal("plusUntil survived a failed webhook")
		}
	})

	t.Run("a refund for a suspended account clears plusUntil", func(t *testing.T) {
		b, event := setup(t)
		users := client.Collection("users").Doc(b.UID)
		if _, err := users.Update(ctx, []firestore.Update{{Path: "status", Value: "SUSPENDED"}, {Path: "sentinel", Value: "kept"}}); err != nil {
			t.Fatal(err)
		}
		before := docData(t, ctx, users)
		binding := readWebhookDocument(t, ctx, client, b.UID)
		calls := 0
		provider := providerFunc(func(context.Context, Binding) (Snapshot, error) { calls++; return Snapshot{}, ErrUnavailable })
		reconciler, _ := NewReconciler(store, provider, nil)
		processor, _ := NewWebhookProcessor(store, reconciler)
		if err := processor.AcceptEvent(ctx, event); err != nil {
			t.Fatalf("a suspended account's event was not consumed: %v", err)
		}
		after := docData(t, ctx, users)
		if _, ok := after["plusUntil"]; ok {
			t.Fatal("plusUntil survived a refund while suspended")
		}
		delete(before, "plusUntil")
		if !reflect.DeepEqual(before, after) {
			t.Fatalf("users doc changed beyond plusUntil: before %v, after %v", before, after)
		}
		if calls != 0 {
			t.Fatalf("a suspended account was read back from the provider %d times", calls)
		}
		staged := readWebhookDocument(t, ctx, client, b.UID)
		if staged.Generation != binding.Generation+1 || staged.Pending || staged.Version != binding.Version+1 || len(staged.Receipts) != len(binding.Receipts)+1 {
			t.Fatalf("staging = generation %d, pending %v, version %d, %d receipts; want %d, false, %d, %d",
				staged.Generation, staged.Pending, staged.Version, len(staged.Receipts), binding.Generation+1, binding.Version+1, len(binding.Receipts)+1)
		}
		if raw := docData(t, ctx, client.Collection("billingCustomers").Doc(b.UID)); raw["verifiedSnapshot"] != nil {
			t.Fatal("verifiedSnapshot survived a refund while suspended")
		}
	})

	t.Run("an event for a missing users doc is consumed without a write", func(t *testing.T) {
		b, event := setup(t)
		users := client.Collection("users").Doc(b.UID)
		if _, err := users.Delete(ctx); err != nil {
			t.Fatal(err)
		}
		binding := readWebhookDocument(t, ctx, client, b.UID)
		provider := providerFunc(func(context.Context, Binding) (Snapshot, error) { return Snapshot{}, ErrUnavailable })
		reconciler, _ := NewReconciler(store, provider, nil)
		processor, _ := NewWebhookProcessor(store, reconciler)
		if err := processor.AcceptEvent(ctx, event); err != nil {
			t.Fatalf("an event for a deleted account errored the webhook: %v", err)
		}
		if _, err := users.Get(ctx); status.Code(err) != codes.NotFound {
			t.Fatalf("users doc after intake: %v; want NotFound", err)
		}
		if staged := readWebhookDocument(t, ctx, client, b.UID); !reflect.DeepEqual(staged, binding) {
			t.Fatalf("binding changed: before %+v, after %+v", binding, staged)
		}
	})
}

// TestWebhookMismatchWritesNothingToUsers guards the binding checks: an event whose customer does not resolve to the
// account's own binding never touches users/{uid}, whether the account is ACTIVE or not.
func TestWebhookMismatchWritesNothingToUsers(t *testing.T) {
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("requires isolated demo-dzeroth-local emulator")
	}
	ctx := context.Background()
	client, err := firestore.NewClient(ctx, "demo-dzeroth-local")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = client.Close() })
	store := NewFirestoreBindings(client)
	// other is a second well-formed customer id: the first character differs, so strict decoding still accepts it.
	const other = "dzb_BAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
	owners := client.Collection("billingCustomerOwners")

	for _, tc := range []struct {
		name, status string
		// tamper makes the event's customer resolve to b.UID without b.UID's binding naming it; it returns the event.
		tamper  func(t *testing.T, b Binding) InboxEvent
		wantErr bool
	}{
		{"foreign customer owned by an ACTIVE account", "ACTIVE", foreignOwner(ctx, owners, other), true},
		{"foreign customer owned by a SUSPENDED account", "SUSPENDED", foreignOwner(ctx, owners, other), false},
		{"binding not owned back by a SUSPENDED account", "SUSPENDED", func(t *testing.T, b Binding) InboxEvent {
			// The binding names other, whose reverse mapping does not exist: the owner check fails.
			if _, err := client.Collection("billingCustomers").Doc(b.UID).Update(ctx, []firestore.Update{{Path: "customerId", Value: other}}); err != nil {
				t.Fatal(err)
			}
			t.Cleanup(func() { _, _ = owners.Doc(bindingKey(b.Environment, b.CustomerID)).Delete(ctx) })
			return InboxEvent{CustomerID: b.CustomerID, Environment: b.Environment}
		}, false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			b := testBinding()
			b.UID = "billing-" + strings.ReplaceAll(t.Name(), "/", "-")
			users := client.Collection("users").Doc(b.UID)
			if _, err := users.Set(ctx, map[string]any{"status": "ACTIVE"}); err != nil {
				t.Fatal(err)
			}
			t.Cleanup(func() { _, _, _ = store.Run(ctx, b.UID, nil); _, _ = users.Delete(ctx) })
			if _, err := store.EnsureBinding(ctx, b); err != nil {
				t.Fatal(err)
			}
			_, generation, err := store.BeginVerification(ctx, b.UID)
			if err != nil {
				t.Fatal(err)
			}
			now := time.Now().UTC()
			paid := Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: now, Grants: []Grant{{PlusEntitlement, now.Add(time.Hour)}}}
			if err := store.CommitVerification(ctx, b, generation, paid); err != nil {
				t.Fatal(err)
			}
			if _, err := users.Update(ctx, []firestore.Update{{Path: "status", Value: tc.status}}); err != nil {
				t.Fatal(err)
			}
			event := tc.tamper(t, b)
			event.ID, event.BodyHash = "event-"+b.UID, strings.Repeat("a", 64)
			before := docData(t, ctx, users)
			if _, ok := before["plusUntil"]; !ok {
				t.Fatal("setup: plusUntil not recorded")
			}
			_, err = store.stageWebhook(ctx, event, event.CustomerID)
			if (err != nil) != tc.wantErr {
				t.Fatalf("stage: %v; want error %v", err, tc.wantErr)
			}
			if after := docData(t, ctx, users); !reflect.DeepEqual(before, after) {
				t.Fatalf("a mismatched event wrote users/{uid}: before %v, after %v", before, after)
			}
		})
	}
}

// foreignOwner points other's reverse mapping at the account, so the event's customer resolves to b.UID while b.UID's
// own binding still names b.CustomerID.
func foreignOwner(ctx context.Context, owners *firestore.CollectionRef, other string) func(t *testing.T, b Binding) InboxEvent {
	return func(t *testing.T, b Binding) InboxEvent {
		key := owners.Doc(bindingKey(b.Environment, other))
		if _, err := key.Set(ctx, map[string]any{"uid": b.UID}); err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { _, _ = key.Delete(ctx) })
		return InboxEvent{CustomerID: other, Environment: b.Environment}
	}
}

func docData(t *testing.T, ctx context.Context, ref *firestore.DocumentRef) map[string]any {
	t.Helper()
	snap, err := ref.Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	return snap.Data()
}

func readWebhookDocument(t *testing.T, ctx context.Context, client *firestore.Client, uid string) webhookDocument {
	t.Helper()
	snap, err := client.Collection("billingCustomers").Doc(uid).Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	var d webhookDocument
	if err := snap.DataTo(&d); err != nil {
		t.Fatal(err)
	}
	return d
}

func hasPlusUntil(t *testing.T, ctx context.Context, client *firestore.Client, uid string) bool {
	t.Helper()
	snap, err := client.Collection("users").Doc(uid).Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	_, ok := snap.Data()["plusUntil"]
	return ok
}
