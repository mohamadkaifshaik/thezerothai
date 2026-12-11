package stories

import (
	"testing"
	"time"
)

var t0 = time.Date(2026, 12, 1, 10, 0, 0, 0, time.UTC)

func pendingNode(phase string) *nodeDoc {
	return &nodeDoc{ID: "1000000000000000001", StoryID: "2000000000000000001", AuthorID: "author", Phase: phase, Status: nodePending}
}

func newStory() *storyDoc { return &storyDoc{ID: "2000000000000000001", Status: storyDeveloping} }

// voteClock spaces the helper's votes a minute apart, below the velocity breaker.
var voteClock = t0

// vote applies n fresh counted votes of kind v (each from a new account, so prev is none), a minute apart.
func vote(n *nodeDoc, s *storyDoc, v string, times int) transition {
	var last transition
	for range times {
		voteClock = voteClock.Add(time.Minute)
		if t := applyVote(n, s, voteNone, 1, v, 1, true, voteClock); t != transitionNone {
			last = t
		}
	}
	return last
}

func TestPromotableBoundary(t *testing.T) {
	cases := []struct {
		helpful, unhelpful int64
		want               bool
	}{
		{4, 0, false}, // below the minimum
		{5, 0, true},  // the minimum, ratio 1
		{6, 2, true},  // 6/8 = 0.75 exactly
		{5, 2, false}, // 5/7 < 0.75
		{9, 3, true},  // 9/12 = 0.75
		{9, 4, false}, // 9/13 < 0.75
		{100, 34, false},
	}
	for _, c := range cases {
		n := &nodeDoc{Helpful: c.helpful, Unhelpful: c.unhelpful}
		if got := promotable(n); got != c.want {
			t.Errorf("promotable(helpful=%d, unhelpful=%d) = %v, want %v", c.helpful, c.unhelpful, got, c.want)
		}
	}
}

func TestVotePromotesAtFifthHelpful(t *testing.T) {
	n, s := pendingNode(phaseBefore), newStory()
	if got := vote(n, s, voteHelpful, 4); got != transitionNone || n.Status != nodePending {
		t.Fatalf("after 4 helpful: transition %q status %q, want pending", got, n.Status)
	}
	if got := vote(n, s, voteHelpful, 1); got != transitionPromoted {
		t.Fatalf("5th helpful: transition %q, want promoted", got)
	}
	if n.Status != nodePublished || s.PublishedNodeCount != 1 || s.Status != storyDeveloping {
		t.Fatalf("after promotion: node %q, story count %d status %q", n.Status, s.PublishedNodeCount, s.Status)
	}
	// More votes on a published node move counters only.
	if got := vote(n, s, voteUnhelpful, 10); got != transitionNone || n.Status != nodePublished || s.PublishedNodeCount != 1 {
		t.Fatalf("votes after publication changed state: %q %q %d", got, n.Status, s.PublishedNodeCount)
	}
}

func TestAfterNodeVerifiesStory(t *testing.T) {
	n, s := pendingNode(phaseAfter), newStory()
	vote(n, s, voteHelpful, 5)
	if s.Status != storyVerified || s.PublishedAfterCount != 1 {
		t.Fatalf("story status %q after-count %d, want verified 1", s.Status, s.PublishedAfterCount)
	}
}

func TestUnhelpfulRatioHoldsPromotion(t *testing.T) {
	n, s := pendingNode(phaseBefore), newStory()
	vote(n, s, voteUnhelpful, 2)
	vote(n, s, voteHelpful, 5) // 5/7 < 0.75
	if n.Status != nodePending {
		t.Fatalf("status %q, want pending at 5/7", n.Status)
	}
	if got := vote(n, s, voteHelpful, 1); got != transitionPromoted { // 6/8 = 0.75
		t.Fatalf("6/8: transition %q, want promoted", got)
	}
}

func TestDismissalAtThreeNoContext(t *testing.T) {
	n, s := pendingNode(phaseBefore), newStory()
	vote(n, s, voteNoContext, 2)
	if n.Status != nodePending {
		t.Fatalf("after 2: %q", n.Status)
	}
	if got := vote(n, s, voteNoContext, 1); got != transitionDismissed || n.Status != nodeRejected {
		t.Fatalf("3rd no-context: transition %q status %q, want dismissed rejected", got, n.Status)
	}
	if s.PublishedNodeCount != 0 {
		t.Fatalf("dismissal touched the story: %d", s.PublishedNodeCount)
	}
}

