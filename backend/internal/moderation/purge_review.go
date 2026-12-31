package moderation

import (
	"context"
	"fmt"
	"slices"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

// purgeReviewData is the account-deletion part of report integrity and content challenges, run by PurgeReporter's last page.
// It deletes the account's reporterStats and reviewers documents (every resolved case writes the first, whatever the flags
// say), and takes the account out of the challenges it opened, answered or was asked to vote on. A challenge keeps its
// labels, votes and decision. One page per kind per call; a changed challenge leaves its query, so the step converges.
func (r *FirestoreRepo) purgeReviewData(ctx context.Context, uid string) (done bool, err error) {
	for _, name := range []string{reporterStatsCollection, reviewersCollection} {
		if _, err := r.client.Collection(name).Doc(uid).Delete(ctx); err != nil {
			return false, fmt.Errorf("moderation: purge %s: %w", name, err)
		}
	}
	col := r.client.Collection(challengesCollection)
	done = true
	for _, q := range []firestore.Query{
		col.Where("challengerId", "==", uid), col.Where("postAuthorId", "==", uid), col.Where("assignedReviewers", "array-contains", uid),
	} {
		docs, err := q.Select().Limit(opsPage).Documents(ctx).GetAll()
		if err != nil {
			return false, fmt.Errorf("moderation: purge challenges: query: %w", err)
		}
		for _, s := range docs {
			if err := r.forgetInChallenge(ctx, s.Ref, uid); err != nil {
				return false, fmt.Errorf("moderation: purge challenge: %w", err)
			}
		}
		done = done && len(docs) < opsPage
	}
	return done, nil
}

// forgetInChallenge removes uid from one challenge in a transaction, because votes and answers change the same document.
func (r *FirestoreRepo) forgetInChallenge(ctx context.Context, ref *firestore.DocumentRef, uid string) error {
	return r.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		snap, err := tx.Get(ref)
		if status.Code(err) == codes.NotFound {
			return nil
		}
		if err != nil {
			return err
		}
		var c Challenge
		if err := snap.DataTo(&c); err != nil {
			return err
		}
		if !c.forget(uid) {
			return nil
		}
		if err := tx.Delete(ref.Collection(votesSubcollection).Doc(uid)); err != nil {
			return err
		}
		return tx.Set(ref, c)
	})
}

// forget takes uid out of the challenge and reports whether it was there. The author's own words go with them. A panel left
// too small to decide hands over to an operator, as RespondToChallenge does when it starts too small.
func (c *Challenge) forget(uid string) (changed bool) {
	if c.ChallengerID == uid {
		c.ChallengerID, c.IdempotencyKey, changed = "", "", true
	}
	if c.PostAuthorID == uid {
		c.PostAuthorID, c.AuthorResponse, c.ResponseKey, changed = "", "", "", true
	}
	if slices.Contains(c.AssignedReviewers, uid) {
		c.AssignedReviewers = slices.DeleteFunc(c.AssignedReviewers, func(id string) bool { return id == uid })
		changed = true
		if c.Stage == ChallengeStagePeerValidation && len(c.AssignedReviewers) < peerValidationQuorum {
			c.Stage = ChallengeStageOperatorReview
		}
	}
	return changed
}
