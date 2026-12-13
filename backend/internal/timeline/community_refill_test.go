package timeline

import (
	"context"
	"testing"
	"time"
)

func TestCommunityEntryRefill_DoesNotTruncateCacheOnSmallPageSize(t *testing.T) {
	cr := newCommRig(t)
	now := cr.clock.Now()
	for i := 0; i < 40; i++ {
		cr.cp.add(testCID, "u1", now.Add(-time.Duration(i)*time.Minute).UnixMilli())
	}

	// Seed an expired cache entry.
	cr.srv.community.entries.Set(testCID, &communityEntry{
		posts:    cr.cp.rows[testCID][5:35],
		loadedAt: now.Add(-communityEntryTTL - time.Second),
	})

	// Refill triggered by a tiny page_size (1) must still fetch at least DefaultPageSize (20) rows.
	rows, _, _, hit, err := cr.srv.communityEntryRows(context.Background(), testCID, 1, now)
	if err != nil {
		t.Fatal(err)
	}
	if hit {
		t.Fatal("expected cache miss on expired entry")
	}
	calls := cr.cp.callsSnapshot()
	if len(calls) != 1 || calls[0].limit < 20 {
		t.Fatalf("ByCommunity calls = %+v, want limit >= 20", calls)
	}
	if len(rows) < 20 {
		t.Fatalf("refilled rows = %d, want >= 20", len(rows))
	}
	e, ok := cr.srv.community.entries.Get(testCID)
	if !ok || len(e.posts) < 20 {
		t.Fatalf("cached entry truncated to %d posts, want >= 20", len(e.posts))
	}
}
