package stories

import (
	"slices"
	"time"
)

// Stored enum values (the docs keep lower-case strings; the wire enums are mapped in convert.go).
const (
	phaseBefore = "before"
	phaseAfter  = "after"

	nodePending   = "pending"
	nodePublished = "published"
	nodeRejected  = "rejected"
	// nodeFlagged is FLAGGED_FOR_REVIEW: the velocity circuit breaker held the node. Votes still move its counters but never
	// promote or dismiss it; the Settler does, once it was held for HoldFor (or an operator, Operator.ReviewNode).
	nodeFlagged = "flagged_for_review"

	storyDeveloping = "developing"
	storyVerified   = "verified"
	storyDisputed   = "disputed"
	// storyScam is set by operators only (Operator.MarkScam); votes and reports never move a story into or out of it.
	storyScam = "scam_warning"

	typeEvent = "event"
	typeClaim = "claim"

	// Why a note was added (nodeDoc.Reason; "" for a note with none).
	whyMissingContext = "missing_context"
	whyOldClip        = "old_clip"
	whyMisleading     = "misleading"
	whyEditedOrAI     = "edited_or_ai"
	whyScamOrFake     = "scam_or_fake"
	whyLaterUpdate    = "later_update"

	voteNone      = ""
	voteHelpful   = "helpful"
	voteUnhelpful = "unhelpful"
	voteNoContext = "no_context_needed"
)

// storyDoc is stories/{storyId}.
type storyDoc struct {
	ID    string `firestore:"-"`
	Title string `firestore:"title"`
	// TitleApproved is set by an operator (opsctl story title) or by MarkScam: until then the title, written by whoever
	// started the story, is never on the wire and posts show a neutral "Full Story" label.
	TitleApproved bool   `firestore:"titleApproved,omitempty"`
	Type          string `firestore:"storyType"`
	Status        string `firestore:"status"`
	// IsMisleading is set by operators only (opsctl): Explore leaves such posts out of its non-follower sources.
	IsMisleading bool `firestore:"isMisleading"`
	// PublishedNodeCount is the number of PUBLISHED nodes: the feed shows the pill only when it is above 0.
	PublishedNodeCount int64 `firestore:"publishedNodeCount"`
	// PublishedAfterCount is the number of PUBLISHED AFTER nodes that say how it ended (givesOutcome): the story is
	// VERIFIED while it is above 0.
	PublishedAfterCount int64 `firestore:"publishedAfterCount"`
	// FlaggedURLs are the normalized link keys of a SCAM_WARNING story (posts.LinkKeys: "host:<domain>" and
	// "url:<host><path>"), written by operators only. A new post whose text carries a matching link is linked to the
	// story at creation (array-contains-any over the automatic single-field index).
	FlaggedURLs []string `firestore:"flaggedUrls,omitempty"`
	// NodeCount is every node ever added (REJECTED ones included), RejectedCount the REJECTED ones: live nodes
	// (NodeCount - RejectedCount) are capped at MaxNodesPerStory, so dismissed junk frees its slot, and every node ever
	// added at MaxNodesEver (a bound on the story's reads).
	NodeCount     int64 `firestore:"nodeCount"`
	RejectedCount int64 `firestore:"rejectedCount,omitempty"`
	// FrozenCount is the number of nodes reports froze that nothing has settled yet: the story stays DISPUTED while it is
	// above 0 (a later promotion never hides the dispute).
	FrozenCount int64 `firestore:"frozenCount"`
	// Lead is a copy of the PUBLISHED node shown under the story's posts (feeds never read nodes); nil while there is none.
	// Every transaction that moves a node keeps it right (trackLead).
	Lead *leadNote `firestore:"lead,omitempty"`
	// CreatorID is the account that named the story ("" once that account is erased). Never on the wire.
	CreatorID string    `firestore:"creatorId"`
	CreatedAt time.Time `firestore:"createdAt"`
	UpdatedAt time.Time `firestore:"updatedAt"`
}

