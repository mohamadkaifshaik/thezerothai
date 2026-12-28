package stories

import (
	"strconv"
	"testing"
	"time"
)

func unlinkedNode(phase string) *nodeDoc {
	n := pendingNode(phase)
	n.SourceURL = ""
	return n
}

// A note without a source link needs a higher bar than one with it: 10 votes, 4/5 and 4 networks.
func TestUnlinkedNoteNeedsAHigherBar(t *testing.T) {
	cases := []struct {
		helpful, unhelpful int64
		want               bool
	}{
		{5, 0, false}, // enough with a link
		{9, 0, false},
		{10, 0, true},
		{12, 3, true},  // 12/15 = 0.8 exactly
		{12, 4, false}, // 0.75: enough with a link
	}
	for _, c := range cases {
		n := unlinkedNode(phaseBefore)
		n.Helpful, n.Unhelpful = c.helpful, c.unhelpful
		if got := promotable(n); got != c.want {
			t.Errorf("promotable(helpful=%d, unhelpful=%d) without a link = %v, want %v", c.helpful, c.unhelpful, got, c.want)
		}
	}
	n := unlinkedNode(phaseBefore)
	n.NetworksTracked, n.HelpfulNetworks = true, []string{"a", "b", "c"}
	if networksDiverse(n) {
		t.Error("three networks are enough for a note without a link")
	}
	if n.HelpfulNetworks = append(n.HelpfulNetworks, "d"); !networksDiverse(n) {
		t.Error("four networks are not enough for a note without a link")
	}
}

func TestUnlinkedNotePublishesAtTenthHelpful(t *testing.T) {
	n, s := unlinkedNode(phaseBefore), newStory()
	if got := vote(n, s, voteHelpful, 9); got != transitionNone || n.Status != nodePending {
		t.Fatalf("after 9 helpful: %q %q, want pending", got, n.Status)
	}
	if got := vote(n, s, voteHelpful, 1); got != transitionPromoted {
		t.Fatalf("10th helpful: %q, want promoted", got)
	}
}

// The burst half of the breaker measures the note's own quorum: a note without a link whose last 5 votes arrived together
// is not a burst promotion, one whose 10 did is.
func TestBurstUsesTheNotesOwnQuorum(t *testing.T) {
	n, s := unlinkedNode(phaseBefore), newStory()
	vote(n, s, voteHelpful, 5)
	now := voteClock.Add(time.Hour)
	var last transition
	for range 5 {
		last = applyVote(n, s, voteNone, 1, voteHelpful, 1, true, now)
	}
	if last != transitionPromoted {
		t.Fatalf("5 slow and 5 quick votes: %q, want promoted", last)
	}
	n, s = unlinkedNode(phaseBefore), newStory()
	for range 10 {
		last = applyVote(n, s, voteNone, 1, voteHelpful, 1, true, now)
	}
	if last != transitionFlagged || n.Status != nodeFlagged {
		t.Fatalf("10 votes at once: %q %q, want flagged", last, n.Status)
	}
}

// Only a note that says what happened later (or one with no reason, as before reasons existed) ends the story: "Outcome
// added" on a "Scam / Fake" or "Missing context" note would be false.
func TestOnlyAnOutcomeNoteVerifiesTheStory(t *testing.T) {
	for reason, want := range map[string]string{
		"": storyVerified, whyLaterUpdate: storyVerified,
		whyMissingContext: storyDeveloping, whyScamOrFake: storyDeveloping, whyOldClip: storyDeveloping,
	} {
		n, s := pendingNode(phaseAfter), newStory()
		n.Reason = reason
		vote(n, s, voteHelpful, 5)
		if s.Status != want || s.PublishedNodeCount != 1 {
			t.Errorf("reason %q: story %q, want %q", reason, s.Status, want)
		}
		// Leaving the timeline takes back exactly what publishing added.
		if _, err := applyReview(n, s, ReviewReject, t0); err != nil || s.PublishedAfterCount != 0 || s.PublishedNodeCount != 0 {
			t.Errorf("reason %q after a rejection: %+v %v", reason, s, err)
		}
	}
	n, s := pendingNode(phaseBefore), newStory()
	n.Reason = whyLaterUpdate // moved to BEFORE by hand
	vote(n, s, voteHelpful, 5)
	if s.Status != storyDeveloping {
		t.Errorf("a BEFORE note ended the story: %q", s.Status)
	}
}

