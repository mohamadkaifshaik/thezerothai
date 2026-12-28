package stories

import (
	"slices"
	"strconv"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
)

// Contributor recognition. Only helpfulness counts: a note earns context points while it is PUBLISHED, never for being
// submitted, and only the votes that already move the state machine (rules.go: earned, one per device, at most three per
// network, below the velocity breaker) can publish it. The rules here are pure; the repository runs them in the
// transaction that moved the note. They run whether or not FEATURE_STORY_REWARDS is on: the flag decides who sees the
// numbers, so turning it on later shows the true history.

// RewardsFlagName is the wire name of FEATURE_STORY_REWARDS: who sees contributor stats, tiers and milestones.
const RewardsFlagName = "story_rewards"

const (
	// PointsHelpful and PointsHelpfulLinked are what a published note holds, without and with a source link.
	PointsHelpful       = 10
	PointsHelpfulLinked = 15
	// AccuracyShownAt is the rated notes an account needs before its accuracy is shown (1 of 1 is not "100 %").
	AccuracyShownAt = 5
	// recentWindow and GuardMinPercent are the guardrail: with fewer than 60 % of the last 10 rated notes helpful, the tier
	// cannot rise and the account may add GuardedNodesPerDay notes a day.
	recentWindow       = 10
	GuardMinPercent    = 60
	GuardedNodesPerDay = 5
)

// Stored tiers ("" for none) and note outcomes ("" while undecided).
const (
	tierContributor    = "contributor"
	tierContextBuilder = "context_builder"
	tierTrusted        = "trusted_contributor"

	outcomeHelpful    = "helpful"
	outcomeNotHelpful = "not_helpful"
)

// tierRule is what a tier takes: helpful notes and helpful / (helpful + not helpful) in percent.
type tierRule struct {
	tier            string
	helpful, acc100 int64
}

// tierRules is lowest first.
var tierRules = []tierRule{{tierContributor, 3, 70}, {tierContextBuilder, 15, 80}, {tierTrusted, 50, 88}}

// ImpactMilestones are the people-helped totals that send a notification, lowest first. Nothing in between does.
var ImpactMilestones = []int64{10, 50, 250, 1_000, 10_000}

// tierRank orders the tiers (0 for none).
func tierRank(tier string) int {
	return slices.IndexFunc(tierRules, func(r tierRule) bool { return r.tier == tier }) + 1
}

// tierFor is the highest tier whose count and accuracy are both met.
func tierFor(helpful, notHelpful int64) string {
	tier := ""
	for _, r := range tierRules {
		if helpful >= r.helpful && helpful*100 >= (helpful+notHelpful)*r.acc100 {
			tier = r.tier
		}
	}
	return tier
}

// tally is one set of totals.
type tally struct {
	Helpful      int64  `firestore:"helpful"`
	NotHelpful   int64  `firestore:"notHelpful"`
	Points       int64  `firestore:"points"`
	PeopleHelped int64  `firestore:"peopleHelped"`
	Tier         string `firestore:"tier,omitempty"`
}

// accuracy is helpful / rated in whole percent, rounded down (0 without a rated note).
func (t tally) accuracy() int64 {
	rated := t.Helpful + t.NotHelpful
	if rated == 0 {
		return 0
	}
	return t.Helpful * 100 / rated
}

// ratedNote is one entry of contributorDoc.Recent.
type ratedNote struct {
	NodeID  string `firestore:"nodeId"`
	Helpful bool   `firestore:"helpful"`
}

// contributorDoc is storyContributors/{uid}: an account's running totals.
type contributorDoc struct {
	// All counts every note and is shown to the account only. Named counts the notes it signed (nodeDoc.ShowAuthor) and is
	// what others see: a public number that moved with an anonymous note would give its author away.
	All   tally `firestore:"all"`
	Named tally `firestore:"named"`
	// Recent is the latest rated notes, newest last, at most recentWindow.
	Recent []ratedNote `firestore:"recent,omitempty"`
	// LastMilestone is the highest ImpactMilestones entry already told.
	LastMilestone int64 `firestore:"lastMilestone,omitempty"`
	// Added is every note the account ever added; AddedOnDay those of Day (an IST day).
	Added      int64     `firestore:"added"`
	Day        string    `firestore:"day,omitempty"`
	AddedOnDay int64     `firestore:"addedOnDay,omitempty"`
	UpdatedAt  time.Time `firestore:"updatedAt"`
}

// rewardEventDoc is storyRewardEvents/{nodeId}_{seq}: one award (points above 0) or reversal (below 0). Append-only.
type rewardEventDoc struct {
	UserID    string    `firestore:"userId"`
	StoryID   string    `firestore:"storyId"`
	NodeID    string    `firestore:"nodeId"`
	Seq       int64     `firestore:"seq"`
	Points    int64     `firestore:"points"`
	CreatedAt time.Time `firestore:"createdAt"`
}

