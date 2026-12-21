package search

import (
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// A seed account's posts add nothing to a tag: two real authors plus a seed account stay below the 3-author minimum,
// while three real authors trend without the seed account's post in the count.
func TestRefresh_SeedAccountsAreNotCounted(t *testing.T) {
	t.Parallel()
	h := newHarness(t, true, func(c *RefresherConfig) { c.SeedAccounts = map[string]struct{}{"s": {}} })
	h.scan.posts = []*posts.Post{
		post(1, "a", ago(6*time.Hour), "seeded"), post(2, "b", ago(5*time.Hour), "seeded"), post(3, "s", ago(4*time.Hour), "seeded"),
		post(4, "a", ago(3*time.Hour), "real"), post(5, "b", ago(3*time.Hour), "real"), post(6, "c", ago(2*time.Hour), "real"),
		post(7, "s", ago(time.Hour), "real"),
	}
	res, err := h.run(t)
	if err != nil || res.Skipped != "" {
		t.Fatalf("res %+v err %v", res, err)
	}
	got := h.items()
	want := []TrendItem{{Tag: "real", Posts: 3, Authors: 3}}
	if len(got) != len(want) || got[0] != want[0] {
		t.Fatalf("items = %+v, want %+v", got, want)
	}
}