// nodeDoc is storyNodes/{nodeId}.
type nodeDoc struct {
	ID       string `firestore:"-"`
	StoryID  string `firestore:"storyId"`
	AuthorID string `firestore:"authorId"`
	Phase    string `firestore:"phase"`
	Summary  string `firestore:"summary"`
	// SourceURL is "" for a note without a source link.
	SourceURL string `firestore:"sourceUrl"`
	// Reason is why the author added it (why* above; "" for none).
	Reason string `firestore:"reason,omitempty"`
	// ShowAuthor is the author's choice to be named on the note once it is PUBLISHED. Never changes.
	ShowAuthor bool   `firestore:"showAuthor,omitempty"`
	Status     string `firestore:"status"`
	Helpful    int64  `firestore:"helpfulCount"`
	Unhelpful  int64  `firestore:"unhelpfulCount"`
	NoContext  int64  `firestore:"noContextNeededCount"`
	Reports    int64  `firestore:"reportCount"`
	// Frozen is set when reports pulled a PUBLISHED node back to PENDING: it is published again only once its helpful votes
	// outweigh the reports (freezable).
	Frozen bool `firestore:"frozen"`
	// PostID and PostAuthorID are the post the node was added from and its author: a vote against the node from that author
	// or one of their followers does not count (Server.eligible). Never on the wire.
	PostID       string `firestore:"postId"`
	PostAuthorID string `firestore:"postAuthorId"`
	// AnswerPostID is the post that is this note ("" for a written one): a quote of PostID its author published as the full
	// story (answers.go). Summary is then an excerpt for its author's own list and for operators; readers get the post.
	AnswerPostID string `firestore:"answerPostId,omitempty"`
	// AuthorNetwork is the node-salted keyed hash of the network the node was added from ("" when unknown): a helpful vote
	// from it does not count, so one person with several accounts cannot publish their own note from one place.
	AuthorNetwork string `firestore:"authorNetwork,omitempty"`
	// SourceKeys is the source's normalized link keys (posts.LinkKeys): an operator who flags a scam link later finds
	// the notes that cite it (Operator.RejectScamSources). Absent on notes added before it existed.
	SourceKeys []string `firestore:"sourceKeys,omitempty"`
	// RecentHelpfulAt is the times of the latest first-time COUNTED helpful votes (one per account, weight > 0 only), at
	// most VelocityMaxHelpful, newest last: the velocity circuit breaker's window. Uncounted votes never enter it, so
	// throwaway accounts cannot hold a node for review.
	RecentHelpfulAt []time.Time `firestore:"recentHelpfulAt,omitempty"`
	// ReportNetworks is the distinct node-salted network hashes of the counted reports (at most maxReportNetworks): a
	// freeze needs reports from at least FreezeMinNetworks networks.
	ReportNetworks []string `firestore:"reportNetworks,omitempty"`
	// HelpfulNetworks is the distinct node-salted network hashes of the counted helpful votes (at most
	// maxHelpfulNetworks), and NetworksTracked is set once a counted helpful vote carried a network: from then on a
	// promotion needs counted helpful votes from at least PromoteMinNetworks networks (a quorum from fewer
	// waits for more). A node no counted vote of which ever carried a network (tests, the emulator) promotes as before.
	HelpfulNetworks []string  `firestore:"helpfulNetworks,omitempty"`
	NetworksTracked bool      `firestore:"networksTracked,omitempty"`
	CreatedAt       time.Time `firestore:"createdAt"`
	UpdatedAt       time.Time `firestore:"updatedAt"`
	// Outcome, RewardPoints and RewardSeq are what the note has been settled as in its author's totals (rewards.go): the
	// outcome counted ("" while undecided), the context points it holds now and the number of its last ledger record. They
	// are written in the transaction that moves the author's totals, so an award or a reversal happens exactly once.
	Outcome      string `firestore:"outcome,omitempty"`
	RewardPoints int64  `firestore:"rewardPoints,omitempty"`
	RewardSeq    int64  `firestore:"rewardSeq,omitempty"`
	// NeutralReject marks a rejection that says nothing about the author's judgement: the note's link was flagged as a scam
	// after it was added.
	NeutralReject bool `firestore:"neutralReject,omitempty"`
	// RequestHash is the idempotency hash of the AddStoryNode call that created the node (a replay check). Never exported.
	RequestHash string `firestore:"requestHash"`
}

// isAnswer reports whether the note is a post.
func (n *nodeDoc) isAnswer() bool { return n.AnswerPostID != "" }