func publishedNode(linked bool) *nodeDoc {
	n := pendingNode(phaseBefore)
	if !linked {
		n.SourceURL = ""
	}
	n.Status = nodePublished
	return n
}

// Points exist only while the note is published: 0 on submission, 10 (15 with a link) on publication, all of it back on a
// freeze, and awarded again when an operator republishes. Settling twice changes nothing.
func TestSettleAwardsAndReverses(t *testing.T) {
	for _, linked := range []bool{true, false} {
		want := int64(PointsHelpful)
		if linked {
			want = PointsHelpfulLinked
		}
		n, c := publishedNode(linked), &contributorDoc{}
		n.Status = nodePending
		if needsSettle(n) {
			t.Fatal("a submitted note earned something")
		}
		n.Status = nodePublished
		ev := settle(n, c, t0)
		if ev == nil || ev.Points != want || ev.UserID != n.AuthorID || ev.NodeID != n.ID || ev.StoryID != n.StoryID || ev.Seq != 1 {
			t.Fatalf("award: %+v", ev)
		}
		if c.All.Helpful != 1 || c.All.Points != want || c.Named != (tally{}) {
			t.Fatalf("totals after the award: %+v", c)
		}
		if needsSettle(n) || settle(n, c, t0) != nil || c.All.Points != want {
			t.Fatalf("a second settle changed the totals: %+v", c)
		}
		// Frozen by reports: undecided again, the points go back.
		n.Status, n.Frozen = nodePending, true
		if ev = settle(n, c, t0); ev == nil || ev.Points != -want || ev.Seq != 2 {
			t.Fatalf("reversal: %+v", ev)
		}
		if c.All.Helpful != 0 || c.All.NotHelpful != 0 || c.All.Points != 0 || len(c.Recent) != 0 {
			t.Fatalf("totals after the freeze: %+v", c)
		}
		n.Status, n.Frozen = nodePublished, false
		if ev = settle(n, c, t0); ev == nil || ev.Points != want || ev.Seq != 3 {
			t.Fatalf("republished: %+v", ev)
		}
		n.Status = nodeRejected
		if ev = settle(n, c, t0); ev == nil || ev.Points != -want {
			t.Fatalf("rejected: %+v", ev)
		}
		if c.All.Helpful != 0 || c.All.NotHelpful != 1 || c.All.Points != 0 {
			t.Fatalf("totals after the rejection: %+v", c)
		}
	}
}

// A pending note that is dismissed counts against accuracy, moves no points and so writes no ledger record.
func TestDismissedNoteCountsWithoutALedgerRecord(t *testing.T) {
	n, c := pendingNode(phaseBefore), &contributorDoc{}
	n.Status = nodeRejected
	if !needsSettle(n) || settle(n, c, t0) != nil || c.All.NotHelpful != 1 {
		t.Fatalf("dismissed: %+v", c)
	}
}

// A note rejected because its link was flagged as a scam later loses its points but is not held against its author.
func TestNeutralRejectionKeepsAccuracy(t *testing.T) {
	n, c := publishedNode(true), &contributorDoc{}
	settle(n, c, t0)
	n.Status, n.NeutralReject = nodeRejected, true
	if ev := settle(n, c, t0); ev == nil || ev.Points != -PointsHelpfulLinked || c.All.NotHelpful != 0 || c.All.Helpful != 0 {
		t.Fatalf("neutral rejection: %+v %+v", ev, c)
	}
}

// Only notes the author signed reach the public totals.
func TestNamedTotalsCountSignedNotesOnly(t *testing.T) {
	c := &contributorDoc{}
	anonymous, signed := publishedNode(true), publishedNode(false)
	signed.ID, signed.ShowAuthor = "1000000000000000002", true
	settle(anonymous, c, t0)
	settle(signed, c, t0)
	if c.All.Points != 25 || c.All.Helpful != 2 || c.Named.Points != 10 || c.Named.Helpful != 1 {
		t.Fatalf("totals: %+v", c)
	}
}

