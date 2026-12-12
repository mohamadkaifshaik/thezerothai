package timeline

import (
	"context"
	"slices"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// GetMany serves the pinned posts from the community rows (the feed fake has no per-id read otherwise); it counts as one call.
func (c *commPosts) GetMany(_ context.Context, ids []string) (map[string]*posts.Post, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.manyCalls++
	out := map[string]*posts.Post{}
	for _, rows := range c.rows {
		for _, p := range rows {
			if slices.Contains(ids, p.ID) {
				out[p.ID] = p
			}
		}
	}
	return out, nil
}

func pinnedIDs(c *commRig, since, page string) []string {
	c.t.Helper()
	var out []string
	for _, v := range c.must(since, page, 2).GetPinned() {
		out = append(out, v.GetPost().GetPostId())
	}
	return out
}

// TestCommunity_PinnedSection: the pins ride on a first load and a refresh in pin order, never on an older page, are not repeated in
// posts, and a pinned post that is hidden, removed by the platform or no longer labelled for the community is left out.
func TestCommunity_PinnedSection(t *testing.T) {
	t.Parallel()
	c := newCommRig(t)
	ps := c.seed(6, 100) // ps[0] newest
	gone := c.cp.add(testCID, "a1", c.ms(-500*time.Second))
	gone.Moderation = "TAKEN_DOWN"
	c.fc.set(func(cm *communities.Community) {
		cm.PinnedPostIDs = []string{ps[4].ID, gone.ID, ps[1].ID, "0000000000000000777"}
	})

	first := c.must("", "", 2)
	if got := pinnedIDs(c, "", ""); !slices.Equal(got, []string{ps[4].ID, ps[1].ID}) {
		t.Fatalf("pinned = %v, want pin order without the removed and the missing post", got)
	}
	if got := commIDs(first); !slices.Equal(got, []string{ps[0].ID, ps[2].ID}) {
		t.Fatalf("first page = %v, want the newest unpinned posts", got)
	}
	if older := c.must("", first.GetNextPageToken(), 2); len(older.GetPinned()) != 0 {
		t.Errorf("an older page carries pinned = %d", len(older.GetPinned()))
	}
	// a refresh with nothing new still carries the pins
	if got := pinnedIDs(c, first.GetSinceToken(), ""); !slices.Equal(got, []string{ps[4].ID, ps[1].ID}) {
		t.Errorf("refresh pinned = %v", got)
	}
	// a moderator hide (recentRemovals) drops the pin at once, before the community's pins catch up
	c.fc.set(func(cm *communities.Community) {
		cm.RecentRemovals = []communities.Removal{{PostID: ps[1].ID, At: c.clock.Now()}}
	})
	if got := pinnedIDs(c, "", ""); !slices.Equal(got, []string{ps[4].ID}) {
		t.Errorf("after the hide pinned = %v", got)
	}
}

// TestCommunity_NoPinsNoRead: a community without pins never asks for them.
func TestCommunity_NoPinsNoRead(t *testing.T) {
	t.Parallel()
	c := newCommRig(t)
	c.seed(3, 100)
	if resp := c.must("", "", 20); len(resp.GetPinned()) != 0 {
		t.Fatalf("pinned = %d", len(resp.GetPinned()))
	}
	c.cp.mu.Lock()
	defer c.cp.mu.Unlock()
	if c.cp.manyCalls != 0 {
		t.Errorf("GetMany calls = %d, want 0", c.cp.manyCalls)
	}
}