// voteDoc is storyNodeVotes/{nodeId}_{uid}: one account's vote and report on one node.
type voteDoc struct {
	NodeID   string `firestore:"nodeId"`
	StoryID  string `firestore:"storyId"`
	UserID   string `firestore:"userId"`
	Vote     string `firestore:"vote"`
	Reported bool   `firestore:"reported"`
	// Weight is 1 when the vote moved the counters (an earned vote), 0 when it was recorded only (shadow-muted, a new or
	// unverified account, a follower of the authors, or a device or network that already voted on the node). Never on
	// the wire: the caller's own uncounted vote is reflected in the counts it is shown.
	Weight int64 `firestore:"weight"`
	// ReportWeight is the same earned-vote rule applied to the account's report: 1 when the report moved report_count,
	// 0 when it was recorded only (a report is not a back door around the brigading rules).
	ReportWeight int64 `firestore:"reportWeight"`
	// DeviceHash and SubnetHash are keyed hashes of the app's install token and of the caller's network (/24 IPv4, /48
	// IPv6), salted with the node id ("" when unknown). Never the raw values.
	DeviceHash string `firestore:"deviceHash,omitempty"`
	SubnetHash string `firestore:"subnetHash,omitempty"`
	// EverHelpful is set once the account first voted helpful on the node (counted or not).
	EverHelpful bool `firestore:"everHelpful,omitempty"`
	// VelocityCounted is set once a counted helpful vote of the account entered the node's velocity window: only that
	// first one does, so one account switching its vote back and forth cannot trip the breaker.
	VelocityCounted bool `firestore:"velocityCounted,omitempty"`
	// RejectCounted is set once an operator's rejection of the node counted this helpful vote against the account
	// (Operator.ReviewNode): a re-run of the rejection never counts it twice.
	RejectCounted bool      `firestore:"rejectCounted,omitempty"`
	CreatedAt     time.Time `firestore:"createdAt"`
	UpdatedAt     time.Time `firestore:"updatedAt"`
}

// voterDoc is storyVoters/{uid}: an account's standing as a voter. Written by operators only (Operator.MuteVoter,
// Operator.ReviewNode). A muted account's votes are recorded with weight 0 (shadow-mute: the call answers as usual).
type voterDoc struct {
	Muted bool `firestore:"muted"`
	// RejectedUpvotes counts the nodes this account rated helpful that an operator later rejected as fake; at
	// MuteAfterRejectedUpvotes the account is muted.
	RejectedUpvotes int64     `firestore:"rejectedUpvotes"`
	UpdatedAt       time.Time `firestore:"updatedAt"`
}

// claimDoc is storyVoteClaims/{d_|s_}{hash}: the counted votes on a node from one device (the first account only) or one
// network (the first MaxCountedPerSubnet accounts). A later vote from the same device, or from a network whose claim is
// full, by another account, is recorded with weight 0. ExpireAt drives the Firestore TTL policy (claims outlive any
// review: a node settles within days).
type claimDoc struct {
	NodeID string `firestore:"nodeId"`
	// UserID is the first account (the device claim's only one).
	UserID string `firestore:"userId"`
	// UserIDs is every account the claim counts, UserID first (a network claim holds up to MaxCountedPerSubnet).
	UserIDs   []string  `firestore:"userIds,omitempty"`
	CreatedAt time.Time `firestore:"createdAt"`
	ExpireAt  time.Time `firestore:"expireAt"`
}

// holds reports whether the claim already counts uid.
func (c *claimDoc) holds(uid string) bool {
	return c.UserID == uid || slices.Contains(c.UserIDs, uid)
}

// size is the number of accounts the claim counts.
func (c *claimDoc) size() int {
	if len(c.UserIDs) > 0 {
		return len(c.UserIDs)
	}
	if c.UserID != "" {
		return 1
	}
	return 0
}

func voteDocID(nodeID, uid string) string { return nodeID + "_" + uid }

// transition is what one vote or report did to the node, for logs and tests.
type transition string

const (
	transitionNone      transition = ""
	transitionPromoted  transition = "promoted"
	transitionDismissed transition = "dismissed"
	transitionFrozen    transition = "frozen"
	transitionFlagged   transition = "flagged"
	// transitionWithdrawn: raters took a PUBLISHED node back to PENDING.
	transitionWithdrawn transition = "withdrawn"
	// transitionReleased: a held node went back to PENDING with nothing decided.
	transitionReleased transition = "released"
)

