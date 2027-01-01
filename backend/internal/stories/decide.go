package stories

import (
	"slices"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// rpcAddStoryNode names the idempotency records of AddStoryNode.
const rpcAddStoryNode = "dzeroth.stories.v1.StoryService/AddStoryNode"

// The FAILED_PRECONDITION reasons (metadata["reason"]), documented on the RPCs.
const (
	reasonAccountTooNew = "account_too_new"
	reasonStoryMismatch = "story_mismatch"
	reasonPostKind      = "post_kind"
	reasonAlreadyAdded  = "already_added"
	reasonStoryFull     = "story_full"
	reasonOwnNode       = "own_node"
	reasonNodeClosed    = "node_closed"
	reasonCircular      = "circular_source"
	reasonSourceTooNew  = "source_too_new"
	// reasonDailyLimit: the guardrail of rewards.go (most of the account's last notes were not helpful).
	reasonDailyLimit = "daily_limit"
	// reasonLinkNotAllowed: only the post's own author may link it to an existing story, and never to a SCAM_WARNING one.
	reasonLinkNotAllowed = "link_not_allowed"
	// reasonAnswerProtected: an account that protects its posts cannot answer with one (few readers could see it).
	reasonAnswerProtected = "answer_protected"
	// reasonStoryLocked: a SCAM_WARNING story takes no community context (its warning carries only what operators wrote).
	reasonStoryLocked = "story_locked"
	// reasonSourceUnreachable: the source_url could not be resolved (redirects, timeout or a refused address).
	reasonSourceUnreachable = "source_unreachable"
	// reasonScamSource: the source_url (or where it redirects) is on the operator scam list.
	reasonScamSource = "scam_source"
)

func precondition(reason, message string) *apierr.Error {
	return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, message).WithMeta("reason", reason)
}

func notFound(message string) *apierr.Error {
	return apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, message)
}

// unavailable wraps a failed dependency read the caller may retry.
func unavailable(err error) error {
	return apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "please try again").WithCause(err)
}

func errPostNotFound() error  { return notFound("post not found") }
func errStoryNotFound() error { return notFound("story not found") }
func errNodeNotFound() error  { return notFound("context not found") }

func errKeyReused() error {
	return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_IDEMPOTENCY_KEY_REUSED,
		"idempotency_key was already used for a different request")
}

// addPlan is what one AddStoryNode writes.
type addPlan struct {
	Story    *storyDoc
	NewStory bool
	Node     *nodeDoc
	// Link is true when the post had no story: the transaction stages posts/{id}.storyId.
	Link bool
}

