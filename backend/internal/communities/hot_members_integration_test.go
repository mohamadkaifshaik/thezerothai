//go:build integration

package communities

import (
	"context"
	"errors"
	"fmt"
	"testing"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/hotcount"
)

func (e *env) pending(t *testing.T, cid string) int64 {
	t.Helper()
	n, _, err := hotcount.Pending(context.Background(), e.client, nil, MembersFamily, cid)
	if err != nil {
		t.Fatal(err)
	}
	return n
}

// Joins and leaves of a community at the threshold go to the pending documents and come back with the fold; a moderator's
// leave, which writes the community anyway, does not.
func TestHotMembers_Integration(t *testing.T) {
	e := newJoinEnv(t)
	ctx := context.Background()
	e.repo.WithHotMembers(hotcount.New(e.client, MembersFamily, 2))
	e.seedOwned(t, joinCID, "owner", "mod1")
	for i := range 4 {
		if _, err := e.join(ctx, e.user(fmt.Sprintf("m%d", i)), 100+i, joinCID); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := e.leave(ctx, "m0", 200, joinCID); err != nil {
		t.Fatal(err)
	}
	if n, p := e.count(t, joinCID), e.pending(t, joinCID); n != 2 || p != 3 {
		t.Fatalf("stored %d, pending %d; want 2 and 3", n, p)
	}
	if _, err := e.leave(ctx, "mod1", 201, joinCID); err != nil {
		t.Fatal(err)
	}
	if n, p := e.count(t, joinCID), e.pending(t, joinCID); n != 1 || p != 3 {
		t.Fatalf("after the moderator left: stored %d, pending %d; want 1 and 3", n, p)
	}
	if _, err := hotcount.Fold(ctx, e.client, MembersFamily); err != nil {
		t.Fatal(err)
	}
	if n, p := e.count(t, joinCID), e.pending(t, joinCID); n != 4 || p != 0 {
		t.Fatalf("after the fold: stored %d, pending %d; want 4 and 0", n, p)
	}
}

// A community deleted while this instance still has it cached: the join fails and writes nothing, as on the plain path.
func TestHotMembers_Integration_GoneCommunity(t *testing.T) {
	e := newJoinEnv(t)
	ctx := context.Background()
	e.repo.WithHotMembers(hotcount.New(e.client, MembersFamily, 1))
	_, err := e.repo.Join(ctx, JoinParams{UID: "m1", ID: joinCID, IdemKey: "k1", RequestHash: "h", MaxJoined: 10, MemberCount: 5000})
	if !errors.Is(err, ErrNotFound) {
		t.Fatalf("join of a deleted community = %v, want ErrNotFound", err)
	}
	if _, ok := e.data(t, "communities/"+joinCID+"/"+membersSubcollection+"/m1"); ok || e.pending(t, joinCID) != 0 {
		t.Fatal("the refused join left a member or a pending count behind")
	}
}
