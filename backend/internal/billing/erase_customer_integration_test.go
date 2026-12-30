//go:build integration

package billing

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

// TestEraseCustomerThenBinding walks a deletion as the lifecycle runs it: the provider first, while the binding still
// says who the customer is, then the binding. A webhook that arrives afterwards is accepted and writes nothing.
func TestEraseCustomerThenBinding(t *testing.T) {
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
	b.UID = "billing-erase-customer"
	user := client.Collection("users").Doc(b.UID)
	if _, err := user.Set(ctx, map[string]any{"status": "ACTIVE"}); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _, _, _ = store.Run(ctx, b.UID, nil); _, _ = user.Delete(ctx) })
	if _, err := store.EnsureBinding(ctx, b); err != nil {
		t.Fatal(err)
	}
	if _, err := user.Update(ctx, []firestore.Update{{Path: "status", Value: "DELETING"}}); err != nil {
		t.Fatal(err)
	}

	eraser := NewCustomerEraser(store, slog.New(slog.DiscardHandler))
	fail, deleted := true, 0
	eraser.Bind(deleterFunc(func(got Binding) error {
		if got.UID != b.UID || got.CustomerID != b.CustomerID || got.Environment != b.Environment {
			t.Errorf("deleted %+v", got)
		}
		if fail {
			return ErrUnavailable
		}
		deleted++
		return nil
	}))
	if _, done, err := eraser.Run(ctx, b.UID, nil); done || !errors.Is(err, ErrUnavailable) {
		t.Fatalf("outage: done %v, err %v", done, err)
	}
	if _, err := store.BindingForErasure(ctx, b.UID); err != nil {
		t.Fatalf("the binding did not survive a failed call: %v", err)
	}
	fail = false
	if _, done, err := eraser.Run(ctx, b.UID, nil); !done || err != nil || deleted != 1 {
		t.Fatalf("delete: done %v, err %v, calls %d", done, err, deleted)
	}
	if _, done, err := store.Run(ctx, b.UID, nil); !done || err != nil {
		t.Fatalf("binding: done %v, err %v", done, err)
	}
	if _, err := user.Delete(ctx); err != nil {
		t.Fatal(err)
	}
	// The step is safe to repeat once the binding is gone.
	if _, done, err := eraser.Run(ctx, b.UID, nil); !done || err != nil || deleted != 1 {
		t.Fatalf("replay: done %v, err %v, calls %d", done, err, deleted)
	}

	reconciler, err := NewReconciler(store, providerFunc(func(context.Context, Binding) (Snapshot, error) {
		t.Error("a deleted customer was read back")
		return Snapshot{}, ErrUnavailable
	}), nil)
	if err != nil {
		t.Fatal(err)
	}
	processor, err := NewWebhookProcessor(store, reconciler)
	if err != nil {
		t.Fatal(err)
	}
	authorization := strings.Repeat("a", 32)
	handler, err := NewWebhookHandler(processor, authorization, b.Environment, []string{"app"})
	if err != nil {
		t.Fatal(err)
	}
	body := `{"event":{"id":"late-event","app_id":"app","app_user_id":"` + b.CustomerID + `","environment":"` + string(b.Environment) + `","type":"RENEWAL"}}`
	req := httptest.NewRequest(http.MethodPost, "/", strings.NewReader(body))
	req.Header.Set("Authorization", authorization)
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code/100 != 2 {
		t.Errorf("late webhook answered %d, want accepted", rec.Code)
	}
	for _, ref := range []*firestore.DocumentRef{
		user,
		client.Collection("billingCustomers").Doc(b.UID),
		client.Collection("billingCustomerOwners").Doc(bindingKey(b.Environment, b.CustomerID)),
	} {
		if _, err := ref.Get(ctx); status.Code(err) != codes.NotFound {
			t.Errorf("a late webhook left %s/%s: %v", ref.Parent.ID, ref.ID, err)
		}
	}
}
