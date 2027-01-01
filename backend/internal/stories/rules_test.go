package stories

import (
	"strconv"
	"testing"
	"time"
)

var t0 = time.Date(2026, 12, 1, 10, 0, 0, 0, time.UTC)

func pendingNode(phase string) *nodeDoc {
	return &nodeDoc{ID: "1000000000000000001", StoryID: "2000000000000000001", AuthorID: "author", Phase: phase, Status: nodePending,
		SourceURL: "https://news.example.com/bridge"}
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
		{2, 0, false}, // below the minimum
		{3, 0, true},  // the minimum, ratio 1
		{3, 1, true},  // 3/4 = 0.75 exactly
		{6, 2, true},  // 6/8
		{5, 2, false}, // 5/7 < 0.75
		{9, 3, true},  // 9/12 = 0.75
		{9, 4, false}, // 9/13 < 0.75
		{100, 34, false},
	}
	for _, c := range cases {
		n := &nodeDoc{Helpful: c.helpful, Unhelpful: c.unhelpful, SourceURL: "https://news.example.com/bridge"}
		if got := promotable(n); got != c.want {
			t.Errorf("promotable(helpful=%d, unhelpful=%d) = %v, want %v", c.helpful, c.unhelpful, got, c.want)
		}
	}
}

func TestVotePromotesAtThirdHelpful(t *testing.T) {
	n, s := pendingNode(phaseBefore), newStory()
	if got := vote(n, s, voteHelpful, 2); got != transitionNone || n.Status != nodePending {
		t.Fatalf("after 2 helpful: transition %q status %q, want pending", got, n.Status)
	}
	if got := vote(n, s, voteHelpful, 1); got != transitionPromoted {
		t.Fatalf("3rd helpful: transition %q, want promoted", got)
	}
	if n.Status != nodePublished || s.PublishedNodeCount != 1 || s.Status != storyDeveloping {
		t.Fatalf("after promotion: node %q, story count %d status %q", n.Status, s.PublishedNodeCount, s.Status)
	}
	// A few votes against it move counters only.
	if got := vote(n, s, voteUnhelpful, 2); got != transitionNone || n.Status != nodePublished || s.PublishedNodeCount != 1 {
		t.Fatalf("votes after publication changed state: %q %q %d", got, n.Status, s.PublishedNodeCount)
	}
}

// Raters take down what raters published, with nobody else involved, and can put it back.
func TestUnhelpfulVotesWithdrawAPublishedNode(t *testing.T) {
	n, s := pendingNode(phaseAfter), newStory()
	vote(n, s, voteHelpful, 3)
	if got := vote(n, s, voteUnhelpful, 3); got != transitionWithdrawn || n.Status != nodePending || n.Frozen {
		t.Fatalf("3 against 3: %q %q frozen %v, want withdrawn", got, n.Status, n.Frozen)
	}
	if s.PublishedNodeCount != 0 || s.PublishedAfterCount != 0 || s.Status != storyDeveloping {
		t.Fatalf("story after withdrawal: %+v", s)
	}
	if got := vote(n, s, voteHelpful, 6); got != transitionPromoted || s.PublishedNodeCount != 1 { // 9/12 = 0.75
		t.Fatalf("9 against 3: %q published %d, want promoted again", got, s.PublishedNodeCount)
	}
	// A note many people found helpful stays: the votes against it have to match them.
	n.Helpful = 40
	if got := vote(n, s, voteUnhelpful, 30); got != transitionNone || n.Status != nodePublished {
		t.Fatalf("33 against 40: %q %q, want published", got, n.Status)
	}
}

