package stories

import (
	"context"
	"errors"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// settlerPage is how many held, and how many frozen, notes one run looks at.
const settlerPage = 50

// Settler settles the notes no vote will settle: the ones the velocity breaker held, and the frozen ones nobody rates
// (settleDue). Nobody is on duty to look at either, so they must not wait for an operator.
type Settler struct {
	Client *firestore.Client
	// Outcomes follows up a note that was published or dismissed; nil follows nothing up.
	Outcomes *Outcomes
	// Off reports FEATURE_FULL_STORY globally off: the run does nothing.
	Off      func() bool
	ReadOnly bool
	Now      func() time.Time
}

// SettlerResult is what one run did (counts only).
type SettlerResult struct {
	Published, Dismissed, Released int
}

// Run settles every due note of a page. One that fails is left for the next run and does not hold up the others.
func (r Settler) Run(ctx context.Context) (SettlerResult, error) {
	var res SettlerResult
	if r.ReadOnly || (r.Off != nil && r.Off()) {
		return res, nil
	}
	now := time.Now
	if r.Now != nil {
		now = r.Now
	}
	repo := &firestoreRepo{client: r.Client}
	if r.Outcomes != nil {
		repo.outbox = r.Outcomes.Outbox
	}
	nodes := r.Client.Collection(nodesCollection)
	var errs []error
	for _, q := range []firestore.Query{
		nodes.Where("status", "==", nodeFlagged).Limit(settlerPage),
		nodes.Where("frozen", "==", true).Limit(settlerPage),
	} {
		docs, err := q.Documents(ctx).GetAll()
		if err != nil {
			return res, errors.Join(append(errs, fmt.Errorf("stories: settle: list notes: %w", err))...)
		}
		for _, d := range docs {
			t, w, err := repo.settleDue(ctx, d.Ref.ID, now().UTC())
			if err != nil {
				errs = append(errs, err)
				continue
			}
			r.Outcomes.now(ctx, w)
			switch t {
			case transitionPromoted:
				res.Published++
			case transitionDismissed:
				res.Dismissed++
			case transitionReleased:
				res.Released++
			}
		}
	}
	return res, errors.Join(errs...)
}

// settleDue is settleDue (rules.go) in one transaction.
func (r *firestoreRepo) settleDue(ctx context.Context, nodeID string, now time.Time) (transition, *OutcomeWork, error) {
	var t transition
	var w *OutcomeWork
	err := r.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		t, w = transitionNone, nil
		snap, err := tx.Get(r.nodeRef(nodeID))
		if status.Code(err) == codes.NotFound {
			return nil
		}
		if err != nil {
			return fmt.Errorf("stories: settle: get note: %w", err)
		}
		n, err := decodeNode(snap)
		if err != nil {
			return err
		}
		ss, err := tx.Get(r.storyRef(n.StoryID))
		if err != nil {
			return fmt.Errorf("stories: settle: get story: %w", err)
		}
		s, err := decodeStory(ss)
		if err != nil {
			return err
		}
		if t = settleDue(n, s, now); t == transitionNone {
			return nil
		}
		if err = r.stageReviewed(tx, n, s, now); err != nil {
			return err
		}
		b := store.NewFirestoreTxBatch(tx)
		if w, err = r.stageOutcome(b, n, t, now); err != nil {
			return err
		}
		return b.Err()
	})
	return t, w, err
}
