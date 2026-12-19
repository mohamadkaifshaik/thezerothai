package stories

import (
	"context"
	"errors"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

// Review is an operator's decision on a node (FLAGGED_FOR_REVIEW, frozen, or any other).
type Review string

const (
	// ReviewPublish publishes the node (it joins the timeline).
	ReviewPublish Review = "publish"
	// ReviewReject rejects the node as fake: it leaves the timeline, and every account that rated it helpful moves one
	// step toward the shadow-mute (MuteAfterRejectedUpvotes).
	ReviewReject Review = "reject"
	// ReviewPending returns the node to community review (its velocity window cleared).
	ReviewPending Review = "pending"
)

// ParseReview reads an operator's decision ("publish", "reject" or "pending").
func ParseReview(s string) (Review, error) {
	switch r := Review(s); r {
	case ReviewPublish, ReviewReject, ReviewPending:
		return r, nil
	}
	return "", ErrUnknownReview
}

// ErrUnknownReview is ReviewNode's answer for a decision it does not know.
var ErrUnknownReview = errors.New("stories: unknown review decision")

// applyReview is the operator half of the state machine. It answers whether the node changed. Any decision settles a
// frozen node (it leaves the story's frozen count, so the story stops being DISPUTED once none is left).
func applyReview(n *nodeDoc, s *storyDoc, r Review, now time.Time) (bool, error) {
	was, wasFrozen := n.Status, n.Frozen
	unpublish := func() {
		if was == nodePublished {
			s.PublishedNodeCount = max(s.PublishedNodeCount-1, 0)
			if n.Phase == phaseAfter {
				s.PublishedAfterCount = max(s.PublishedAfterCount-1, 0)
			}
			s.Status = statusAfterPublish(s)
		}
	}
	if was == nodeRejected && r != ReviewReject {
		s.RejectedCount = max(s.RejectedCount-1, 0) // back in play: it takes a live slot again
	}
	switch r {
	case ReviewPublish:
		if was == nodePublished {
			return false, nil
		}
		unfreeze(n, s)
		n.Status = nodePublished
		s.PublishedNodeCount++
		if n.Phase == phaseAfter {
			s.PublishedAfterCount++
		}
		s.Status = statusAfterPublish(s)
	case ReviewReject:
		if was == nodeRejected {
			return false, nil
		}
		unpublish()
		unfreeze(n, s)
		n.Status = nodeRejected
		s.RejectedCount++
	case ReviewPending:
		if was == nodePending && len(n.RecentHelpfulAt) == 0 && !wasFrozen {
			return false, nil
		}
		unpublish()
		unfreeze(n, s)
		n.Status, n.RecentHelpfulAt = nodePending, nil
	default:
		return false, ErrUnknownReview
	}
	n.UpdatedAt, s.UpdatedAt = now, now
	return true, nil
}

// ReviewNode applies an operator's decision to a node. A rejection also counts against every account that ever rated
// the node helpful, muting those that reach MuteAfterRejectedUpvotes (answered as muted, a count only). Each helpful
// vote is counted once (voteDoc.RejectCounted), so a rejection that stopped half way is finished by running it again.
func (o *Operator) ReviewNode(ctx context.Context, nodeID string, r Review) (muted int, err error) {
	repo := &firestoreRepo{client: o.client}
	now := o.now().UTC()
	changed := false
	err = o.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		snap, err := tx.Get(repo.nodeRef(nodeID))
		if status.Code(err) == codes.NotFound {
			return ErrNodeNotFound
		}
		if err != nil {
			return fmt.Errorf("stories: get node: %w", err)
		}
		n, err := decodeNode(snap)
		if err != nil {
			return err
		}
		ss, err := tx.Get(repo.storyRef(n.StoryID))
		if err != nil {
			return fmt.Errorf("stories: get node story: %w", err)
		}
		st, err := decodeStory(ss)
		if err != nil {
			return err
		}
		if changed, err = applyReview(n, st, r, now); err != nil || !changed {
			return err
		}
		if err = tx.Set(repo.nodeRef(nodeID), n); err != nil {
			return err
		}
		return tx.Set(repo.storyRef(st.ID), st)
	})
	if err != nil || r != ReviewReject {
		return 0, err
	}
	return o.countRejectedUpvotes(ctx, nodeID, now)
}

// countRejectedUpvotes moves every counted helpful voter of a rejected node one step toward the mute, page by page.
func (o *Operator) countRejectedUpvotes(ctx context.Context, nodeID string, now time.Time) (int, error) {
	muted := 0
	// Only votes that are helpful now and counted: an account that changed its mind, or whose vote never counted
	// (weight 0), is not pushed toward the mute.
	q := o.client.Collection(votesCollection).Where("nodeId", "==", nodeID).Where("vote", "==", voteHelpful).Where("weight", "==", 1).
		OrderBy(firestore.DocumentID, firestore.Asc).Limit(200)
	var last *firestore.DocumentSnapshot
	for {
		page := q
		if last != nil {
			page = q.StartAfter(last)
		}
		docs, err := page.Documents(ctx).GetAll()
		if err != nil {
			return muted, fmt.Errorf("stories: list helpful votes: %w", err)
		}
		for _, d := range docs {
			mutedNow, err := o.bumpVoter(ctx, d.Ref, now)
			if err != nil {
				return muted, err
			}
			if mutedNow {
				muted++
			}
		}
		if len(docs) < 200 {
			return muted, nil
		}
		last = docs[len(docs)-1]
	}
}

// bumpVoter counts one helpful vote of a rejected node (voteRef) against its account, once: it marks the vote
// RejectCounted and adds one rejected upvote to the account's voter doc in the same transaction. true when this one
// muted the account.
func (o *Operator) bumpVoter(ctx context.Context, voteRef *firestore.DocumentRef, now time.Time) (bool, error) {
	mutedNow := false
	err := o.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		mutedNow = false
		vs, err := tx.Get(voteRef)
		if status.Code(err) == codes.NotFound {
			return nil // erased since the query
		}
		if err != nil {
			return fmt.Errorf("stories: get vote: %w", err)
		}
		var vote voteDoc
		if err = vs.DataTo(&vote); err != nil {
			return err
		}
		if vote.RejectCounted || vote.UserID == "" || vote.Vote != voteHelpful || vote.Weight <= 0 {
			return nil // counted already, erased, or changed since the query
		}
		ref := o.client.Collection(votersCollection).Doc(vote.UserID)
		v := voterDoc{}
		if _, err = getOptional(tx, ref, &v); err != nil {
			return err
		}
		v.RejectedUpvotes++
		mutedNow = !v.Muted && v.RejectedUpvotes >= MuteAfterRejectedUpvotes
		v.Muted = v.Muted || mutedNow
		v.UpdatedAt = now
		if err = tx.Update(voteRef, []firestore.Update{{Path: "rejectCounted", Value: true}}); err != nil {
			return err
		}
		return tx.Set(ref, v)
	})
	return mutedNow, err
}

// MuteVoter sets or clears an account's shadow-mute (its votes are recorded but never counted). Unmuting also resets
// its rejected-upvote count.
func (o *Operator) MuteVoter(ctx context.Context, uid string, on bool) error {
	v := voterDoc{Muted: on, UpdatedAt: o.now().UTC()}
	if on {
		_, err := o.client.Collection(votersCollection).Doc(uid).Set(ctx, map[string]any{"muted": true, "updatedAt": v.UpdatedAt}, firestore.MergeAll)
		return err
	}
	_, err := o.client.Collection(votersCollection).Doc(uid).Set(ctx, v)
	return err
}
