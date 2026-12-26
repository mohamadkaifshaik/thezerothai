package graph

import (
	"context"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
)

// Lists is one read of graph/{uid} for the own-list RPCs: the ordered arrays plus the Snapshot of the same doc.
type Lists struct {
	Snapshot Snapshot
	// Blocked and Muted are in insertion order (ArrayUnion appends), oldest first.
	Blocked []string
	Muted   []string
	// BlockedSince and MutedSince are the dates of those entries, by uid; none for an entry older than the dates.
	BlockedSince map[string]time.Time
	MutedSince   map[string]time.Time
	// Following is in follow order (ArrayUnion appends), oldest first: ListMutuals' scan order.
	Following []string
}

// GetLists implements Repo.
func (r *FirestoreRepo) GetLists(ctx context.Context, uid string) (Lists, error) {
	d, err := r.getGraph(ctx, uid)
	if err != nil {
		return Lists{}, err
	}
	return Lists{Snapshot: d.toSnapshot(), Blocked: d.Blocked, Muted: d.Muted, BlockedSince: d.BlockedSince, MutedSince: d.MutedSince, Following: d.Following}, nil
}

// Edge is one follows/{followerId}_{followeeId} document.
type Edge struct {
	DocID      string
	FollowerID string
	FolloweeID string
	CreatedAt  time.Time
}

// otherUID is the counterpart of the listed user: the follower when listing followers, else the followee.
func (e Edge) otherUID(followers bool) string {
	if followers {
		return e.FollowerID
	}
	return e.FolloweeID
}

// EdgeQuery selects one page of follow edges. Limit must already be clamped by the caller.
type EdgeQuery struct {
	UID       string
	Followers bool // true: edges where followeeId == UID; false: where followerId == UID
	// Requests selects followRequests instead of follows (ListFollowRequests): the incoming requests of UID,
	// followeeId == UID, so it implies Followers. The two collections share the doc shape and the composite index.
	Requests bool
	Limit    int
	After    *cursor.Cursor // nil = first page
}

// ListEdges implements Repo: `follows where <field> == uid order by createdAt desc, __name__ desc limit N`
// (existing composite indexes). Reads: len(result), minimum 1 (Firestore bills an empty query as one read).
func (r *FirestoreRepo) ListEdges(ctx context.Context, q EdgeQuery) ([]Edge, error) {
	field := "followerId"
	if q.Followers || q.Requests {
		field = "followeeId"
	}
	coll := followsCollection
	if q.Requests {
		coll = followRequestsCollection
	}
	query := r.client.Collection(coll).
		Where(field, "==", q.UID).
		OrderBy("createdAt", firestore.Desc).
		OrderBy(firestore.DocumentID, firestore.Desc).
		Limit(q.Limit)
	if q.After != nil {
		query = query.StartAfter(q.After.CreatedAt, r.client.Collection(coll).Doc(q.After.DocID))
	}
	return runEdgeQuery(ctx, query, "list edges")
}

// edgeDecodeErr is the error of a follows document that does not decode. It carries no document id: the id is
// "<follower>_<followee>", two uids, and this error is logged by whoever lists edges (a profile's followers, the
// suggester, an account export), so it would name a follow between two people on a third person's log line.
func edgeDecodeErr(err error) error {
	return fmt.Errorf("graph: decode follow: %w", err)
}

// runEdgeQuery executes a follows query and decodes the documents. what names the calling query in the error text; it
// never carries a uid (the caller hashes the uids it knows: logger.RedactErr in follows_list.go).
func runEdgeQuery(ctx context.Context, query firestore.Query, what string) ([]Edge, error) {
	docs, err := query.Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("graph: %s: %w", what, err)
	}
	out := make([]Edge, 0, len(docs))
	for _, d := range docs {
		var f followDoc
		if err := d.DataTo(&f); err != nil {
			return nil, edgeDecodeErr(err)
		}
		out = append(out, Edge{DocID: d.Ref.ID, FollowerID: f.FollowerID, FolloweeID: f.FolloweeID, CreatedAt: f.CreatedAt})
	}
	return out, nil
}

// FollowEdgesExist implements Repo: one GetAll of follows/{follower}_{followeeUID} for the distinct followers, built
// through followRef. A missing doc is false. The error text names no uid (the caller redacts the Firestore text).
func (r *FirestoreRepo) FollowEdgesExist(ctx context.Context, followeeUID string, followerUIDs []string) (map[string]bool, error) {
	out := make(map[string]bool, len(followerUIDs))
	refs := make([]*firestore.DocumentRef, 0, len(followerUIDs))
	byID := make(map[string]string, len(followerUIDs))
	for _, f := range followerUIDs {
		if _, dup := out[f]; dup {
			continue
		}
		ref, err := r.followRef(f, followeeUID)
		if err != nil {
			return nil, err
		}
		out[f] = false
		byID[ref.ID] = f
		refs = append(refs, ref)
	}
	if len(refs) == 0 {
		return out, nil
	}
	docs, err := r.client.GetAll(ctx, refs)
	if err != nil {
		return nil, fmt.Errorf("graph: batch read of %d follow edges: %w", len(refs), err)
	}
	for _, d := range docs {
		if d.Exists() {
			out[byID[d.Ref.ID]] = true
		}
	}
	return out, nil
}

// FollowEdgeExists implements Repo: a point read of follows/{followerUID}_{followeeUID} through followRef (the one
// place a follows doc id is built). The error text names
// no uid of its own; the caller redacts the Firestore text, which embeds the path.
func (r *FirestoreRepo) FollowEdgeExists(ctx context.Context, followerUID, followeeUID string) (bool, error) {
	ref, err := r.followRef(followerUID, followeeUID)
	if err != nil {
		return false, err
	}
	_, err = ref.Get(ctx)
	switch status.Code(err) {
	case codes.OK:
		return true, nil
	case codes.NotFound:
		return false, nil
	}
	return false, fmt.Errorf("graph: get follow edge: %w", err)
}

// ListEdgesToAmong implements Repo: at most limit follows edges into followeeUID made by any of followerUIDs (1 to 30, the
// Firestore `in` limit). One query (followeeId == followee AND followerId in [...]); billed as its matches, minimum 1.
func (r *FirestoreRepo) ListEdgesToAmong(ctx context.Context, followeeUID string, followerUIDs []string, limit int) ([]Edge, error) {
	if len(followerUIDs) == 0 {
		return nil, nil
	}
	if len(followerUIDs) > mutualsChunk {
		return nil, fmt.Errorf("graph: list edges among: %d followers exceeds %d", len(followerUIDs), mutualsChunk)
	}
	query := r.client.Collection(followsCollection).
		Where("followeeId", "==", followeeUID).
		Where("followerId", "in", followerUIDs).
		Limit(min(max(limit, 1), len(followerUIDs)))
	return runEdgeQuery(ctx, query, "list edges among")
}