// decideAdd is AddStoryNode's rules on the state the transaction read: kind and current are the post's kind and story
// link, existing is the target story (nil when it does not exist or none is targeted), mine the caller's nodes in it.
func decideAdd(in addInput, kind posts.Kind, current string, existing *storyDoc, mine []*nodeDoc) (addPlan, error) {
	if kind == posts.KindRepost {
		return addPlan{}, precondition(reasonPostKind, "add context to the original post, not the repost")
	}
	if current != "" && in.StoryID != "" && in.StoryID != current {
		return addPlan{}, precondition(reasonStoryMismatch, "this post already belongs to another story")
	}
	target := current
	if target == "" {
		target = in.StoryID
	}
	node := &nodeDoc{
		ID: in.NewNodeID, AuthorID: in.UID, Phase: in.Phase, Summary: in.Summary,
		SourceURL: in.SourceURL, Status: nodePending, CreatedAt: in.Now, UpdatedAt: in.Now, RequestHash: in.RequestHash,
		PostID: in.PostID, PostAuthorID: in.PostAuthorID, SourceKeys: posts.LinkKeys(in.SourceURL),
		Reason: in.Reason, ShowAuthor: in.ShowAuthor, AuthorNetwork: in.AuthorNetwork, AnswerPostID: in.AnswerPostID,
	}
	plan := addPlan{Link: current == ""}
	switch {
	case target == "":
		if in.Title == "" {
			in.Title = titleOf(in.Reason)
		}
		if in.Title == "" {
			return addPlan{}, apierr.Validation("title", "title is required for a new story")
		}
		plan.NewStory = true
		plan.Story = &storyDoc{
			ID: in.NewStoryID, Title: in.Title, Type: in.Type, Status: storyDeveloping, CreatorID: in.UID,
			CreatedAt: in.Now, UpdatedAt: in.Now,
		}
	case existing == nil:
		return addPlan{}, errStoryNotFound()
	case current == "" && (in.UID != in.PostAuthorID || existing.Status == storyScam):
		// Linking someone else's post into a story would let anyone attach any post to any story (including a scam
		// warning, or a story that misrepresents the post): only the post's author links, and never into SCAM_WARNING.
		return addPlan{}, precondition(reasonLinkNotAllowed, "only the post's author can add it to an existing story")
	case existing.Status == storyScam:
		// A scam warning is the operators' word: community notes inside it could argue the scam is legitimate.
		return addPlan{}, precondition(reasonStoryLocked, "context can't be added to a scam warning")
	default:
		if existing.NodeCount-existing.RejectedCount >= MaxNodesPerStory || existing.NodeCount >= MaxNodesEver {
			return addPlan{}, precondition(reasonStoryFull, "this story has reached its limit of 100 context notes")
		}
		for _, n := range mine {
			// One answer an account, whatever it is about; a note beside it has its own places.
			if in.Answer != n.isAnswer() {
				continue
			}
			if in.Answer {
				return addPlan{}, precondition(reasonAlreadyAdded, "you already answered this post with your full story")
			}
			// One note per part of the story. "What happened later" is a part of its own: someone who added missing context
			// can still come back with how it ended.
			if n.Phase == in.Phase && givesOutcome(n) == givesOutcome(node) {
				return addPlan{}, precondition(reasonAlreadyAdded, "you already added context to this part of the story")
			}
		}
		cp := *existing
		plan.Story = &cp
	}
	plan.Story.NodeCount++
	plan.Story.UpdatedAt = in.Now
	node.StoryID = plan.Story.ID
	plan.Node = node
	return plan, nil
}

// titleOf names a new story after the reason its first note was added for ("" for none). Like every title, it reaches
// readers only once an operator approved it.
func titleOf(reason string) string {
	switch reason {
	case whyMissingContext:
		return "Missing context"
	case whyOldClip:
		return "Old clip"
	case whyMisleading:
		return "Misleading"
	case whyEditedOrAI:
		return "Edited or AI"
	case whyScamOrFake:
		return "Scam or fake"
	case whyLaterUpdate:
		return "Later update"
	}
	return ""
}

// voteInput is one VoteStoryNode call after the reads outside the transaction.
type voteInput struct {
	UID, NodeID, Vote string
	// Eligible is the part of the earned-vote rule known before the transaction (Server.eligible).
	Eligible bool
	// DeviceHash and SubnetHash are the node-salted keyed hashes ("" when unknown).
	DeviceHash, SubnetHash string
	Now                    time.Time
}

// voteState is what the vote transaction read: the node, its story, the caller's vote doc (nil when none), the
// caller's voter doc (nil when none) and the dedup claims of the caller's device and network on the node (nil when
// unclaimed or unknown).
type voteState struct {
	Node                *nodeDoc
	Story               *storyDoc
	Mine                *voteDoc
	Voter               *voterDoc
	DeviceClaim, Subnet *claimDoc
}

// deviceTaken is true when another account already holds the device claim (a device counts one account per node).
func deviceTaken(c *claimDoc, uid string) bool { return c != nil && !c.holds(uid) }

// subnetFull is true when the network claim already counts MaxCountedPerSubnet other accounts.
func subnetFull(c *claimDoc, uid string) bool {
	return c != nil && !c.holds(uid) && c.size() >= MaxCountedPerSubnet
}

