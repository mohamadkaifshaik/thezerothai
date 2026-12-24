//go:build integration

package graph_test

import (
	"context"
	"fmt"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
)

// TestSearchFollowing_Integration: names and handles of the real profiles, the newest follow first, and nobody the caller
// does not follow.
func TestSearchFollowing_Integration(t *testing.T) {
	w := newWired(t)
	for _, u := range []string{"sfme", "sfanna", "sfanton", "sfanil"} {
		mustCreateProfile(t, w.identity, u, u)
	}
	base := time.Now().Add(-time.Hour)
	seedFollow(t, w, "sfme", "sfanna", base)
	seedFollow(t, w, "sfme", "sfanton", base.Add(time.Minute))
	items, err := w.graph.SearchFollowing(context.Background(), "sfme", "@SFan", 0)
	if err != nil {
		t.Fatal(err)
	}
	if got := fmt.Sprint(rowUIDs(items)); got != "[sfanton sfanna]" {
		t.Errorf("found = %s", got)
	}
}

// TestListSimilarUsers_Integration: the two real queries, a protected person's followers kept to themselves.
func TestListSimilarUsers_Integration(t *testing.T) {
	w := newWired(t, withSuggestions(graph.SuggestionLimits{}))
	for _, u := range []string{"simme", "simt", "sima", "simb", "simx", "simy"} {
		mustCreateProfile(t, w.identity, u, u)
	}
	base := time.Now().Add(-time.Hour)
	for i, e := range [][2]string{{"sima", "simt"}, {"simb", "simt"}, {"sima", "simx"}, {"simb", "simx"}, {"sima", "simy"}} {
		seedFollow(t, w, e[0], e[1], base.Add(time.Duration(i)*time.Minute))
	}
	items, err := w.graph.ListSimilarUsers(context.Background(), "simme", "simt", 0)
	if err != nil {
		t.Fatal(err)
	}
	if got := fmt.Sprint(rowUIDs(items)); got != "[simx simy]" {
		t.Errorf("similar = %s", got)
	}
}
