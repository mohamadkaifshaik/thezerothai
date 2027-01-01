package stories

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// Lifecycle is the account erasure step and export section "stories", independent of the flag. Erasure takes the
// account's votes and reports out of each node's counts, deletes the account's nodes (and the votes on them) with
// their story's counts, deletes its vote-dedup claims, its voter standing, its context points and totals, clears it from other accounts' nodes
// added from its posts, and clears it from the stories it named (the title stays: other people's context hangs on it).
// Every call does one bounded page and reports whether more may remain. The export leaves out the anti-brigading
// fields (vote weight, the dedup hashes, the voter standing): trust-and-safety state, not the account's content.
type Lifecycle struct {
	client *firestore.Client
	now    func() time.Time
}

// NewLifecycle builds the step on the shared Firestore client.
func NewLifecycle(client *firestore.Client) *Lifecycle {
	return &Lifecycle{client: client, now: time.Now}
}

// Name implements identity's step and section.
func (*Lifecycle) Name() string { return "stories" }

const (
	erasePage     = 20
	eraseVotePage = 400
)

// Run implements identity's Eraser.
func (l *Lifecycle) Run(ctx context.Context, uid string, _ []byte) ([]byte, bool, error) {
	r := &firestoreRepo{client: l.client}
	now := l.now().UTC()
	votes, err := l.client.Collection(votesCollection).Where("userId", "==", uid).Limit(erasePage).Documents(ctx).GetAll()
	if err != nil {
		return nil, false, fmt.Errorf("stories: erase list votes %s: %w", logger.HashUID(uid), err)
	}
	for _, v := range votes {
		if err = l.withdrawVote(ctx, r, v.Ref, now); err != nil {
			return nil, false, err
		}
	}
	if len(votes) > 0 {
		return nil, false, nil
	}
	nodes, err := l.client.Collection(nodesCollection).Where("authorId", "==", uid).Limit(erasePage).Documents(ctx).GetAll()
	if err != nil {
		return nil, false, fmt.Errorf("stories: erase list nodes %s: %w", logger.HashUID(uid), err)
	}
	for _, n := range nodes {
		if err = l.deleteNode(ctx, r, n.Ref.ID, now); err != nil {
			return nil, false, err
		}
	}
	if len(nodes) > 0 {
		return nil, false, nil
	}
	// The account's dedup claims (keyed hashes on nodes it voted on) and its voter standing. A network claim it shares
	// with other accounts goes too: claims only cap counted votes, and those votes stay counted on their nodes.
	claims, err := l.client.Collection(claimsCollection).Where("userIds", "array-contains", uid).Limit(eraseVotePage).Documents(ctx).GetAll()
	if err != nil {
		return nil, false, fmt.Errorf("stories: erase list claims %s: %w", logger.HashUID(uid), err)
	}
	if len(claims) > 0 {
		b := store.NewFirestoreBatch(l.client)
		for _, c := range claims {
			b.Delete(c.Ref)
		}
		if err = b.Commit(ctx); err != nil {
			return nil, false, fmt.Errorf("stories: erase claims: %w", err)
		}
		return nil, false, nil
	}
	if _, err = l.client.Collection(votersCollection).Doc(uid).Delete(ctx); err != nil && status.Code(err) != codes.NotFound {
		return nil, false, fmt.Errorf("stories: erase voter: %w", err)
	}
	// The ledger and the totals, after the nodes: with those gone nothing settles into the account any more.
	events, err := l.client.Collection(rewardEventsCollection).Where("userId", "==", uid).Limit(eraseVotePage).Documents(ctx).GetAll()
	if err != nil {
		return nil, false, fmt.Errorf("stories: erase list reward events %s: %w", logger.HashUID(uid), err)
	}
	if len(events) > 0 {
		b := store.NewFirestoreBatch(l.client)
		for _, e := range events {
			b.Delete(e.Ref)
		}
		if err = b.Commit(ctx); err != nil {
			return nil, false, fmt.Errorf("stories: erase reward events: %w", err)
		}
		return nil, false, nil
	}
	if _, err = r.contributorRef(uid).Delete(ctx); err != nil && status.Code(err) != codes.NotFound {
		return nil, false, fmt.Errorf("stories: erase contributor: %w", err)
	}
	// Other accounts' nodes added from the account's posts keep no reference to it.
	fromPosts, err := l.client.Collection(nodesCollection).Where("postAuthorId", "==", uid).Limit(eraseVotePage).Documents(ctx).GetAll()
	if err != nil {
		return nil, false, fmt.Errorf("stories: erase list post-author refs %s: %w", logger.HashUID(uid), err)
	}
	if len(fromPosts) > 0 {
		b := store.NewFirestoreBatch(l.client)
		for _, n := range fromPosts {
			b.Update(n.Ref, []firestore.Update{{Path: "postAuthorId", Value: ""}})
		}
		if err = b.Commit(ctx); err != nil {
			return nil, false, fmt.Errorf("stories: erase post-author refs: %w", err)
		}
		return nil, false, nil
	}
	named, err := l.client.Collection(storiesCollection).Where("creatorId", "==", uid).Limit(100).Documents(ctx).GetAll()
	if err != nil {
		return nil, false, fmt.Errorf("stories: erase list stories %s: %w", logger.HashUID(uid), err)
	}
	if len(named) == 0 {
		return nil, true, nil
	}
	b := store.NewFirestoreBatch(l.client)
	for _, s := range named {
		b.Update(s.Ref, []firestore.Update{{Path: "creatorId", Value: ""}})
	}
	if err = b.Commit(ctx); err != nil {
		return nil, false, fmt.Errorf("stories: erase story creators: %w", err)
	}
	return nil, len(named) < 100, nil
}

