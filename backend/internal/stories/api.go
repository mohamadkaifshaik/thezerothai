// Package stories is Full Story (FEATURE_FULL_STORY): sourced notes that the community attaches to posts that need
// context, published, withdrawn and settled by its votes and reports alone (dzeroth.stories.v1).
//
// The module owns these collections:
//   - stories/{storyId}: the story (title, type, status, the operator-set misleading mark, its counters and a copy of its
//     lead note, the one shown under a post);
//   - storyNodes/{nodeId}: one sourced piece of context, PENDING until the community promotes it;
//   - storyNodeVotes/{nodeId}_{uid}: one account's vote and report on one node (a natural key, so a vote is an upsert
//     and a report is counted once).
//
// and, for contributor recognition (rewards.go, reads.go):
//   - storyRewardEvents/{nodeId}_{seq}: the append-only ledger of context points awarded and taken back;
//   - storyContributors/{uid}: an account's running totals, always equal to the sum of its settled notes;
//   - storyReadCounts/{window}_{storyId}_{shard}: opens of a story not yet credited to its authors.
//
// The post side of the link (posts/{id}.storyId) belongs to posts: this module reads and stages it through PostLinker
// inside its own transaction ("posts appends, stories commits"). Feeds never read nodes: posts hydrates Post.story
// through Summaries, one batch read of story docs per page.
package stories