// dismissable is the dismissal rule: at least DismissMinNoContext votes against the note (NO_CONTEXT_NEEDED or
// UNHELPFUL), and those votes at least DismissRatioNum/DismissRatioDen of all its votes (in integers), so a few accounts
// cannot dismiss context the community rates helpful, and a note almost everyone rates unhelpful does not wait in
// Pending Review forever.
func dismissable(n *nodeDoc) bool {
	against := n.NoContext + n.Unhelpful
	return against >= DismissMinNoContext && against*DismissRatioDen >= (against+n.Helpful)*DismissRatioNum
}

// unfreeze settles a frozen node (it is published again, dismissed or removed, or an operator decided): it leaves the
// story's frozen count, and the story's status is recomputed.
func unfreeze(n *nodeDoc, s *storyDoc) {
	if !n.Frozen {
		return
	}
	n.Frozen = false
	s.FrozenCount = max(s.FrozenCount-1, 0)
	s.Status = statusAfterPublish(s)
}

// publishBar is what a note needs to be published by votes.
type publishBar struct {
	minHelpful, ratioNum, ratioDen int64
	networks                       int
}

// barOf is n's bar: higher for a note without a source link.
func barOf(n *nodeDoc) publishBar {
	if n.SourceURL == "" {
		return publishBar{UnlinkedMinHelpful, UnlinkedRatioNum, UnlinkedRatioDen, UnlinkedMinNetworks}
	}
	return publishBar{PromoteMinHelpful, PromoteRatioNum, PromoteRatioDen, PromoteMinNetworks}
}

// promotable is the promotion rule: n's bar of HELPFUL votes and its share of helpful / (helpful + unhelpful), in
// integers (no float rounding at the boundary).
func promotable(n *nodeDoc) bool {
	bar := barOf(n)
	return n.Helpful >= bar.minHelpful && n.Helpful*bar.ratioDen >= (n.Helpful+n.Unhelpful)*bar.ratioNum
}

// givesOutcome reports whether n says how the story ended: an AFTER note about what happened later, or one without a
// reason (every note was one before reasons existed). A "Missing context" or "Scam / Fake" note sits in AFTER too, but
// publishing it must not label the story "Outcome added".
func givesOutcome(n *nodeDoc) bool {
	return n.Phase == phaseAfter && (n.Reason == "" || n.Reason == whyLaterUpdate)
}

// publishInto and unpublishFrom move n in and out of its story's published counts.
func publishInto(n *nodeDoc, s *storyDoc) {
	s.PublishedNodeCount++
	if givesOutcome(n) {
		s.PublishedAfterCount++
	}
}

func unpublishFrom(n *nodeDoc, s *storyDoc) {
	s.PublishedNodeCount = max(s.PublishedNodeCount-1, 0)
	if givesOutcome(n) {
		s.PublishedAfterCount = max(s.PublishedAfterCount-1, 0)
	}
}

// pendingCount is the notes votes can still move: every live one that is neither published nor frozen.
func pendingCount(s *storyDoc) int64 {
	if s.Status == storyScam {
		return 0
	}
	return max(s.NodeCount-s.RejectedCount-s.PublishedNodeCount-s.FrozenCount, 0)
}

// maxHelpfulNetworks bounds nodeDoc.HelpfulNetworks (only publishBar.networks distinct ones are ever needed).
const maxHelpfulNetworks = 8

// networksDiverse is the network-diversity half of promotion: once the node tracks networks, its counted helpful votes
// come from at least its bar's number of distinct networks.
func networksDiverse(n *nodeDoc) bool {
	return !n.NetworksTracked || len(n.HelpfulNetworks) >= barOf(n).networks
}

// recordHelpfulNetwork notes the network of a counted helpful vote ("" when unknown: nothing to note).
func recordHelpfulNetwork(n *nodeDoc, network string) {
	if network == "" {
		return
	}
	n.NetworksTracked = true
	if !slices.Contains(n.HelpfulNetworks, network) && len(n.HelpfulNetworks) < maxHelpfulNetworks {
		n.HelpfulNetworks = append(slices.Clone(n.HelpfulNetworks), network)
	}
}

// adjust moves the counter of vote v by delta (clamped at 0).
func (n *nodeDoc) adjust(v string, delta int64) {
	switch v {
	case voteHelpful:
		n.Helpful = max(n.Helpful+delta, 0)
	case voteUnhelpful:
		n.Unhelpful = max(n.Unhelpful+delta, 0)
	case voteNoContext:
		n.NoContext = max(n.NoContext+delta, 0)
	}
}