// withdrawVote deletes one vote doc and takes its vote and report out of the node's counts (no state change: a node
// promoted or dismissed stays so).
func (l *Lifecycle) withdrawVote(ctx context.Context, r *firestoreRepo, ref *firestore.DocumentRef, now time.Time) error {
	return l.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		snap, err := tx.Get(ref)
		if status.Code(err) == codes.NotFound {
			return nil
		}
		if err != nil {
			return err
		}
		var v voteDoc
		if err = snap.DataTo(&v); err != nil {
			return err
		}
		ns, err := tx.Get(r.nodeRef(v.NodeID))
		b := store.NewFirestoreTxBatch(tx)
		switch {
		case status.Code(err) == codes.NotFound:
		case err != nil:
			return err
		default:
			n, err := decodeNode(ns)
			if err != nil {
				return err
			}
			n.adjust(v.Vote, -v.Weight)
			if v.Reported && v.ReportWeight > 0 {
				n.Reports = max(n.Reports-1, 0)
			}
			n.UpdatedAt = now
			b.Set(ns.Ref, n)
		}
		b.Delete(ref)
		return b.Err()
	})
}

// deleteNode deletes the votes on one of the account's nodes, then the node with its story's counts.
func (l *Lifecycle) deleteNode(ctx context.Context, r *firestoreRepo, nodeID string, now time.Time) error {
	for {
		docs, err := l.client.Collection(votesCollection).Where("nodeId", "==", nodeID).Limit(eraseVotePage).Documents(ctx).GetAll()
		if err != nil {
			return fmt.Errorf("stories: erase node votes: %w", err)
		}
		if len(docs) == 0 {
			break
		}
		b := store.NewFirestoreBatch(l.client)
		for _, d := range docs {
			b.Delete(d.Ref)
		}
		if err = b.Commit(ctx); err != nil {
			return fmt.Errorf("stories: erase node votes: %w", err)
		}
	}
	return l.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		ns, err := tx.Get(r.nodeRef(nodeID))
		if status.Code(err) == codes.NotFound {
			return nil
		}
		if err != nil {
			return err
		}
		n, err := decodeNode(ns)
		if err != nil {
			return err
		}
		ss, err := tx.Get(r.storyRef(n.StoryID))
		if err != nil && status.Code(err) != codes.NotFound {
			return err
		}
		// A vote that landed after the vote pages above were deleted goes with the node (Full Story audit P2-8): the
		// query is part of the transaction, so a vote committed meanwhile retries it.
		late, qerr := tx.Documents(l.client.Collection(votesCollection).Where("nodeId", "==", nodeID).Limit(eraseVotePage)).GetAll()
		if qerr != nil {
			return fmt.Errorf("stories: erase late node votes: %w", qerr)
		}
		var s *storyDoc
		if err == nil {
			if s, err = decodeStory(ss); err != nil {
				return err
			}
			removeNode(n, s, now)
			s.NodeCount = max(s.NodeCount-1, 0)
			n.Status = nodeRejected // it leaves the story, and the words of it that the story shows
			if err = r.keepLead(tx, s, n); err != nil {
				return err
			}
		}
		b := store.NewFirestoreTxBatch(tx)
		if s != nil {
			b.Set(ss.Ref, s)
		}
		for _, v := range late {
			b.Delete(v.Ref)
		}
		b.Delete(ns.Ref)
		return b.Err()
	})
}

