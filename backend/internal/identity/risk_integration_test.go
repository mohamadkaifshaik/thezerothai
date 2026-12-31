//go:build integration

package identity_test

import (
	"context"
	"fmt"
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// riskSignals is exempt from the account erasure and the export because it holds nothing that names a person
// (lifecycle_collections_guard_test.go), so a counter must not store the uids it tells apart.
func TestRecordRiskSignal_Integration_CountsAccountsWithoutNamingThem(t *testing.T) {
	client := newTestClient(t)
	repo := identity.NewFirestoreRepo(client, graph.NewFirestoreRepo(client))
	ctx, now := context.Background(), time.Now().UTC()
	for i, tc := range []struct {
		uid  string
		want int
	}{{"uid-alice", 1}, {"uid-bob", 2}, {"uid-alice", 2}} {
		if got, err := repo.RecordRiskSignal(ctx, "device", "hash-1", tc.uid, now); err != nil || got != tc.want {
			t.Fatalf("signal %d of %s: %d accounts, %v; want %d", i+1, tc.uid, got, err, tc.want)
		}
	}
	snap, err := client.Collection("riskSignals").Doc("hash-1").Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	for _, uid := range []string{"uid-alice", "uid-bob"} {
		if stored := fmt.Sprint(snap.Data()); strings.Contains(stored, uid) {
			t.Errorf("the counter stores the uid %s: %s", uid, stored)
		}
	}
}
