package stories

import (
	"context"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// The storage of contributor recognition (rewards.go).
const (
	rewardEventsCollection = "storyRewardEvents"
	contributorsCollection = "storyContributors"
)

func (r *firestoreRepo) contributorRef(uid string) *firestore.DocumentRef {
	return r.client.Collection(contributorsCollection).Doc(uid)
}

// settleTx settles n in its author's totals inside tx: it reads the totals (so it must run before the transaction's first
// write) and answers what to stage. n is changed; the caller writes it. The ledger record is a Create under a sequence
// number kept on the note, so one change of the note is recorded once however often the transaction is retried.
func (r *firestoreRepo) settleTx(tx *firestore.Transaction, n *nodeDoc, now time.Time) (func(store.Batch), error) {
	if !needsSettle(n) {
		return func(store.Batch) {}, nil
	}
	ref := r.contributorRef(n.AuthorID)
	totals := &contributorDoc{}
	if _, err := getOptional(tx, ref, totals); err != nil {
		return nil, fmt.Errorf("stories: get contributor: %w", err)
	}
	event := settle(n, totals, now)
	return func(b store.Batch) {
		b.Set(ref, totals)
		if event != nil {
			b.Create(r.client.Collection(rewardEventsCollection).Doc(event.id()), event)
		}
	}, nil
}

// stageReviewed writes a note an operator or the Settler moved, its story and its author's totals.
func (r *firestoreRepo) stageReviewed(tx *firestore.Transaction, n *nodeDoc, s *storyDoc, now time.Time) error {
	stageRewards, err := r.settleTx(tx, n, now)
	if err != nil {
		return err
	}
	if err = r.keepLead(tx, s, n); err != nil {
		return err
	}
	b := store.NewFirestoreTxBatch(tx)
	stageRewards(b)
	b.Set(r.nodeRef(n.ID), n)
	b.Set(r.storyRef(s.ID), s)
	return b.Err()
}

// contributors is one GetAll.
func (r *firestoreRepo) contributors(ctx context.Context, uids []string) (map[string]*contributorDoc, error) {
	out := map[string]*contributorDoc{}
	if len(uids) == 0 {
		return out, nil
	}
	refs := make([]*firestore.DocumentRef, len(uids))
	for i, uid := range uids {
		refs[i] = r.contributorRef(uid)
	}
	snaps, err := r.client.GetAll(ctx, refs)
	if err != nil {
		return nil, fmt.Errorf("stories: get contributors: %w", err)
	}
	for _, s := range snaps {
		if !s.Exists() {
			continue
		}
		c := &contributorDoc{}
		if err = s.DataTo(c); err != nil {
			return nil, fmt.Errorf("stories: decode contributor: %w", err)
		}
		out[s.Ref.ID] = c
	}
	return out, nil
}

// myNodes is served by the composite index storyNodes (authorId ASC, createdAt DESC).
func (r *firestoreRepo) myNodes(ctx context.Context, uid, after string, limit int) ([]*nodeDoc, error) {
	q := r.client.Collection(nodesCollection).Where("authorId", "==", uid).
		OrderBy("createdAt", firestore.Desc).OrderBy(firestore.DocumentID, firestore.Desc).Limit(limit)
	if after != "" {
		n, err := r.node(ctx, after)
		if err != nil {
			return nil, err
		}
		if n.AuthorID != uid {
			return nil, ErrNodeNotFound
		}
		q = q.StartAfter(n.CreatedAt, r.nodeRef(after))
	}
	docs, err := q.Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("stories: list own notes: %w", err)
	}
	out := make([]*nodeDoc, 0, len(docs))
	for _, d := range docs {
		n, err := decodeNode(d)
		if err != nil {
			return nil, err
		}
		out = append(out, n)
	}
	return out, nil
}

// pending is `status == pending ORDER BY __name__ DESC`: the ids are Snowflakes, so newest first. An equality plus a
// __name__ order is served by the automatic single-field index (as posts.ByCommunity).
func (r *firestoreRepo) pending(ctx context.Context, before string, limit int) ([]*nodeDoc, error) {
	q := r.client.Collection(nodesCollection).Where("status", "==", nodePending).OrderBy(firestore.DocumentID, firestore.Desc).Limit(limit)
	if before != "" {
		q = q.StartAfter(r.nodeRef(before))
	}
	docs, err := q.Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("stories: list notes in review: %w", err)
	}
	out := make([]*nodeDoc, 0, len(docs))
	for _, d := range docs {
		n, err := decodeNode(d)
		if err != nil {
			return nil, err
		}
		out = append(out, n)
	}
	return out, nil
}

func (r *firestoreRepo) wroteIn(ctx context.Context, uid, storyID string) (bool, error) {
	docs, err := r.client.Collection(nodesCollection).Where("storyId", "==", storyID).Where("authorId", "==", uid).
		Limit(1).Select().Documents(ctx).GetAll()
	if err != nil {
		return false, fmt.Errorf("stories: own note in story: %w", err)
	}
	return len(docs) > 0, nil
}
