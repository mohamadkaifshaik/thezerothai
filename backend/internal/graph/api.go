// Package graph owns follows, blocks and mutes (graph/{uid}, follows/{a}_{b}).
// It exposes Service (consumed by server.go, the Connect handler), Reader (consumed by other
// modules — timeline, posts, notifications — for filtering on the caller's social context), FollowEvents
// (a no-op post-commit hook until the notifications plan) and Eraser (the delete-cascade building block used
// by opsctl and, later, the account-lifecycle job). graph depends on identity's api.go interfaces
// (Directory, Counters) directly; identity depends on graph only through the consumer-side BlockChecker
// interface identity itself declares (identity/api.go) — graph is never imported by identity, so there is
// no import cycle ("Import cycle to avoid").
package graph

import (
	"context"
	"time"

	"cloud.google.com/go/firestore"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// FollowState mirrors graphv1.FollowState as a plain Go type (no proto import at the domain-model layer;
// server.go converts at the boundary).
type FollowState int

const (
	FollowStateUnspecified FollowState = iota
	FollowStateNone
	FollowStateFollowing
	// FollowStateRequested is a pending follow request to a protected account: the target is in the caller's
	// graph.requested array, so every path that holds the caller's Snapshot reports it at 0 extra reads.
	FollowStateRequested
)

// Relationship is the caller's relationship to one user (graphv1.Relationship).
type Relationship struct {
	UserID      string
	FollowState FollowState
	Blocking    bool
	Muting      bool
}

// Snapshot is the caller's whole social context, read from graph/{uid} and cached
// 60s. Set membership is presence-in-map; a nil map is a valid, empty set.
type Snapshot struct {
	Following map[string]bool
	Blocked   map[string]bool
	Muted     map[string]bool
	Requested map[string]bool
	// BlockedBy is never serialized to any client and never exported.
	BlockedBy map[string]bool
	// BlockedByOverflow is true once this account has been blocked by so many users that blockedBy stopped
	// growing at its 10,000 cap. Fail-closed paths (Follow, GetProfile, list target checks)
	// then also consult the other party's own graph doc directly instead of trusting BlockedBy alone.
	BlockedByOverflow bool
	// RecentFollowing is the newest followees, newest first, at most recentFollowingMax (30) of them: the tail of the
	// stored following array, which ArrayUnion appends in follow order ("the newest 30"). Following is a
	// set and has no order; this is the one ordered view, bounded so the 60 s snapshot cache never holds the whole
	// 5,000-entry array twice. Empty when the account follows nobody.
	RecentFollowing []string
}

func (s Snapshot) isFollowing(uid string) bool { return s.Following[uid] }
func (s Snapshot) isBlocked(uid string) bool   { return s.Blocked[uid] }
func (s Snapshot) isMuted(uid string) bool     { return s.Muted[uid] }
func (s Snapshot) isBlockedBy(uid string) bool { return s.BlockedBy[uid] }
func (s Snapshot) isRequested(uid string) bool { return s.Requested[uid] }

// relationshipFor computes a Relationship from a caller's own Snapshot only: never reports
// followed_by, never reflects BlockedBy (a user who blocked the caller looks like a stranger).
func relationshipFor(callerSnap Snapshot, targetUID string) Relationship {
	rel := Relationship{UserID: targetUID}
	if callerSnap.isFollowing(targetUID) {
		rel.FollowState = FollowStateFollowing
	} else if callerSnap.isRequested(targetUID) { // I-X: never together with an edge, so following wins
		rel.FollowState = FollowStateRequested
	} else {
		rel.FollowState = FollowStateNone
	}
	rel.Blocking = callerSnap.isBlocked(targetUID)
	rel.Muting = callerSnap.isMuted(targetUID)
	return rel
}

// ListItem is one row of a followers/following/blocked/muted page (graphv1.UserListItem).
type ListItem struct {
	User identity.Profile
	// Since is the follow edge's createdAt, or when the caller blocked or muted the person; zero for a block or a mute
	// older than the dates (blockedSince, mutedSince).
	Since        time.Time
	Relationship Relationship
	// Unavailable marks a blocked/muted-list row for an account that also blocked the caller: User carries only UserID
	// (the server never serializes its profile), so the caller can still unblock or unmute it.
	Unavailable bool
}

// Page is one page of list results, with an opaque next_page_token ("" => no more).
type Page struct {
	Items         []ListItem
	NextPageToken string
}

// Checkpoint resumes Eraser.PurgeUser across calls. Zero value starts from the beginning.
type Checkpoint struct {
	// Step is 1-5 (see purge.go); 0 means "start".
	Step int
	// Offset is the number of blocked/blockedBy entries already processed in steps 3-4.
	Offset int
}

// Service is the Connect handler's dependency (server.go) and also implements Reader, FollowEvents,
// Eraser and identity.BlockChecker (all on the same concrete type — see service.go) so apiserver.Build
// wires one object into every seam.
type Service interface {
	Follow(ctx context.Context, callerUID, idempotencyKey, targetUID string) (Relationship, error)
	Unfollow(ctx context.Context, callerUID, idempotencyKey, targetUID string) (Relationship, error)
	Block(ctx context.Context, callerUID, idempotencyKey, targetUID string) (Relationship, error)
	Unblock(ctx context.Context, callerUID, idempotencyKey, targetUID string) (Relationship, error)
	Mute(ctx context.Context, callerUID, idempotencyKey, targetUID string) (Relationship, error)
	Unmute(ctx context.Context, callerUID, idempotencyKey, targetUID string) (Relationship, error)
	GetRelationships(ctx context.Context, callerUID string, targetUIDs []string) ([]Relationship, error)
	ListFollowers(ctx context.Context, callerUID, targetUID string, pageSize int32, pageToken string) (Page, error)
	ListFollowing(ctx context.Context, callerUID, targetUID string, pageSize int32, pageToken string) (Page, error)
	// ListMutuals lists accounts that follow targetUID and that the caller follows (mutuals.go).
	ListMutuals(ctx context.Context, callerUID, targetUID string, pageSize int32, pageToken string) (Page, error)
	ListBlockedUsers(ctx context.Context, callerUID string, pageSize int32, pageToken string) (Page, error)
	ListMutedUsers(ctx context.Context, callerUID string, pageSize int32, pageToken string) (Page, error)
	// GetProfileRelationship is the header RPC: the caller's Relationship to one user plus followed_by.
	GetProfileRelationship(ctx context.Context, callerUID, targetUID string) (ProfileRelationship, error)
	// ListCommonGround is what the caller shares with each of targetUIDs (common_ground.go); hosting adds their next plan.
	ListCommonGround(ctx context.Context, callerUID string, targetUIDs []string, hosting bool) ([]CommonGround, error)
	// ListSuggestedUsers is the "who to follow" RPC: at most maxResults rows (0 => 5, clamped to 1..5), no cursor.
	ListSuggestedUsers(ctx context.Context, callerUID string, maxResults int32) ([]ListItem, error)
	// ListSimilarUsers is the people targetUID's followers also follow (similar.go), limits as ListSuggestedUsers.
	ListSimilarUsers(ctx context.Context, callerUID, targetUID string, maxResults int32) ([]ListItem, error)
	// SearchFollowing finds people the caller follows by name or handle (search_following.go).
	SearchFollowing(ctx context.Context, callerUID, query string, limit int32) ([]ListItem, error)
	// FollowRequestsGate is the gate shared by ListFollowRequests and RespondToFollowRequest (both
	// built): FEATURE_GRAPH, then private_accounts not globally off or the caller protected now.
	FollowRequestsGate(ctx context.Context, callerUID string) error
	// ListFollowRequests is: the caller's incoming follow requests, newest first (gate first, then the page).
	ListFollowRequests(ctx context.Context, callerUID string, pageSize int32, pageToken string) (Page, error)
	// RespondToFollowRequest accepts or declines the pending request from requesterUID and returns the caller's
	// Relationship to the requester. idempotencyKey is validated, not stored.
	RespondToFollowRequest(ctx context.Context, callerUID, idempotencyKey, requesterUID string, accept bool) (Relationship, error)
}

// Reader is graph's read-only seam other modules use for filtering ("the timeline, posts and
// notifications plans must use them" — never by reading graph/* directly).
type Reader interface {
	// Snapshot returns uid's whole social context, cached 60s.
	Snapshot(ctx context.Context, uid string) (Snapshot, error)
}

// BatchReader is the cache-aware batched companion to Reader for pages that need multiple owners' social snapshots
// without N+1 reads. *service implements it.
type BatchReader interface {
	Snapshots(ctx context.Context, uids []string) (map[string]Snapshot, error)
}

// MaxBlockLookup is the most candidates one BlockLookup.BlockersAmong call accepts (twice the 50-row
// notifications page: every shown actor plus some of the folded ones).
const MaxBlockLookup = 100

// BlockLookup is the batched form of the IsBlockedBy overflow fallback, for a read path that must establish at once
// whether any of several users has blocked the viewer (notifications List on an account whose blockedBy overflowed).
type BlockLookup interface {
	// BlockersAmong returns the candidates that have blocked viewerUID. The viewer's cached blockedBy answers first;
	// only when it overflowed are the candidates' own graph docs consulted: cache first, the misses in batched reads of
	// up to 25 docs (each cached as it lands), no read per candidate. At most MaxBlockLookup distinct candidates (more
	// is an error, nothing is read). An error means the answer is unknown for every candidate not already in the
	// viewer's blockedBy: the caller must not treat it as "not blocked". The messages graph adds name no uid; a wrapped
	// Firestore or decode cause may name a document path, so the caller redacts the uids it asked about.
	BlockersAmong(ctx context.Context, viewerUID string, candidateUIDs []string) (map[string]bool, error)
}

// MaxFollowLookup is the most candidates one FollowLookup.FollowersAmong call accepts (two 50-row pages' worth).
const MaxFollowLookup = 100

// FollowLookup is the batched "who among these follows the viewer" read, for a page that must decide per row whether
// the row's owner follows the viewer (the one-tap join of a beacon list, ViewerState.quick_join_allowed). It answers from
// the follow edges (follows/{candidate}_{viewer}), the source of GetProfileRelationship.followed_by, never from a
// whole graph doc.
type FollowLookup interface {
	// FollowersAmong returns the candidates that follow viewerUID. The distinct candidates (empty ids and the viewer
	// dropped) are answered from the instance's edge cache (true and false alike, the followed_by cache) first; the
	// misses are read in batched reads of up to 25 edge docs each (each answer cached as it lands), at most
	// MaxFollowLookup/25 (4) batched reads and never one read per candidate. More than MaxFollowLookup distinct
	// candidates is an error and nothing is read. An error means the answer is unknown for every candidate not already
	// in out; the caller decides how to degrade.
	FollowersAmong(ctx context.Context, viewerUID string, candidateUIDs []string) (map[string]bool, error)
}

// TxReader lets another module read graph/{uid} INSIDE its own transaction, uncached, so a concurrent write of that
// document (a Block, Mute, Follow or Unfollow of the owner, or anyone's Block of the owner, which writes blockedBy)
// conflicts with the transaction instead of being missed. It is the read-side companion of Reader for the one path
// that must not trust the 60 s cache: messaging's send reads the RECIPIENT's graph this way.
// *FirestoreRepo implements it.
type TxReader interface {
	// SnapshotInTx reads graph/{uid} through tx, never the 60 s cache (it
	// neither reads nor fills it). A missing document is an empty Snapshot, like Reader.Snapshot. The error text names
	// no uid.
	SnapshotInTx(ctx context.Context, tx *firestore.Transaction, uid string) (Snapshot, error)
}

// FollowEvents is a post-commit hook, a no-op until the notifications plan: "graph calls a
// no-op FollowEvents.Followed(ctx, follower, followee, at) after a commit that created an edge; replays and
// no-ops don't call it." Never called synchronously inside the mutation's own transaction.
type FollowEvents interface {
	Followed(ctx context.Context, followerUID, followeeUID string, at time.Time)
	// FollowRequested is called after the commit that created a follow request to a protected account.
	// A replay of the request never calls it. Followed is not called for a request..
	FollowRequested(ctx context.Context, requesterUID, targetUID string, at time.Time)
	// FollowRequestAccepted is called after the commit that accepted a request (RespondToFollowRequest or the
	// privacy_public job). Followed is not called for it..
	FollowRequestAccepted(ctx context.Context, targetUID, requesterUID string, at time.Time)
}

// Eraser is the delete-cascade building block, used by opsctl purge-graph now and later the
// account-lifecycle job. PurgeUser is resumable: call again with the returned checkpoint until done is true.
type Eraser interface {
	PurgeUser(ctx context.Context, uid string, checkpoint Checkpoint) (next Checkpoint, done bool, err error)
}
