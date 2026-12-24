package graph

import (
	"context"
	"testing"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// similarEnv: a, b and c follow t. b and c also follow x; a follows y; everybody else is not looked at.
func similarEnv(t *testing.T, snap Snapshot) *sugEnv {
	t.Helper()
	env := newSugEnv(t, SuggestionLimits{}, snap, edgesOf(
		[2]string{"a", "y"}, [2]string{"b", "x"}, [2]string{"c", "x"}, [2]string{"a", "t"}, [2]string{"b", "t"}, [2]string{"c", "t"},
		[2]string{"z", "w"},
	), []string{"t", "x", "y", "w", "a", "b", "c"})
	env.repo.edges = env.repo.follows // ListEdges reads the fake repo's own
	return env
}

func (e *sugEnv) similar(t *testing.T, target string, n int32) []string {
	t.Helper()
	items, err := e.svc.ListSimilarUsers(context.Background(), sugViewer, target, n)
	if err != nil {
		t.Fatal(err)
	}
	return rowUIDs(items)
}

func TestListSimilarUsers_WhoTheirFollowersAlsoFollow(t *testing.T) {
	env := similarEnv(t, Snapshot{})
	if got := env.similar(t, "t", 0); len(got) != 2 || got[0] != "x" || got[1] != "y" {
		t.Errorf("similar = %v, want x (two of them) then y", got)
	}
	if got := env.similar(t, "t", 1); len(got) != 1 {
		t.Errorf("max 1 = %v", got)
	}
}

func TestListSimilarUsers_LeavesOutWhoTheCallerKnows(t *testing.T) {
	for name, snap := range map[string]Snapshot{
		"follows": {Following: map[string]bool{"x": true}},
		"asked":   {Requested: map[string]bool{"x": true}},
		"muted":   {Muted: map[string]bool{"x": true}},
		"blocked": {Blocked: map[string]bool{"x": true}},
		"blocker": {BlockedBy: map[string]bool{"x": true}},
	} {
		if got := similarEnv(t, snap).similar(t, "t", 0); len(got) != 1 || got[0] != "y" {
			t.Errorf("%s: similar = %v, want y", name, got)
		}
	}
	for name, snap := range map[string]Snapshot{
		"the caller blocks them": {Blocked: map[string]bool{"t": true}},
		"too many blockers":      {BlockedByOverflow: true},
	} {
		if got := similarEnv(t, snap).similar(t, "t", 0); len(got) != 0 {
			t.Errorf("%s: similar = %v, want none", name, got)
		}
	}
}

func TestListSimilarUsers_CandidatesAreReadOncePerPerson(t *testing.T) {
	env := similarEnv(t, Snapshot{})
	env.similar(t, "t", 0)
	n := len(env.repo.queries)
	env.similar(t, "t", 0)
	if len(env.repo.queries) != n || n != 1 {
		t.Errorf("follow queries = %d then %d, want one", n, len(env.repo.queries))
	}
}

func TestListSimilarUsers_Refusals(t *testing.T) {
	ctx := context.Background()
	env := similarEnv(t, Snapshot{BlockedBy: map[string]bool{"t": true}})
	if _, err := env.svc.ListSimilarUsers(ctx, sugViewer, "t", 0); err == nil {
		t.Error("someone who blocked the caller was answered")
	}
	env = similarEnv(t, Snapshot{})
	for _, id := range []string{"nobody", "", "not a uid!"} {
		if _, err := env.svc.ListSimilarUsers(ctx, sugViewer, id, 0); err == nil {
			t.Errorf("%q was answered", id)
		}
	}
	off := New(Deps{Flags: flags.NewRegistry(flags.Spec{Name: graphFlagName, Mode: flags.On})})
	if _, err := off.ListSimilarUsers(ctx, sugViewer, "t", 0); featureDisabled(err) == nil {
		t.Errorf("with suggestions off: %v", err)
	}
}
