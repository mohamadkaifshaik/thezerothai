package graph

import (
	"context"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

type protectedUIDs map[string]bool

func (s protectedUIDs) Has(uid string) bool { return s[uid] }
func (s protectedUIDs) CanSee(viewer, author string, following bool) bool {
	return viewer == author || !s[author] || following
}
func (s protectedUIDs) Current(context.Context) (identity.ProtectedSet, error) { return s, nil }

// p is protected and one of t's followers: whom p follows is never an answer, whether p is the only follower or not.
func TestListSimilarUsers_LeavesOutWhomAProtectedFollowerFollows(t *testing.T) {
	protected := func(d *Deps) { d.Protected = protectedUIDs{"p": true} }
	alone := newSugEnv(t, SuggestionLimits{}, Snapshot{}, edgesOf([2]string{"p", "s"}, [2]string{"p", "t"}), []string{"t", "p", "s"}, protected)
	alone.repo.edges = alone.repo.follows
	if got := alone.similar(t, "t", 0); len(got) != 0 {
		t.Errorf("a protected account's follows were disclosed: %v", got)
	}
	mixed := newSugEnv(t, SuggestionLimits{}, Snapshot{}, edgesOf([2]string{"p", "s"}, [2]string{"a", "x"}, [2]string{"p", "t"}, [2]string{"a", "t"}),
		[]string{"t", "p", "s", "a", "x"}, protected)
	mixed.repo.edges = mixed.repo.follows
	if got := mixed.similar(t, "t", 0); len(got) != 1 || got[0] != "x" {
		t.Errorf("similar = %v, want x only", got)
	}
}