// statusAfterPublish is the story status once its published or frozen set changed: SCAM_WARNING stays, DISPUTED while a
// frozen node waits, VERIFIED while a published node says how it ended, DEVELOPING otherwise.
func statusAfterPublish(s *storyDoc) string {
	if s.Status == storyScam {
		return storyScam
	}
	if s.FrozenCount > 0 {
		return storyDisputed
	}
	if s.PublishedAfterCount > 0 {
		return storyVerified
	}
	return storyDeveloping
}

// withdrawable is the rule that takes a PUBLISHED node down by votes: at least WithdrawMinUnhelpful UNHELPFUL votes, and
// no fewer of them than HELPFUL ones. Publishing needs 3 helpful votes in 4, so a node does not flicker between the two.
func withdrawable(n *nodeDoc) bool {
	return n.Unhelpful >= WithdrawMinUnhelpful && n.Unhelpful >= n.Helpful
}

// reportedOut is the dismissal of a node in review by reports: enough of them to freeze a published one, and more than
// the votes that found it helpful.
func reportedOut(n *nodeDoc) bool { return freezable(n) && n.Reports > n.Helpful }

// applyVote is the vote half of the state machine. It moves n's counters from the account's previous vote prev (which
// counted prevWeight) to its new vote next (counting weight): an upsert, so the same vote twice changes nothing. An
// account's first COUNTED helpful vote on the node (firstHelpful, and weight > 0) enters the velocity window first. A
// PUBLISHED node may then be withdrawn (withdrawable). On a PENDING node the breaker holds it as FLAGGED_FOR_REVIEW when
// either VelocityMaxHelpful counted helpful votes arrived within VelocityWindow, or the node would be promoted while its
// whole promoting quorum (barOf: 3 or 5 counted helpful votes) arrived within VelocityWindow (the circuit breaker wins
// over promotion). Otherwise settlePending decides. A held node only counts. The caller has already refused a REJECTED
// node and the author's own node. s is changed only by a transition.
func applyVote(n *nodeDoc, s *storyDoc, prev string, prevWeight int64, next string, weight int64, firstHelpful bool, now time.Time) transition {
	if prev == next {
		return transitionNone
	}
	n.adjust(prev, -prevWeight)
	n.adjust(next, +weight)
	n.UpdatedAt = now
	if next == voteHelpful && firstHelpful && weight > 0 {
		n.RecentHelpfulAt = recordHelpful(n.RecentHelpfulAt, now)
	}
	switch n.Status {
	case nodePublished:
		if !withdrawable(n) {
			return transitionNone
		}
		n.Status = nodePending
		unpublishFrom(n, s)
		s.Status = statusAfterPublish(s)
		s.UpdatedAt = now
		if t := settlePending(n, s, now); t != transitionNone {
			return t // enough votes against it to dismiss it at once
		}
		return transitionWithdrawn
	case nodePending:
		burst := helpfulWithin(n.RecentHelpfulAt, now)
		if burst >= VelocityMaxHelpful || (publishable(n, s) && int64(burst) >= barOf(n).minHelpful) {
			n.Status = nodeFlagged
			return transitionFlagged
		}
		return settlePending(n, s, now)
	}
	return transitionNone
}

// publishable is the whole promotion rule: the node's bar (promotable), from enough networks (networksDiverse), with
// helpful votes that outweigh its reports (freezable), and not in a SCAM_WARNING story (the warning carries only what
// operators wrote). A frozen node comes back by the same rule.
func publishable(n *nodeDoc, s *storyDoc) bool {
	return promotable(n) && networksDiverse(n) && !freezable(n) && s.Status != storyScam
}

// settlePending publishes or dismisses a PENDING node, or leaves it. Either ends a freeze; a dismissal frees the node's
// slot (RejectedCount).
func settlePending(n *nodeDoc, s *storyDoc, now time.Time) transition {
	switch {
	case publishable(n, s):
		unfreeze(n, s)
		n.Status = nodePublished
		publishInto(n, s)
		s.Status = statusAfterPublish(s)
		s.UpdatedAt = now
		return transitionPromoted
	case dismissable(n), reportedOut(n):
		return dismiss(n, s, now)
	}
	return transitionNone
}

// dismiss rejects a node that is not published.
func dismiss(n *nodeDoc, s *storyDoc, now time.Time) transition {
	unfreeze(n, s)
	n.Status = nodeRejected
	s.RejectedCount++
	n.UpdatedAt, s.UpdatedAt = now, now
	return transitionDismissed
}