// WriteSection implements identity's export section: the stories the account named, its nodes, its votes and
// reports, its context-point ledger and its totals. Never another account's data (nodes are the account's own; votes name only node ids).
func (l *Lifecycle) WriteSection(ctx context.Context, uid string, w io.Writer) error {
	out := map[string][]map[string]any{"stories": {}, "nodes": {}, "votes": {}, "contextPoints": {}, "contributor": {}}
	type pageFn func(d *firestore.DocumentSnapshot) (map[string]any, error)
	collect := func(coll, field, key string, fn pageFn) error {
		after := ""
		for {
			q := l.client.Collection(coll).Where(field, "==", uid).OrderBy(firestore.DocumentID, firestore.Asc).Limit(100)
			if after != "" {
				q = q.StartAfter(after)
			}
			docs, err := q.Documents(ctx).GetAll()
			if err != nil {
				return fmt.Errorf("stories: export %s: %w", coll, err)
			}
			for _, d := range docs {
				row, err := fn(d)
				if err != nil {
					return err
				}
				out[key] = append(out[key], row)
			}
			if len(docs) < 100 {
				return nil
			}
			after = docs[len(docs)-1].Ref.ID
		}
	}
	if err := collect(storiesCollection, "creatorId", "stories", func(d *firestore.DocumentSnapshot) (map[string]any, error) {
		s, err := decodeStory(d)
		if err != nil {
			return nil, err
		}
		return map[string]any{"storyId": s.ID, "title": s.Title, "storyType": s.Type, "createdAt": s.CreatedAt}, nil
	}); err != nil {
		return err
	}
	if err := collect(nodesCollection, "authorId", "nodes", func(d *firestore.DocumentSnapshot) (map[string]any, error) {
		n, err := decodeNode(d)
		if err != nil {
			return nil, err
		}
		return map[string]any{"nodeId": n.ID, "storyId": n.StoryID, "phase": n.Phase, "summary": n.Summary, "sourceUrl": n.SourceURL, "status": n.Status,
			"reason": n.Reason, "answerPostId": n.AnswerPostID, "showsAuthor": n.ShowAuthor, "contextPoints": n.RewardPoints, "createdAt": n.CreatedAt}, nil
	}); err != nil {
		return err
	}
	if err := collect(votesCollection, "userId", "votes", func(d *firestore.DocumentSnapshot) (map[string]any, error) {
		var v voteDoc
		if err := d.DataTo(&v); err != nil {
			return nil, err
		}
		return map[string]any{"nodeId": v.NodeID, "vote": v.Vote, "reported": v.Reported, "updatedAt": v.UpdatedAt}, nil
	}); err != nil {
		return err
	}
	if err := collect(rewardEventsCollection, "userId", "contextPoints", func(d *firestore.DocumentSnapshot) (map[string]any, error) {
		var e rewardEventDoc
		if err := d.DataTo(&e); err != nil {
			return nil, err
		}
		return map[string]any{"nodeId": e.NodeID, "storyId": e.StoryID, "points": e.Points, "createdAt": e.CreatedAt}, nil
	}); err != nil {
		return err
	}
	totals, err := (&firestoreRepo{client: l.client}).contributors(ctx, []string{uid})
	if err != nil {
		return err
	}
	if c := totals[uid]; c != nil {
		// The guardrail's inputs (recent window, daily count) stay out: trust-and-safety state, like the vote weights.
		out["contributor"] = append(out["contributor"], map[string]any{
			"helpfulNotes": c.All.Helpful, "notHelpfulNotes": c.All.NotHelpful, "contextPoints": c.All.Points,
			"peopleHelped": c.All.PeopleHelped, "tier": c.All.Tier, "notesAdded": c.Added,
		})
	}
	return json.NewEncoder(w).Encode(out)
}