func (e *rewardEventDoc) id() string { return e.NodeID + "_" + strconv.FormatInt(e.Seq, 10) }

// deserved is what n's status makes it worth: published is helpful and holds points, rejected (by votes or an operator)
// is not helpful, and anything still open (pending, held, frozen) is undecided.
func deserved(n *nodeDoc) (outcome string, points int64) {
	switch {
	case n.Status == nodePublished && n.SourceURL != "":
		return outcomeHelpful, PointsHelpfulLinked
	case n.Status == nodePublished:
		return outcomeHelpful, PointsHelpful
	case n.Status == nodeRejected && !n.NeutralReject:
		return outcomeNotHelpful, 0
	}
	return "", 0
}

// needsSettle reports whether n's status changed what its author's totals should say.
func needsSettle(n *nodeDoc) bool {
	outcome, points := deserved(n)
	return n.AuthorID != "" && (n.Outcome != outcome || n.RewardPoints != points)
}

// settle moves n's author's totals c to what n deserves now and answers the ledger record to append (nil when no points
// moved). n remembers what it was settled as, so settling again changes nothing.
func settle(n *nodeDoc, c *contributorDoc, now time.Time) *rewardEventDoc {
	if !needsSettle(n) {
		return nil
	}
	outcome, points := deserved(n)
	delta := points - n.RewardPoints
	c.move(n, n.Outcome, -1)
	c.move(n, outcome, +1)
	c.All.Points = max(c.All.Points+delta, 0)
	if n.ShowAuthor {
		c.Named.Points = max(c.Named.Points+delta, 0)
	}
	c.retier()
	c.UpdatedAt = now
	n.Outcome, n.RewardPoints = outcome, points
	if delta == 0 {
		return nil
	}
	n.RewardSeq++
	return &rewardEventDoc{UserID: n.AuthorID, StoryID: n.StoryID, NodeID: n.ID, Seq: n.RewardSeq, Points: delta, CreatedAt: now}
}

// move counts one outcome of n in (by +1) or out (by -1) of the totals and the recent window.
func (c *contributorDoc) move(n *nodeDoc, outcome string, by int64) {
	if outcome == "" {
		return
	}
	for _, t := range []*tally{&c.All, &c.Named} {
		if t == &c.Named && !n.ShowAuthor {
			continue
		}
		if outcome == outcomeHelpful {
			t.Helpful = max(t.Helpful+by, 0)
		} else {
			t.NotHelpful = max(t.NotHelpful+by, 0)
		}
	}
	c.Recent = slices.DeleteFunc(slices.Clone(c.Recent), func(r ratedNote) bool { return r.NodeID == n.ID })
	if by > 0 {
		c.Recent = append(c.Recent, ratedNote{NodeID: n.ID, Helpful: outcome == outcomeHelpful})
		if extra := len(c.Recent) - recentWindow; extra > 0 {
			c.Recent = c.Recent[extra:]
		}
	}
}

// paused is the guardrail: a full recent window with fewer than GuardMinPercent of it helpful.
func (c *contributorDoc) paused() bool {
	helpful := 0
	for _, r := range c.Recent {
		if r.Helpful {
			helpful++
		}
	}
	return len(c.Recent) >= recentWindow && helpful*100 < len(c.Recent)*GuardMinPercent
}

// retier recomputes both tiers. While the guardrail is on a tier may fall but never rises.
func (c *contributorDoc) retier() {
	paused := c.paused()
	for _, t := range []*tally{&c.All, &c.Named} {
		if next := tierFor(t.Helpful, t.NotHelpful); !paused || tierRank(next) < tierRank(t.Tier) {
			t.Tier = next
		}
	}
}

// countAdd counts one more note of the account today, or refuses it: an account the guardrail holds may add
// GuardedNodesPerDay a day. Everyone else has only the daily call cap (STORY_NODES_ADDED_PER_DAY).
func (c *contributorDoc) countAdd(now time.Time) error {
	if day := quota.TodayAt(now); c.Day != day {
		c.Day, c.AddedOnDay = day, 0
	}
	if c.paused() && c.AddedOnDay >= GuardedNodesPerDay {
		return precondition(reasonDailyLimit, "you've reached today's limit for adding context")
	}
	c.Added++
	c.AddedOnDay++
	c.UpdatedAt = now
	return nil
}

// credit adds people who opened a timeline showing the account's notes (named: at least one of them is signed) and
// answers the milestone to tell, the highest one newly reached (0 for none). People helped never goes down: a note taken
// back later did help the people who read it.
func (c *contributorDoc) credit(people int64, named bool) int64 {
	c.All.PeopleHelped += people
	if named {
		c.Named.PeopleHelped += people
	}
	reached := int64(0)
	for _, m := range ImpactMilestones {
		if c.All.PeopleHelped >= m {
			reached = m
		}
	}
	if reached <= c.LastMilestone {
		return 0
	}
	c.LastMilestone = reached
	return reached
}