// settleDue settles a node that waited long enough (Settler): a held one by the usual rules once nothing moved it for
// HoldFor, and a frozen one nobody rated for FrozenFor by a rejection.
func settleDue(n *nodeDoc, s *storyDoc, now time.Time) transition {
	waited := now.Sub(n.UpdatedAt)
	switch {
	case n.Status == nodeFlagged && waited >= HoldFor:
		n.Status, n.RecentHelpfulAt = nodePending, nil
		if t := settlePending(n, s, now); t != transitionNone {
			return t
		}
		n.UpdatedAt = now
		return transitionReleased
	case n.Status == nodePending && n.Frozen && waited >= FrozenFor:
		return dismiss(n, s, now)
	}
	return transitionNone
}

// helpfulWithin is the number of window entries in the VelocityWindow up to now (an entry stamped after now, from a
// concurrent vote that committed first, is not counted against this one).
func helpfulWithin(window []time.Time, now time.Time) int {
	c := 0
	for _, t := range window {
		if d := now.Sub(t); d >= 0 && d < VelocityWindow {
			c++
		}
	}
	return c
}

// recordHelpful adds now to the velocity window and keeps only the times within VelocityWindow of it, at most
// VelocityMaxHelpful (the newest).
func recordHelpful(window []time.Time, now time.Time) []time.Time {
	out := make([]time.Time, 0, len(window)+1)
	for _, t := range window {
		if now.Sub(t) < VelocityWindow {
			out = append(out, t)
		}
	}
	out = append(out, now)
	if len(out) > VelocityMaxHelpful {
		out = out[len(out)-VelocityMaxHelpful:]
	}
	return out
}

// maxReportNetworks bounds nodeDoc.ReportNetworks (only FreezeMinNetworks distinct ones are ever needed).
const maxReportNetworks = 8

// freezable is the freeze rule of a PUBLISHED node: at least FreezeMinReports counted reports, reports at least
// FreezeRatioNum/FreezeRatioDen of its helpful votes (reports*4 >= helpful, i.e. reports >= ceil(helpful/4)), from at
// least FreezeMinNetworks distinct networks. A note many people found helpful is not pulled by a handful of reports.
func freezable(n *nodeDoc) bool {
	return n.Reports >= FreezeMinReports && n.Reports*FreezeRatioDen >= n.Helpful*FreezeRatioNum &&
		len(n.ReportNetworks) >= FreezeMinNetworks
}

// applyReport is the report half: one more counted report on n from network (the node-salted network hash, "" when
// unknown: it counts as a report but not toward network diversity). The caller has already made sure the account had
// not reported it, and refused the author's own node. A PUBLISHED node that becomes freezable goes back to PENDING
// (frozen), leaves the story's published counts, and the story becomes DISPUTED. One still in review, or held, with more
// reports than helpful votes is dismissed (reportedOut). The caller never reports a REJECTED node (a no-op).
func applyReport(n *nodeDoc, s *storyDoc, network string, now time.Time) transition {
	n.Reports++
	n.UpdatedAt = now
	if network != "" && !slices.Contains(n.ReportNetworks, network) && len(n.ReportNetworks) < maxReportNetworks {
		n.ReportNetworks = append(slices.Clone(n.ReportNetworks), network)
	}
	if n.Status != nodePublished {
		if reportedOut(n) {
			return dismiss(n, s, now)
		}
		return transitionNone
	}
	if !freezable(n) {
		return transitionNone
	}
	n.Status = nodePending
	n.Frozen = true
	s.FrozenCount++
	unpublishFrom(n, s)
	s.Status = statusAfterPublish(s)
	s.UpdatedAt = now
	return transitionFrozen
}

// removeNode takes a node out of its story's counts (the account erasure deletes it): a PUBLISHED node leaves the
// published counts. The story status is left as it is, except that a story with no published AFTER node left cannot
// stay VERIFIED.
func removeNode(n *nodeDoc, s *storyDoc, now time.Time) {
	if n.Frozen {
		unfreeze(n, s)
	}
	if n.Status == nodeRejected {
		s.RejectedCount = max(s.RejectedCount-1, 0)
	}
	if n.Status == nodePublished {
		unpublishFrom(n, s)
		if s.Status == storyVerified && s.PublishedAfterCount == 0 {
			s.Status = storyDeveloping
		}
	}
	s.UpdatedAt = now
}