import (
	"context"
	"errors"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// FlagName is the wire name of FEATURE_FULL_STORY. Every RPC needs it on for the caller; Post.story is stripped while it
// is globally off. posts.StoryFlagName is the same string.
const FlagName = "full_story"

// The review thresholds (the state machine of rules.go).
const (
	// Nobody is on duty to approve notes: these rules settle every one of them. The bar is low because the community is
	// small (few people see a post, and fewer may rate); raise PromoteMinHelpful, PromoteMinNetworks and the Unlinked
	// ones as it grows.
	//
	// PromoteMinHelpful and the ratio PromoteRatioNum/PromoteRatioDen: a PENDING node that links a source, with at least 3
	// HELPFUL votes and helpful / (helpful + unhelpful) >= 0.75, is PUBLISHED.
	PromoteMinHelpful = 3
	PromoteRatioNum   = 3
	PromoteRatioDen   = 4
	// PromoteMinNetworks: once a node's counted votes carry networks, its counted helpful votes must come from at least
	// this many distinct networks (/24 or /48) before it is PUBLISHED, so a quorum from one or two networks waits.
	PromoteMinNetworks = 2
	// The same rule for a node without a source link: nothing but the raters vouches for it, so it needs more of them (5
	// votes, 0.8, 3 networks).
	UnlinkedMinHelpful  = 5
	UnlinkedRatioNum    = 4
	UnlinkedRatioDen    = 5
	UnlinkedMinNetworks = 3
	// WithdrawMinUnhelpful: a PUBLISHED node with at least 3 UNHELPFUL votes, and at least as many of them as HELPFUL ones,
	// goes back to PENDING: raters take down what raters published.
	WithdrawMinUnhelpful = 3
	// DismissMinNoContext and the ratio DismissRatioNum/DismissRatioDen: a PENDING node with at least 3 votes against it
	// (NO_CONTEXT_NEEDED or UNHELPFUL), and against / (helpful + against) >= 2/3, is REJECTED.
	DismissMinNoContext = 3
	DismissRatioNum     = 2
	DismissRatioDen     = 3
	// FreezeMinReports, FreezeRatioNum/FreezeRatioDen and FreezeMinNetworks: a PUBLISHED node goes back to PENDING
	// (frozen) and the story is DISPUTED once it has at least 3 counted reports, at least one report per 4 helpful votes
	// (reports >= ceil(helpful * 0.25)), and reports from at least 2 distinct networks. It comes back once its helpful votes
	// outweigh the reports by the same measure. A node in review with as many reports, and more of them than helpful votes,
	// is REJECTED.
	FreezeMinReports  = 3
	FreezeRatioNum    = 1
	FreezeRatioDen    = 4
	FreezeMinNetworks = 2
)

// The anti-brigading rules (VoteStoryNode and AddStoryNode).
const (
	// VotingMinAccountAge: only accounts older than this, with a verified email or a Google or Apple sign-in, earn a
	// counted vote.
	VotingMinAccountAge = 7 * 24 * time.Hour
	// VelocityMaxHelpful first-time counted helpful votes (one per account, weight > 0) within VelocityWindow on a
	// PENDING node hold it as FLAGGED_FOR_REVIEW; so does a promotion whose whole quorum (PromoteMinHelpful counted
	// helpful votes) arrived within VelocityWindow. Votes still count meanwhile, and HoldFor after the last of them the
	// usual rules settle the node (Settler).
	VelocityMaxHelpful = 15
	VelocityWindow     = 2 * time.Minute
	HoldFor            = time.Hour
	// FrozenFor: a frozen node nobody rated for this long is REJECTED (Settler), so a dispute ends.
	FrozenFor = 7 * 24 * time.Hour
	// MuteAfterRejectedUpvotes: an account whose helpful votes went to this many nodes that operators rejected as fake is
	// shadow-muted (its votes are recorded with weight 0).
	MuteAfterRejectedUpvotes = 3
	// MinSourceDomainAge: a source_url whose root domain was registered more recently is refused ("source_too_new").
	MinSourceDomainAge = 90 * 24 * time.Hour
	// MaxDeviceTokenBytes bounds VoteStoryNodeRequest.device_token.
	MaxDeviceTokenBytes = 128
	// MaxCountedPerSubnet: at most this many accounts from one network (a /24 or /48) earn a counted vote or report on
	// one node, so a shared office or campus network is not silenced while a farm behind one network stays capped.
	MaxCountedPerSubnet = 3
	// ClaimTTL: a device or network claim expires (expireAt, a Firestore TTL policy) this long after it was taken.
	ClaimTTL = 90 * 24 * time.Hour
)

// Follows is the graph seam of follow-graph isolation: whether follower follows any of targets. An error fails the vote
// (UNAVAILABLE), never counts it.
type Follows interface {
	FollowsAny(ctx context.Context, follower string, targets []string) (bool, error)
}

// DomainAges answers when a root domain was registered (ok false when unknown). The RDAP implementation (NewRDAP) is
// cached, bounded by a timeout, and fails open: an error or an unknown date never refuses a source.
type DomainAges interface {
	RegisteredAt(ctx context.Context, domain string) (at time.Time, ok bool, err error)
}

// The write limits.
const (
	MaxNodesPerStory = 100
	// MaxNodesEver bounds every node a story ever takes, dismissed ones included (the nodes read of GetStory).
	MaxNodesEver = 2 * MaxNodesPerStory
	// MinSummaryRunes keeps "lol" and "fake" out of the review queue.
	MinSummaryRunes   = 15
	MaxSummaryRunes   = 280
	MaxTitleRunes     = 160
	MaxSourceURLBytes = 2048
	// MinAccountAge is the troll gate of AddStoryNode: younger accounts need a verified badge.
	MinAccountAge = 7 * 24 * time.Hour
)

// Audience authorizes the post a node is added from: posts.Service.GetForViewer (the one NOT_FOUND for anything the
// caller may not see).
type Audience interface {
	GetForViewer(ctx context.Context, callerUID, postID string) (*posts.Post, error)
}

var _ Audience = (posts.Service)(nil)

// PostLinker is the posts seam for the story link (posts/{id}.storyId). *posts.FirestoreRepo implements it.
type PostLinker interface {
	// ReadStoryLink reads posts/{id} in tx (a read: before every write of the transaction) and answers its kind and its
	// story id ("" for none). posts.ErrNotFound when the post is gone.
	ReadStoryLink(tx *firestore.Transaction, postID string) (kind posts.Kind, storyID string, err error)
	// StageStoryLink appends the Update of posts/{id}.storyId, with the implicit Exists precondition.
	StageStoryLink(b store.Batch, postID, storyID string)
	// ForgetPosts evicts the posts from the instance cache once the link committed.
	ForgetPosts(ids ...string)
}

// Accounts answers the troll gate of AddStoryNode (identity in apiserver).
type Accounts interface {
	// Standing is the account's creation time and whether it carries a verified badge (either kind).
	Standing(ctx context.Context, uid string) (createdAt time.Time, verified bool, err error)
}

// Errors of the read seams.
var (
	// ErrStoryNotFound is the answer of the story reads for an unknown story.
	ErrStoryNotFound = errors.New("stories: story not found")
	// ErrNodeNotFound is the answer of the node writes for an unknown node.
	ErrNodeNotFound = errors.New("stories: node not found")
)
