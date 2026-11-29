//go:build integration

package messaging

import (
	"context"
	"testing"
	"time"
)

// CheckRequestPendingPage over data written by the real write paths (no raw maps): a Send of a new request, the
// requester's DeleteConversation, and the eraser's MarkGone of the recipient and of the requester. None of them may read
// as a mismatch.
func TestCheckRequestPendingPage_RealWrites(t *testing.T) {
	const (
		carol, dave = "uid-rp-carol", "uid-rp-dave"
		erin, frank = "uid-rp-erin", "uid-rp-frank"
		gina, hank  = "uid-rp-gina", "uid-rp-hank"
	)
	e := newIT(t, func(e *itEnv) {
		for _, u := range []string{carol, dave, erin, frank, gina, hank} {
			e.addUser(u, u[len("uid-rp-"):], false)
		}
	})
	ctx := context.Background()
	open := func(from, to string, n int) string {
		t.Helper()
		e.tick(time.Second)
		e.must(from, toUser(skey(700+n), to, "hello"))
		return ConversationID(from, to)
	}
	open(alice, bob, 0) // fine: a plain pending request
	cleared := open(carol, dave, 1)
	recipientGone := open(erin, frank, 2)
	requesterGone := open(gina, hank, 3)
	// An accepted conversation is never read.
	accepted := open(bob, carol, 4)
	e.tick(time.Second)
	if err := e.accept(e.newService(), carol, accepted); err != nil {
		t.Fatal(err)
	}

	e.tick(time.Second)
	if err := e.del(e.newService(), carol, cleared); err != nil {
		t.Fatal(err)
	}
	if _, err := e.repo.MarkGone(ctx, frank, recipientGone); err != nil {
		t.Fatal(err)
	}
	if _, err := e.repo.MarkGone(ctx, gina, requesterGone); err != nil {
		t.Fatal(err)
	}
	// The preconditions the verdicts rest on, as the write paths left them.
	if _, ok := e.entry(carol, dmInboxCollection, cleared); ok {
		t.Fatal("the requester's delete left the entry")
	}
	if ent, ok := e.entry(erin, dmInboxCollection, recipientGone); !ok || ent.RequestPending {
		t.Fatalf("after MarkGone(recipient) the requester's entry = %+v %v, want it without requestPending", ent, ok)
	}

	p, err := e.repo.CheckRequestPendingPage(ctx, "")
	if err != nil {
		t.Fatal(err)
	}
	want := RequestPendingPage{Last: p.Last, Conversations: 4, Fine: 1, Cleared: 1, RecipientGone: 1, RequesterGone: 1}
	if p != want || p.More || p.Mismatches() != 0 {
		t.Errorf("got %+v, want %+v", p, want)
	}
	// Paging past the last conversation reads nothing.
	if next, err := e.repo.CheckRequestPendingPage(ctx, p.Last); err != nil || next.Conversations != 0 || next.More {
		t.Errorf("after the last page: %+v %v", next, err)
	}
}