func TestVoteChangeMovesCounters(t *testing.T) {
	n, s := pendingNode(phaseBefore), newStory()
	applyVote(n, s, voteNone, 1, voteHelpful, 1, true, t0)
	if got := applyVote(n, s, voteHelpful, 1, voteHelpful, 1, true, t0); got != transitionNone || n.Helpful != 1 {
		t.Fatalf("same vote twice: helpful %d", n.Helpful)
	}
	applyVote(n, s, voteHelpful, 1, voteUnhelpful, 1, true, t0)
	if n.Helpful != 0 || n.Unhelpful != 1 {
		t.Fatalf("after change: helpful %d unhelpful %d, want 0 1", n.Helpful, n.Unhelpful)
	}
}

func TestReportsFreezePublishedNode(t *testing.T) {
	n, s := pendingNode(phaseAfter), newStory()
	vote(n, s, voteHelpful, 5)
	for i := range 2 {
		if got := applyReport(n, s, t0); got != transitionNone {
			t.Fatalf("report %d froze early", i+1)
		}
	}
	if got := applyReport(n, s, t0); got != transitionFrozen {
		t.Fatalf("3rd report: %q, want frozen", got)
	}
	if n.Status != nodePending || !n.Frozen || s.PublishedNodeCount != 0 || s.PublishedAfterCount != 0 || s.Status != storyDisputed {
		t.Fatalf("after freeze: node %q frozen %v, story %d/%d %q", n.Status, n.Frozen, s.PublishedNodeCount, s.PublishedAfterCount, s.Status)
	}
	// A frozen node is never promoted again by votes.
	if got := vote(n, s, voteHelpful, 10); got == transitionPromoted || n.Status != nodePending {
		t.Fatalf("frozen node promoted: %q %q", got, n.Status)
	}
	// Three no-context votes do not outweigh fifteen helpful ones (the dismissal ratio).
	if got := vote(n, s, voteNoContext, 3); got == transitionDismissed {
		t.Fatal("a few no-context votes dismissed a node the community rated helpful")
	}
	// It can still be dismissed once no-context votes are two thirds of the two; the dispute is then settled.
	if got := vote(n, s, voteNoContext, 27); got != transitionDismissed {
		t.Fatalf("frozen node not dismissed: %q", got)
	}
	if n.Frozen || s.FrozenCount != 0 || s.Status == storyDisputed {
		t.Fatalf("dismissal left the dispute: frozen %v count %d status %q", n.Frozen, s.FrozenCount, s.Status)
	}
}

// A story stays DISPUTED while any frozen node waits, even when another node is promoted meanwhile; an operator's
// decision on the last frozen node settles it.
func TestDisputedUntilEveryFrozenNodeSettles(t *testing.T) {
	a, b, s := pendingNode(phaseAfter), pendingNode(phaseBefore), newStory()
	b.ID = "n-b"
	vote(a, s, voteHelpful, 5)
	for range FreezeMinReports {
		applyReport(a, s, t0)
	}
	if s.Status != storyDisputed || s.FrozenCount != 1 {
		t.Fatalf("after freeze: %q %d", s.Status, s.FrozenCount)
	}
	if got := vote(b, s, voteHelpful, 5); got != transitionPromoted || s.Status != storyDisputed {
		t.Fatalf("a promotion hid the dispute: %q %q", got, s.Status)
	}
	if _, err := applyReview(a, s, ReviewPublish, t0); err != nil {
		t.Fatal(err)
	}
	if s.FrozenCount != 0 || s.Status != storyVerified || a.Frozen {
		t.Fatalf("after review: count %d status %q frozen %v", s.FrozenCount, s.Status, a.Frozen)
	}
}

func TestReportsOnPendingNodeOnlyCount(t *testing.T) {
	n, s := pendingNode(phaseBefore), newStory()
	for range 5 {
		applyReport(n, s, t0)
	}
	if n.Status != nodePending || n.Frozen || n.Reports != 5 || s.Status != storyDeveloping {
		t.Fatalf("pending node: %q frozen %v reports %d story %q", n.Status, n.Frozen, n.Reports, s.Status)
	}
}

func TestScamStatusIsSticky(t *testing.T) {
	n, s := pendingNode(phaseAfter), newStory()
	s.Status = storyScam
	vote(n, s, voteHelpful, 5)
	if s.Status != storyScam || s.PublishedNodeCount != 1 {
		t.Fatalf("promotion moved a scam story: %q %d", s.Status, s.PublishedNodeCount)
	}
	for range 3 {
		applyReport(n, s, t0)
	}
	if s.Status != storyScam {
		t.Fatalf("freeze moved a scam story: %q", s.Status)
	}
}