func TestTierBoundaries(t *testing.T) {
	cases := []struct {
		helpful, not int64
		want         string
	}{
		{2, 0, ""}, {3, 0, tierContributor}, {3, 1, tierContributor}, {3, 2, ""}, // 75 %, 60 %
		{7, 3, tierContributor}, // 70 % exactly
		{14, 0, tierContributor}, {15, 0, tierContextBuilder}, {16, 4, tierContextBuilder}, {16, 5, tierContributor},
		{49, 0, tierContextBuilder}, {50, 0, tierTrusted}, {66, 9, tierTrusted}, {66, 10, tierContextBuilder}, // 88 %, 86.8 %
	}
	for _, c := range cases {
		if got := tierFor(c.helpful, c.not); got != c.want {
			t.Errorf("tierFor(%d, %d) = %q, want %q", c.helpful, c.not, got, c.want)
		}
	}
}

func settleMany(c *contributorDoc, from int, helpful bool, times int) {
	for i := range times {
		n := publishedNode(true)
		n.ID = strconv.Itoa(from + i)
		if !helpful {
			n.Status = nodeRejected
		}
		settle(n, c, t0)
	}
}

// Fewer than 6 helpful notes in the last 10 pause the tier: it cannot rise (it can still fall), and the account may add 5
// notes a day instead of 20.
func TestGuardrailPausesTheTierAndTightensTheDay(t *testing.T) {
	c := &contributorDoc{}
	settleMany(c, 0, true, 14)
	settleMany(c, 100, false, 3)
	if c.All.Tier != tierContributor || c.paused() {
		t.Fatalf("7 of the last 10 helpful: %+v paused=%v", c.All, c.paused())
	}
	settleMany(c, 200, false, 2)
	if !c.paused() || len(c.Recent) != recentWindow {
		t.Fatalf("5 of the last 10 helpful: paused=%v recent=%d", c.paused(), len(c.Recent))
	}
	c.All = tally{Helpful: 100, NotHelpful: 2, Tier: tierContributor}
	settleMany(c, 300, true, 6) // 6 of 10 again: the pause ends and the tier catches up
	if c.paused() || c.All.Tier != tierTrusted {
		t.Fatalf("after recovering: paused=%v tier=%q", c.paused(), c.All.Tier)
	}
	settleMany(c, 400, false, 5)
	c.All = tally{Helpful: 100, NotHelpful: 2, Tier: tierContributor}
	c.retier()
	if c.All.Tier != tierContributor {
		t.Fatalf("a paused tier rose to %q", c.All.Tier)
	}
	c.All = tally{Helpful: 3, NotHelpful: 9, Tier: tierContributor}
	if c.retier(); c.All.Tier != "" {
		t.Fatalf("a paused tier did not fall: %q", c.All.Tier)
	}

	for i := range GuardedNodesPerDay {
		if err := c.countAdd(t0); err != nil {
			t.Fatalf("note %d of the day: %v", i+1, err)
		}
	}
	if err := c.countAdd(t0); !hasReason(err, reasonDailyLimit) {
		t.Fatalf("one note too many: %v", err)
	}
	if err := c.countAdd(t0.Add(24 * time.Hour)); err != nil {
		t.Fatalf("the next day: %v", err)
	}
	free := &contributorDoc{}
	for range GuardedNodesPerDay + 1 {
		if err := free.countAdd(t0); err != nil {
			t.Fatalf("an account without the guardrail: %v", err)
		}
	}
}

// Each milestone is told once and only the highest one crossed; a total that later stands still tells nothing.
func TestMilestones(t *testing.T) {
	c := &contributorDoc{}
	for _, step := range []struct{ add, want int64 }{{9, 0}, {1, 10}, {5, 0}, {300, 250}, {1, 0}, {20_000, 10_000}, {90_000, 0}} {
		if got := c.credit(step.add, false); got != step.want {
			t.Fatalf("+%d people (now %d): milestone %d, want %d", step.add, c.All.PeopleHelped, got, step.want)
		}
	}
	if c.Named.PeopleHelped != 0 {
		t.Fatal("anonymous notes reached the public total")
	}
}
