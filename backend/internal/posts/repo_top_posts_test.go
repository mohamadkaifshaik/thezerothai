package posts

import "testing"

// TestTopPostsOf: REPOSTs, hidden posts and posts without views are left out; order is kept; at most limit.
func TestTopPostsOf(t *testing.T) {
	ps := []*Post{
		{ID: "a", ViewCount: 50},
		{ID: "r", Kind: KindRepost, ViewCount: 40},
		{ID: "h", ViewCount: 30, Moderation: ModerationTakenDown},
		{ID: "b", ViewCount: 20},
		{ID: "c", ViewCount: 10},
		{ID: "z", ViewCount: 0},
	}
	got := topPostsOf(ps, 2)
	if len(got) != 2 || got[0].ID != "a" || got[1].ID != "b" {
		t.Fatalf("limit 2 = %v", postIDs(got))
	}
	if got := topPostsOf(ps, 5); len(got) != 3 || got[2].ID != "c" {
		t.Fatalf("limit 5 = %v", postIDs(got))
	}
}

// TestTopPostsFetch: the query overfetches (3 x the clamped limit) so hidden posts, REPOSTs and posts without views
// among the most viewed rows do not leave the list short; the limit is clamped to 1..TopPostsMax first.
func TestTopPostsFetch(t *testing.T) {
	for _, tc := range []struct{ in, want int }{{5, 15}, {1, 3}, {0, 3}, {-4, 3}, {9, 15}} {
		if got := topPostsFetch(tc.in); got != tc.want {
			t.Errorf("topPostsFetch(%d) = %d, want %d", tc.in, got, tc.want)
		}
	}
	// The case the overfetch is for: the five most viewed rows include a taken-down post and a REPOST.
	ps := []*Post{
		{ID: "h", ViewCount: 90, Moderation: ModerationTakenDown},
		{ID: "r", Kind: KindRepost, ViewCount: 80},
		{ID: "a", ViewCount: 70}, {ID: "b", ViewCount: 60}, {ID: "c", ViewCount: 50},
		{ID: "d", ViewCount: 40}, {ID: "e", ViewCount: 30},
	}
	if got := topPostsOf(ps, 5); len(got) != 5 || got[0].ID != "a" || got[4].ID != "e" {
		t.Fatalf("overfetched rows = %v, want a..e", postIDs(got))
	}
}