func TestRemoveNodeLeavesCounts(t *testing.T) {
	n, s := pendingNode(phaseAfter), newStory()
	vote(n, s, voteHelpful, 5)
	removeNode(n, s, t0)
	if s.PublishedNodeCount != 0 || s.PublishedAfterCount != 0 || s.Status != storyDeveloping {
		t.Fatalf("after remove: %d/%d %q", s.PublishedNodeCount, s.PublishedAfterCount, s.Status)
	}
}

func TestUncountedVoteMovesNothing(t *testing.T) {
	n, s := pendingNode(phaseBefore), newStory()
	for range 20 {
		voteClock = voteClock.Add(time.Minute)
		applyVote(n, s, voteNone, 0, voteHelpful, 0, true, voteClock)
	}
	if n.Helpful != 0 || n.Status != nodePending {
		t.Fatalf("uncounted votes moved the node: %d %q", n.Helpful, n.Status)
	}
	// A counted vote changed to another kind takes its weight with it; an uncounted one takes nothing.
	applyVote(n, s, voteNone, 0, voteUnhelpful, 1, true, voteClock)
	applyVote(n, s, voteUnhelpful, 1, voteNoContext, 0, true, voteClock)
	if n.Unhelpful != 0 || n.NoContext != 0 {
		t.Fatalf("weights: unhelpful %d no-context %d", n.Unhelpful, n.NoContext)
	}
}

func TestVelocityBreakerHoldsNode(t *testing.T) {
	n, s := pendingNode(phaseAfter), newStory()
	at := t0
	// 14 uncounted helpful votes within the window: still pending.
	for range VelocityMaxHelpful - 1 {
		at = at.Add(5 * time.Second)
		if got := applyVote(n, s, voteNone, 0, voteHelpful, 0, true, at); got != transitionNone {
			t.Fatalf("early transition %q", got)
		}
	}
	// The 15th within 2 minutes holds it, even though it would also promote.
	n.Helpful = PromoteMinHelpful - 1
	at = at.Add(5 * time.Second)
	if got := applyVote(n, s, voteNone, 1, voteHelpful, 1, true, at); got != transitionFlagged || n.Status != nodeFlagged || s.PublishedNodeCount != 0 {
		t.Fatalf("breaker: %q %q published %d", got, n.Status, s.PublishedNodeCount)
	}
	// Held: more votes neither promote nor dismiss it.
	vote(n, s, voteHelpful, 10)
	vote(n, s, voteNoContext, 5)
	if n.Status != nodeFlagged {
		t.Fatalf("flagged node moved: %q", n.Status)
	}
}

func TestVelocityWindowSlides(t *testing.T) {
	n, s := pendingNode(phaseBefore), newStory()
	at := t0
	for range 40 {
		at = at.Add(10 * time.Second) // 12 per 2 minutes
		applyVote(n, s, voteNone, 0, voteHelpful, 0, true, at)
	}
	if n.Status != nodePending || len(n.RecentHelpfulAt) > VelocityMaxHelpful {
		t.Fatalf("slow steady votes tripped the breaker: %q window %d", n.Status, len(n.RecentHelpfulAt))
	}
}

func TestApplyReview(t *testing.T) {
	n, s := pendingNode(phaseAfter), newStory()
	n.Status, n.RecentHelpfulAt = nodeFlagged, []time.Time{t0}
	if ok, err := applyReview(n, s, ReviewPublish, t0); !ok || err != nil || n.Status != nodePublished || s.PublishedAfterCount != 1 || s.Status != storyVerified {
		t.Fatalf("publish: %v %v %q %+v", ok, err, n.Status, s)
	}
	if ok, _ := applyReview(n, s, ReviewPublish, t0); ok {
		t.Fatal("publishing twice changed something")
	}
	if ok, _ := applyReview(n, s, ReviewReject, t0); !ok || n.Status != nodeRejected || s.PublishedNodeCount != 0 || s.Status != storyDeveloping {
		t.Fatalf("reject: %q %+v", n.Status, s)
	}
	if ok, _ := applyReview(n, s, ReviewPending, t0); !ok || n.Status != nodePending || n.RecentHelpfulAt != nil {
		t.Fatalf("back to pending: %q", n.Status)
	}
	if _, err := applyReview(n, s, Review("nope"), t0); err == nil {
		t.Fatal("unknown review accepted")
	}
}
