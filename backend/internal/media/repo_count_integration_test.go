//go:build integration

package media

import (
	"context"
	"testing"
)

// CountUnscreened counts READY_UNSCREENED documents and nothing else, over the real aggregation query (media audit M-20).
func TestCountUnscreened_Integration(t *testing.T) {
	ctx := context.Background()
	client := newIntegrationClient(t)
	repo := NewFirestoreRepo(client, WriteDeps{})

	if n, err := repo.CountUnscreened(ctx); err != nil || n != 0 {
		t.Fatalf("empty project: %d, %v; want 0", n, err)
	}
	for id, status := range map[string]Status{
		"0000000000000000001": StatusReadyUnscreened,
		"0000000000000000002": StatusReadyUnscreened,
		"0000000000000000003": StatusReady,
		"0000000000000000004": StatusPending,
		"0000000000000000005": StatusRejected,
	} {
		if _, err := client.Collection(mediaCollection).Doc(id).Set(ctx, map[string]any{"status": string(status), "ownerId": "u1"}); err != nil {
			t.Fatal(err)
		}
	}
	if n, err := repo.CountUnscreened(ctx); err != nil || n != 2 {
		t.Fatalf("count = %d, %v; want 2", n, err)
	}
}
