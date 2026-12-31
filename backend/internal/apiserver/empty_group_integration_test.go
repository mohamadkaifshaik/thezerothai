//go:build integration

package apiserver

import (
	"context"
	"fmt"
	"log/slog"
	"os"
	"testing"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/messaging"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
)

// The last person who leaves a group deletes it, in a request that ends after a few thousand messages or when the phone goes
// away. The outbox finishes what is left, and never touches a group that has members.
func TestEmptyGroup_TheOutboxDeletesWhatTheRequestLeft(t *testing.T) {
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("FIRESTORE_EMULATOR_HOST not set; run via `make test-int`")
	}
	ctx := context.Background()
	client, err := firestore.NewClient(ctx, fmt.Sprintf("demo-emptygroup-%d", time.Now().UnixNano()))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = client.Close() })
	now := time.Now().UTC()
	repo := messaging.NewFirestoreRepo(client, nil)
	ob := outbox.New(client, outbox.Config{Now: func() time.Time { return now }})
	if err := registerEmptyGroupCleanup(ob, repo, slog.New(slog.DiscardHandler)); err != nil {
		t.Fatal(err)
	}
	const emptied, kept = "0123456789abcdef0123456789abcdef", "fedcba9876543210fedcba9876543210"
	for _, gid := range []string{emptied, kept} {
		g := messaging.GroupDoc{Name: "Trip", Members: []string{"alice"}, Admins: []string{"alice"}, CreatedAt: now, UpdatedAt: now}
		if _, err := client.Collection("groups").Doc(gid).Set(ctx, g); err != nil {
			t.Fatal(err)
		}
		bw := client.BulkWriter(ctx)
		for i := range 700 { // more than one page
			if _, err := bw.Set(client.Collection("groups").Doc(gid).Collection("groupMessages").Doc(fmt.Sprintf("%032x", i)), messaging.GroupMsgDoc{SenderID: "alice", Text: "hi"}); err != nil {
				t.Fatal(err)
			}
		}
		bw.End()
	}
	// The change commits, and the request dies before it deletes anything.
	if _, err := repo.UpdateGroup(ctx, emptied, func(g *messaging.GroupDoc, _ bool) ([]messaging.GroupMsgRow, bool, error) {
		g.Members, g.Admins = nil, nil
		return nil, true, nil
	}); err != nil {
		t.Fatal(err)
	}
	// An item for a group that is in use again (or never was empty) does nothing.
	if err := repo.DeleteEmptyGroup(ctx, kept); err != nil {
		t.Fatal(err)
	}

	now = now.Add(outbox.DefaultInitialDelay + time.Second)
	if res, err := ob.Sweep(ctx); err != nil || res.Done != 1 {
		t.Fatalf("sweep = %+v, %v, want the one item done", res, err)
	}
	for gid, want := range map[string]int{emptied: 0, kept: 700} {
		docs, err := client.Collection("groups").Doc(gid).Collection("groupMessages").Select().Documents(ctx).GetAll()
		if err != nil || len(docs) != want {
			t.Errorf("group %s has %d messages, %v, want %d", gid, len(docs), err, want)
		}
	}
	if _, found, err := repo.GetGroup(ctx, emptied); err != nil || found {
		t.Errorf("the empty group is still there: %v %v", found, err)
	}
}