// voteWeight is the earned-vote rule: 1 only for an eligible, unmuted account whose device has no other account's
// counted vote on the node and whose network has fewer than MaxCountedPerSubnet. A helpful vote from the network the node
// was added from is its author's own household, or their other accounts.
func voteWeight(in voteInput, st voteState) int64 {
	if in.Vote == voteHelpful && in.SubnetHash != "" && in.SubnetHash == st.Node.AuthorNetwork {
		return 0
	}
	if !in.Eligible || (st.Voter != nil && st.Voter.Muted) || deviceTaken(st.DeviceClaim, in.UID) || subnetFull(st.Subnet, in.UID) {
		return 0
	}
	return 1
}

// decideVote is VoteStoryNode's rules on the state the transaction read. changed is false when nothing needs writing
// (the same vote again). A vote that does not count is recorded exactly like one that does (the shadow-mute).
func decideVote(in voteInput, st voteState) (voteResult, bool, error) {
	n, s, uid, next, now := st.Node, st.Story, in.UID, in.Vote, in.Now
	if n.AuthorID == uid {
		return voteResult{}, false, precondition(reasonOwnNode, "you cannot rate your own context")
	}
	if n.Status == nodeRejected {
		return voteResult{}, false, precondition(reasonNodeClosed, "this context is closed")
	}
	nc, sc := *n, *s
	nc.RecentHelpfulAt = slices.Clone(n.RecentHelpfulAt)
	nc.HelpfulNetworks = slices.Clone(n.HelpfulNetworks)
	v := voteDoc{NodeID: n.ID, StoryID: n.StoryID, UserID: uid, CreatedAt: now}
	if st.Mine != nil {
		v = *st.Mine
	}
	prev, prevWeight := v.Vote, v.Weight
	if prev == next {
		return voteResult{Node: &nc, Story: &sc, Mine: &v}, false, nil
	}
	w := voteWeight(in, st)
	firstHelpful := next == voteHelpful && w > 0 && !v.VelocityCounted
	if next == voteHelpful && w > 0 {
		recordHelpfulNetwork(&nc, in.SubnetHash)
	}
	t := applyVote(&nc, &sc, prev, prevWeight, next, w, firstHelpful, now)
	v.Vote, v.Weight, v.UpdatedAt = next, w, now
	if next == voteHelpful {
		v.EverHelpful = true
	}
	if firstHelpful {
		v.VelocityCounted = true
	}
	if in.DeviceHash != "" {
		v.DeviceHash = in.DeviceHash
	}
	if in.SubnetHash != "" {
		v.SubnetHash = in.SubnetHash
	}
	return voteResult{Node: &nc, Story: &sc, Mine: &v, Transition: t}, true, nil
}

// decideReport is ReportStoryNode's rules: one report per account (a repeat, or a report on a REJECTED node, is a
// no-op), weighed by the same earned-vote rule as a vote (eligible, unmuted, a device and network not already counted
// on the node by another account). A report that does not count is recorded exactly like one that does.
func decideReport(in voteInput, st voteState) (voteResult, bool, error) {
	n, s, uid, now := st.Node, st.Story, in.UID, in.Now
	if n.AuthorID == uid {
		return voteResult{}, false, precondition(reasonOwnNode, "you cannot report your own context")
	}
	nc, sc := *n, *s
	nc.RecentHelpfulAt = slices.Clone(n.RecentHelpfulAt)
	v := voteDoc{NodeID: n.ID, StoryID: n.StoryID, UserID: uid, CreatedAt: now}
	if st.Mine != nil {
		v = *st.Mine
	}
	if v.Reported || n.Status == nodeRejected {
		return voteResult{Node: &nc, Story: &sc, Mine: &v}, false, nil
	}
	w := voteWeight(in, st)
	t := transitionNone
	if w > 0 {
		t = applyReport(&nc, &sc, in.SubnetHash, now)
	}
	v.Reported, v.ReportWeight, v.UpdatedAt = true, w, now
	if in.DeviceHash != "" {
		v.DeviceHash = in.DeviceHash
	}
	if in.SubnetHash != "" {
		v.SubnetHash = in.SubnetHash
	}
	return voteResult{Node: &nc, Story: &sc, Mine: &v, Transition: t}, true, nil
}
