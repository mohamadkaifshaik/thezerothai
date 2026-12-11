package stories

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"strings"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// ErrNoLinks is Unlink's answer when the Operator was built without the posts link seam (WithLinks).
var ErrNoLinks = errors.New("stories: operator has no post link seam")

// WithLinks gives the Operator the posts seam Unlink writes through (posts/{id}.storyId). It returns o.
func (o *Operator) WithLinks(l posts.StoryLinker) *Operator {
	o.links = l
	return o
}

// Unlink takes a post out of its story (posts/{id}.storyId cleared): the lever for a post linked to a story it does not
// belong to. The story and its nodes stay (nodes added from the post keep counting toward the story); the post shows
// no pill and its menu offers a fresh story from the next request once the posts cache has turned over. It answers the
// story the post was in ("" when it had none: nothing written). posts.ErrNotFound when the post does not exist.
func (o *Operator) Unlink(ctx context.Context, postID string) (string, error) {
	if o.links == nil {
		return "", ErrNoLinks
	}
	var was string
	err := o.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		_, current, err := o.links.ReadStoryLink(tx, postID)
		if err != nil {
			return err
		}
		was = current
		if current == "" {
			return nil
		}
		b := store.NewFirestoreTxBatch(tx)
		o.links.StageStoryLink(b, postID, "")
		return b.Err()
	})
	return was, err
}

// SetTitle approves a story's title (posts show it from then on), replacing it first when title is not empty.
func (o *Operator) SetTitle(ctx context.Context, storyID, title string) error {
	ups := []firestore.Update{{Path: "titleApproved", Value: true}, {Path: "updatedAt", Value: o.now().UTC()}}
	if strings.TrimSpace(title) != "" {
		t, err := validateTitle(title)
		if err != nil {
			return err
		}
		ups = append(ups, firestore.Update{Path: "title", Value: t})
	}
	_, err := o.client.Collection(storiesCollection).Doc(storyID).Update(ctx, ups)
	if status.Code(err) == codes.NotFound {
		return ErrStoryNotFound
	}
	return err
}

// QueueItem is one node waiting for an operator: held by the velocity breaker, frozen by reports, or reported. It
// carries no author and no voter.
type QueueItem struct {
	NodeID, StoryID, Status, Phase, SourceDomain string
	Frozen                                       bool
	Helpful, Unhelpful, NoContext, Reports       int64
	UpdatedAt                                    time.Time
}

// Why is the reason the node is in the queue: "flagged" (velocity breaker), "frozen" (reports) or "reported".
func (q QueueItem) Why() string {
	switch {
	case q.Status == nodeFlagged:
		return "flagged"
	case q.Frozen:
		return "frozen"
	}
	return "reported"
}

// Queue lists up to limit nodes that wait for an operator, flagged first, then frozen, then reported (REJECTED nodes
// left out), oldest change first within each group. Each group is one equality or range query on a single field (the
// automatic indexes; no composite index).
func (o *Operator) Queue(ctx context.Context, limit int) ([]QueueItem, error) {
	if limit <= 0 {
		limit = 50
	}
	nodes := o.client.Collection(nodesCollection)
	queries := []firestore.Query{
		nodes.Where("status", "==", nodeFlagged).Limit(limit),
		nodes.Where("frozen", "==", true).Limit(limit),
		nodes.Where("reportCount", ">", 0).Limit(limit),
	}
	seen := map[string]bool{}
	var out []QueueItem
	for _, q := range queries {
		docs, err := q.Documents(ctx).GetAll()
		if err != nil {
			return nil, fmt.Errorf("stories: queue: %w", err)
		}
		var group []QueueItem
		for _, d := range docs {
			if seen[d.Ref.ID] {
				continue
			}
			n, err := decodeNode(d)
			if err != nil {
				return nil, err
			}
			if n.Status == nodeRejected {
				continue
			}
			seen[n.ID] = true
			group = append(group, QueueItem{
				NodeID: n.ID, StoryID: n.StoryID, Status: n.Status, Phase: n.Phase, SourceDomain: RootDomain(n.SourceURL),
				Frozen: n.Frozen, Helpful: n.Helpful, Unhelpful: n.Unhelpful, NoContext: n.NoContext, Reports: n.Reports,
				UpdatedAt: n.UpdatedAt,
			})
		}
		slices.SortStableFunc(group, func(a, b QueueItem) int {
			if c := a.UpdatedAt.Compare(b.UpdatedAt); c != 0 {
				return c
			}
			return strings.Compare(a.NodeID, b.NodeID)
		})
		out = append(out, group...)
		if len(out) >= limit {
			return out[:limit], nil
		}
	}
	return out, nil
}

// Counts is the read-only aggregate of Full Story for a readiness record: no id, title or account.
type Counts struct {
	Stories, Scam, Disputed, Misleading     int64
	Nodes, Pending, Published, Flagged      int64
	Frozen, Reported, MutedVoters, Rejected int64
}

// Counts answers the aggregate counts (count aggregations, no document read).
func (o *Operator) Counts(ctx context.Context) (Counts, error) {
	var c Counts
	st, nd, vt := o.client.Collection(storiesCollection), o.client.Collection(nodesCollection), o.client.Collection(votersCollection)
	for _, q := range []struct {
		q   firestore.Query
		dst *int64
	}{
		{st.Query, &c.Stories},
		{st.Where("status", "==", storyScam), &c.Scam},
		{st.Where("status", "==", storyDisputed), &c.Disputed},
		{st.Where("isMisleading", "==", true), &c.Misleading},
		{nd.Query, &c.Nodes},
		{nd.Where("status", "==", nodePending), &c.Pending},
		{nd.Where("status", "==", nodePublished), &c.Published},
		{nd.Where("status", "==", nodeFlagged), &c.Flagged},
		{nd.Where("status", "==", nodeRejected), &c.Rejected},
		{nd.Where("frozen", "==", true), &c.Frozen},
		{nd.Where("reportCount", ">", 0), &c.Reported},
		{vt.Where("muted", "==", true), &c.MutedVoters},
	} {
		n, err := count(ctx, q.q)
		if err != nil {
			return Counts{}, err
		}
		*q.dst = n
	}
	return c, nil
}

func count(ctx context.Context, q firestore.Query) (int64, error) {
	res, err := q.NewAggregationQuery().WithCount("n").Get(ctx)
	if err != nil {
		return 0, fmt.Errorf("stories: count: %w", err)
	}
	var out struct {
		N int64 `firestore:"n"`
	}
	if err = res.DataTo(&out); err != nil {
		return 0, fmt.Errorf("stories: count: decode: %w", err)
	}
	return out.N, nil
}