// Helpful voters who all changed their minds dismiss the note at once: it does not wait for one more vote.
func TestChangedMindsDismissAPublishedNode(t *testing.T) {
	n, s := pendingNode(phaseBefore), newStory()
	vote(n, s, voteHelpful, 3)
	var last transition
	for range 3 {
		voteClock = voteClock.Add(time.Minute)
		last = applyVote(n, s, voteHelpful, 1, voteUnhelpful, 1, false, voteClock)
	}
	if last != transitionDismissed || n.Status != nodeRejected || s.PublishedNodeCount != 0 || s.RejectedCount != 1 {
		t.Fatalf("0 helpful, 3 against: %q %q %+v", last, n.Status, s)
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

// report applies one counted report from network "net-<i%2>" (so any two reports come from two networks).
func report(n *nodeDoc, s *storyDoc, i int) transition {
	return applyReport(n, s, "net-"+string(rune('a'+i%2)), t0)
}

func TestReportsFreezePublishedNode(t *testing.T) {
	n, s := pendingNode(phaseAfter), newStory()
	vote(n, s, voteHelpful, 5)
	for i := range 2 {
		if got := report(n, s, i); got != transitionNone {
			t.Fatalf("report %d froze early", i+1)
		}
	}
	if got := report(n, s, 2); got != transitionFrozen {
		t.Fatalf("3rd report: %q, want frozen", got)
	}
	if n.Status != nodePending || !n.Frozen || s.PublishedNodeCount != 0 || s.PublishedAfterCount != 0 || s.Status != storyDisputed {
		t.Fatalf("after freeze: node %q frozen %v, story %d/%d %q", n.Status, n.Frozen, s.PublishedNodeCount, s.PublishedAfterCount, s.Status)
	}
	// It comes back only once helpful votes outweigh the reports: 3 reports weigh as much as 12 votes.
	if got := vote(n, s, voteHelpful, 7); got != transitionNone || n.Status != nodePending || s.Status != storyDisputed {
		t.Fatalf("12 helpful against 3 reports: %q %q story %q, want frozen", got, n.Status, s.Status)
	}
	if got := vote(n, s, voteHelpful, 1); got != transitionPromoted || n.Frozen || s.FrozenCount != 0 || s.Status != storyVerified {
		t.Fatalf("13 helpful against 3 reports: %q frozen %v count %d story %q, want published", got, n.Frozen, s.FrozenCount, s.Status)
	}
}

// Votes end a dispute the other way too, and so do reports that outnumber the helpful votes.
func TestAFrozenNodeIsDismissedByRatings(t *testing.T) {
	n, s := pendingNode(phaseBefore), newStory()
	vote(n, s, voteHelpful, 3)
	for i := range 3 {
		report(n, s, i)
	}
	if got := vote(n, s, voteNoContext, 6); got != transitionDismissed || n.Frozen || s.FrozenCount != 0 || s.Status != storyDeveloping {
		t.Fatalf("votes: %q frozen %v story %+v", got, n.Frozen, s)
	}
	n, s = pendingNode(phaseBefore), newStory()
	vote(n, s, voteHelpful, 3)
	for i := range 3 {
		report(n, s, i)
	}
	if got := report(n, s, 3); got != transitionDismissed || n.Status != nodeRejected || s.FrozenCount != 0 || s.RejectedCount != 1 {
		t.Fatalf("4 reports against 3 helpful: %q %q %+v", got, n.Status, s)
	}
}

// A node many people found helpful is not frozen by a handful of reports: it takes one report per 4 helpful votes.
func TestReportFreezeIsProportional(t *testing.T) {
	n, s := pendingNode(phaseAfter), newStory()
	vote(n, s, voteHelpful, 5)
	n.Helpful = 500 // a widely rated note
	for i := range 124 {
		if got := report(n, s, i); got != transitionNone {
			t.Fatalf("report %d froze a note with 500 helpful votes", i+1)
		}
	}
	if got := report(n, s, 124); got != transitionFrozen || s.Status != storyDisputed {
		t.Fatalf("125th report (ceil(500/4)): %q %q, want frozen", got, s.Status)
	}
}

// Reports from one network never freeze a node, however many.
func TestReportFreezeNeedsTwoNetworks(t *testing.T) {
	n, s := pendingNode(phaseBefore), newStory()
	vote(n, s, voteHelpful, 5)
	for range 10 {
		if got := applyReport(n, s, "net-a", t0); got != transitionNone {
			t.Fatalf("one network froze the node: %q", got)
		}
	}
	// Unknown networks count as reports but not toward diversity.
	applyReport(n, s, "", t0)
	if n.Status != nodePublished {
		t.Fatalf("status %q, want published", n.Status)
	}
	if got := applyReport(n, s, "net-b", t0); got != transitionFrozen {
		t.Fatalf("second network: %q, want frozen", got)
	}
	if len(n.ReportNetworks) != 2 {
		t.Fatalf("networks %v", n.ReportNetworks)
	}
}

// A story stays DISPUTED while any frozen node waits, even when another node is promoted meanwhile; an operator's
// decision on the last frozen node settles it.
func TestDisputedUntilEveryFrozenNodeSettles(t *testing.T) {
	a, b, s := pendingNode(phaseAfter), pendingNode(phaseBefore), newStory()
	b.ID = "n-b"
	vote(a, s, voteHelpful, 5)
	for i := range FreezeMinReports {
		report(a, s, i)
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

// An abusive note in review goes once 3 people on 2 networks report it, unless as many found it helpful.
func TestReportsDismissAPendingNode(t *testing.T) {
	n, s := pendingNode(phaseBefore), newStory()
	for range 5 {
		applyReport(n, s, "net-a", t0)
	}
	if n.Status != nodePending || n.Frozen {
		t.Fatalf("one network: %q frozen %v", n.Status, n.Frozen)
	}
	if got := applyReport(n, s, "net-b", t0); got != transitionDismissed || n.Status != nodeRejected || s.Status != storyDeveloping {
		t.Fatalf("two networks: %q %q", got, n.Status)
	}
	n, s = pendingNode(phaseBefore), newStory()
	n.Helpful = 3
	for i := range 3 {
		report(n, s, i)
	}
	if n.Status != nodePending {
		t.Fatalf("3 reports against 3 helpful: %q, want pending", n.Status)
	}
}

func TestScamStatusIsSticky(t *testing.T) {
	n, s := pendingNode(phaseAfter), newStory()
	s.Status = storyScam
	vote(n, s, voteHelpful, 5)
	// Full Story audit P1-2: votes never publish a note inside a scam warning (the warning is the operators' word).
	if s.Status != storyScam || s.PublishedNodeCount != 0 || n.Status != nodePending {
		t.Fatalf("votes published a note in a scam story: story %q %d node %q", s.Status, s.PublishedNodeCount, n.Status)
	}
	for i := range 3 {
		report(n, s, i)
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
	// 15 uncounted helpful votes within the window (throwaway accounts) leave the node pending: they never enter it.
	for range VelocityMaxHelpful {
		at = at.Add(5 * time.Second)
		if got := applyVote(n, s, voteNone, 0, voteHelpful, 0, true, at); got != transitionNone {
			t.Fatalf("uncounted votes moved the node: %q", got)
		}
	}
	if n.Status != nodePending || len(n.RecentHelpfulAt) != 0 {
		t.Fatalf("uncounted burst: %q window %d", n.Status, len(n.RecentHelpfulAt))
	}
	// 15 counted helpful votes within 2 minutes: the quorum arrived in a burst, so the breaker holds it instead of
	// promoting it.
	var last transition
	for range VelocityMaxHelpful {
		at = at.Add(5 * time.Second)
		if got := applyVote(n, s, voteNone, 1, voteHelpful, 1, true, at); got != transitionNone {
			last = got
		}
	}
	if last != transitionFlagged || n.Status != nodeFlagged || s.PublishedNodeCount != 0 {
		t.Fatalf("breaker: %q %q published %d", last, n.Status, s.PublishedNodeCount)
	}
	// Held: more votes count but neither promote nor dismiss it.
	vote(n, s, voteHelpful, 10)
	vote(n, s, voteNoContext, 5)
	if n.Status != nodeFlagged || n.NoContext != 5 {
		t.Fatalf("flagged node moved: %q", n.Status)
	}
	// An hour after the last vote the usual rules settle it, with nobody asked.
	last = settleDue(n, s, n.UpdatedAt.Add(HoldFor-time.Second))
	if last != transitionNone || n.Status != nodeFlagged {
		t.Fatalf("settled early: %q %q", last, n.Status)
	}
	if last = settleDue(n, s, n.UpdatedAt.Add(HoldFor)); last != transitionPromoted || n.Status != nodePublished || s.PublishedNodeCount != 1 {
		t.Fatalf("after the hold: %q %q", last, n.Status)
	}
}

// What the Settler does with the other notes that wait.
func TestSettleDue(t *testing.T) {
	at := t0.Add(FrozenFor)
	held := func(helpful, against int64) *nodeDoc {
		n := pendingNode(phaseBefore)
		n.Status, n.Helpful, n.Unhelpful, n.UpdatedAt, n.RecentHelpfulAt = nodeFlagged, helpful, against, t0, []time.Time{t0}
		return n
	}
	n, s := held(1, 4), newStory()
	if got := settleDue(n, s, at); got != transitionDismissed || n.Status != nodeRejected {
		t.Errorf("a burst people voted down: %q %q", got, n.Status)
	}
	n, s = held(6, 4), newStory()
	if got := settleDue(n, s, at); got != transitionReleased || n.Status != nodePending || n.RecentHelpfulAt != nil || !n.UpdatedAt.Equal(at) {
		t.Errorf("a burst people disagree on: %q %q", got, n.Status)
	}
	n, s = pendingNode(phaseBefore), newStory()
	vote(n, s, voteHelpful, 3)
	for i := range 3 {
		report(n, s, i)
	}
	if got := settleDue(n, s, n.UpdatedAt.Add(FrozenFor-time.Second)); got != transitionNone || s.Status != storyDisputed {
		t.Errorf("a dispute ended early: %q %q", got, s.Status)
	}
	if got := settleDue(n, s, n.UpdatedAt.Add(FrozenFor)); got != transitionDismissed || s.FrozenCount != 0 || s.Status != storyDeveloping {
		t.Errorf("a dispute nobody rated for a week: %q %+v", got, s)
	}
	n, s = pendingNode(phaseBefore), newStory()
	if got := settleDue(n, s, at); got != transitionNone {
		t.Errorf("an ordinary note in review: %q", got)
	}
}

// The breaker also trips on VelocityMaxHelpful counted votes on a node the ratio holds back from promotion.
func TestVelocityBreakerWithoutPromotion(t *testing.T) {
	n, s := pendingNode(phaseBefore), newStory()
	n.Helpful, n.Unhelpful = 30, 40 // the ratio keeps it from promoting, and it is not dismissable either
	at := t0
	var last transition
	for range VelocityMaxHelpful {
		at = at.Add(5 * time.Second)
		last = applyVote(n, s, voteNone, 1, voteHelpful, 1, true, at)
	}
	if last != transitionFlagged || n.Status != nodeFlagged {
		t.Fatalf("breaker: %q %q", last, n.Status)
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

// An unreviewed title (written by whoever started the story) never reaches the wire, even once a note is published;
// an operator's approval, or a scam warning, shows it.
func TestTitleNeedsApproval(t *testing.T) {
	s := &storyDoc{ID: "2000000000000000001", Title: "Staged hoax by @x", Status: storyVerified, PublishedNodeCount: 2}
	if got := summaryToWire(s).GetTitle(); got != "" {
		t.Fatalf("unapproved title on the wire: %q", got)
	}
	s.TitleApproved = true
	if got := summaryToWire(s).GetTitle(); got != s.Title {
		t.Fatalf("approved title: %q", got)
	}
	scam := &storyDoc{ID: "2000000000000000002", Title: "Fake giveaway", Status: storyScam}
	if got := summaryToWire(scam).GetTitle(); got != "Fake giveaway" {
		t.Fatalf("scam title: %q", got)
	}
}

// A vote or report that moves nothing (weight 0) leaves the hot node doc unwritten; a counted one writes it.
func TestNodeMovedOnlyWhenCounted(t *testing.T) {
	n, s := pendingNode(phaseBefore), newStory()
	st := voteState{Node: n, Story: s}
	in := voteInput{UID: "voter", NodeID: n.ID, Vote: voteHelpful, Eligible: false, Now: t0}
	res, changed, err := decideVote(in, st)
	if err != nil || !changed {
		t.Fatalf("uncounted vote: changed %v err %v (the vote doc is still written)", changed, err)
	}
	if nodeMoved(n, res.Node) {
		t.Fatalf("an uncounted vote moved the node: %+v", res.Node)
	}
	rep, _, _ := decideReport(in, st)
	if nodeMoved(n, rep.Node) {
		t.Fatal("an uncounted report moved the node")
	}
	in.Eligible = true
	res, _, _ = decideVote(in, st)
	if !nodeMoved(n, res.Node) {
		t.Fatal("a counted vote did not move the node")
	}
}

// Unhelpful votes count toward dismissal: a note almost everyone rates unhelpful does not wait forever.
func TestUnhelpfulVotesDismiss(t *testing.T) {
	n, s := pendingNode(phaseBefore), newStory()
	if got := vote(n, s, voteUnhelpful, 3); got != transitionDismissed || n.Status != nodeRejected {
		t.Fatalf("3 unhelpful, 0 helpful: %q %q", got, n.Status)
	}
	m, s2 := pendingNode(phaseBefore), newStory()
	vote(m, s2, voteHelpful, 2)
	if got := vote(m, s2, voteUnhelpful, 3); got == transitionDismissed {
		t.Fatal("3 unhelpful against 2 helpful dismissed the note")
	}
}

// Full Story audit P2-7: a pending note that reports would freeze the moment it published waits until more people find
// it helpful than the reports weigh.
func TestPendingReportsHoldPromotion(t *testing.T) {
	n, s := pendingNode(phaseAfter), newStory()
	vote(n, s, voteHelpful, 2)
	report(n, s, 0)
	report(n, s, 1)
	n.Reports = 3 // a third report, by a changed mind about nothing else
	if got := vote(n, s, voteHelpful, 10); got != transitionNone || n.Status != nodePending || s.PublishedNodeCount != 0 {
		t.Fatalf("12 helpful against 3 reports: %q %q published %d, want pending", got, n.Status, s.PublishedNodeCount)
	}
	if got := vote(n, s, voteHelpful, 1); got != transitionPromoted {
		t.Fatalf("13 helpful against 3 reports: %q, want promoted", got)
	}
}

// Full Story audit P1-1: once votes carry networks, a quorum from fewer than PromoteMinNetworks networks waits.
func TestPromotionNeedsDiverseNetworks(t *testing.T) {
	n, s := pendingNode(phaseAfter), newStory()
	at := t0
	cast := func(i int, network string) transition {
		at = at.Add(time.Minute)
		in := voteInput{UID: "voter-" + strconv.Itoa(i), NodeID: n.ID, Vote: voteHelpful, Eligible: true, SubnetHash: network, Now: at}
		res, _, err := decideVote(in, voteState{Node: n, Story: s})
		if err != nil {
			t.Fatal(err)
		}
		*n, *s = *res.Node, *res.Story
		return res.Transition
	}
	for i := range PromoteMinHelpful {
		if got := cast(i, "net-0"); got == transitionPromoted {
			t.Fatalf("vote %d promoted a quorum from one network", i+1)
		}
	}
	if n.Status != nodePending || !n.NetworksTracked || len(n.HelpfulNetworks) != 1 {
		t.Fatalf("after one network: %q tracked %v %v", n.Status, n.NetworksTracked, n.HelpfulNetworks)
	}
	if got := cast(PromoteMinHelpful, "net-1"); got != transitionPromoted || s.PublishedNodeCount != 1 {
		t.Fatalf("a second network: %q, want promoted", got)
	}
}

// One person with several accounts: helpful votes from the network the note came from are recorded, never counted. Votes
// against it from there do count, they gain its author nothing.
func TestVotesFromTheAuthorsNetwork(t *testing.T) {
	n, s := pendingNode(phaseBefore), newStory()
	n.AuthorNetwork = "home"
	for i, c := range []struct {
		vote, network string
		want          int64
	}{{voteHelpful, "home", 0}, {voteUnhelpful, "home", 1}, {voteHelpful, "elsewhere", 1}, {voteHelpful, "", 1}} {
		in := voteInput{UID: "voter-" + strconv.Itoa(i), NodeID: n.ID, Vote: c.vote, Eligible: true, SubnetHash: c.network, Now: t0}
		if got := voteWeight(in, voteState{Node: n, Story: s}); got != c.want {
			t.Errorf("%s from %q weighs %d, want %d", c.vote, c.network, got, c.want)
		}
	}
}

// The note under a post is the published one most people found helpful, and never one that came down.
func TestLeadNoteFollowsThePublishedNotes(t *testing.T) {
	a, b, s := pendingNode(phaseBefore), pendingNode(phaseAfter), newStory()
	a.ID, a.Summary, a.Reason, b.ID, b.Summary = "n-a", "first", whyOldClip, "n-b", "second"
	all := []*nodeDoc{a, b}
	cast := func(n *nodeDoc, v string, times int) {
		for range times {
			vote(n, s, v, 1)
			if trackLead(s, n) {
				s.Lead = bestLead(all, n.ID)
			}
		}
	}
	lead := func() string {
		if s.Lead == nil {
			return ""
		}
		return s.Lead.Summary
	}
	cast(a, voteHelpful, 2)
	if lead() != "" {
		t.Fatalf("a note in review leads: %q", lead())
	}
	cast(a, voteHelpful, 1)
	cast(b, voteHelpful, 3)
	if lead() != "first" || s.Lead.Reason != whyOldClip || s.Lead.SourceDomain != "example.com" {
		t.Fatalf("lead %+v, want the first of equals", s.Lead)
	}
	cast(b, voteHelpful, 1)
	if lead() != "second" || s.Lead.Helpful != 4 {
		t.Fatalf("lead %+v, want the more helpful one", s.Lead)
	}
	cast(b, voteUnhelpful, 4)
	if b.Status != nodePending || lead() != "first" {
		t.Fatalf("withdrawn %q, lead %q, want the one still published", b.Status, lead())
	}
	s.Status = storyScam
	if got := summaryToWire(s).GetLeadNote(); got != nil {
		t.Fatalf("a scam warning shows a community note: %v", got)
	}
	s.Status = storyDeveloping
	removeNode(a, s, t0)
	a.Status = nodeRejected
	if trackLead(s, a); s.Lead != nil || summaryToWire(s).GetLeadNote() != nil {
		t.Fatalf("an erased note still leads: %+v", s.Lead)
	}
}

// Full Story audit P2-2: a dismissed note frees its live slot, so junk notes cannot fill a story; every note ever
// added is still bounded by MaxNodesEver.
func TestDismissedNotesFreeTheirSlot(t *testing.T) {
	n, s := pendingNode(phaseBefore), newStory()
	vote(n, s, voteNoContext, DismissMinNoContext)
	if n.Status != nodeRejected || s.RejectedCount != 1 {
		t.Fatalf("dismissal: %q rejected %d", n.Status, s.RejectedCount)
	}
	in := addInput{UID: "late", PostID: "3000000000000000001", Phase: phaseBefore, NewNodeID: "4000000000000000001", Now: t0}
	full := &storyDoc{ID: s.ID, Status: storyDeveloping, NodeCount: MaxNodesPerStory}
	if _, err := decideAdd(in, "POST", s.ID, full, nil); err == nil {
		t.Fatal("a full story took a note")
	}
	full.RejectedCount = 1
	if _, err := decideAdd(in, "POST", s.ID, full, nil); err != nil {
		t.Fatalf("a dismissed note's slot was not freed: %v", err)
	}
	full.NodeCount, full.RejectedCount = MaxNodesEver, MaxNodesEver-1
	if _, err := decideAdd(in, "POST", s.ID, full, nil); err == nil {
		t.Fatal("a story past MaxNodesEver took a note")
	}
	// An operator putting a rejected note back takes its slot again.
	if _, err := applyReview(n, s, ReviewPending, t0); err != nil || s.RejectedCount != 0 {
		t.Fatalf("review: %v rejected %d", err, s.RejectedCount)
	}
}
