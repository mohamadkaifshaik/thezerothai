package moderation

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"
	"google.golang.org/api/iterator"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

type reviewerPoolDoc struct {
	UID               string    `firestore:"uid"`
	ReliabilityWeight float64   `firestore:"reliabilityWeight"`
	Active            bool      `firestore:"active"`
	UpdatedAt         time.Time `firestore:"updatedAt"`
}

type challengeVoteDoc struct {
	Vote      string    `firestore:"vote"`
	CreatedAt time.Time `firestore:"createdAt"`
}

// SyncReviewerPool keeps reviewers/{uid} updated whenever reliability changes.
func (r *FirestoreRepo) SyncReviewerPool(ctx context.Context, uid string, reliability float64, now time.Time) error {
	if r == nil || r.client == nil || uid == "" {
		return nil
	}
	w := ClampReliability(reliability)
	_, err := r.client.Collection(reviewersCollection).Doc(uid).Set(ctx, reviewerPoolDoc{
		UID:               uid,
		ReliabilityWeight: w,
		Active:            w >= 1.0,
		UpdatedAt:         now.UTC(),
	})
	return err
}

// sampleReviewers queries top-20 active reviewers from reviewers/{uid} and picks up to 5 excluding author & challenger.
// The query needs the reviewers (active, reliabilityWeight DESC) composite index; an error is returned, never read as
// "no reviewers" (audit H5): a challenge created with none could never be voted on and would block the post forever.
func (r *FirestoreRepo) sampleReviewers(ctx context.Context, exclude ...string) ([]string, error) {
	iter := r.client.Collection(reviewersCollection).
		Where("active", "==", true).
		OrderBy("reliabilityWeight", firestore.Desc).
		Limit(20).
		Documents(ctx)
	defer iter.Stop()
	var out []string
	for len(out) < maxSampledReviewers {
		snap, err := iter.Next()
		if errors.Is(err, iterator.Done) {
			break
		}
		if err != nil {
			return nil, fmt.Errorf("moderation: sample reviewers: %w", err)
		}
		uid := snap.Ref.ID
		if !slices.Contains(exclude, uid) {
			out = append(out, uid)
		}
	}
	return out, nil
}

// AppendModLog writes one sanitized entry to posts/{postID}/modLog/{entryID}.
func (r *FirestoreRepo) AppendModLog(ctx context.Context, postID string, entry ModLogEntry) error {
	if r == nil || r.client == nil || postID == "" {
		return nil
	}
	ref := r.client.Collection("posts").Doc(postID).Collection(modLogSubcollection).NewDoc()
	_, err := ref.Set(ctx, entry)
	return err
}

// CreateChallenge creates challenges/{id} if no OPEN challenge exists for c.PostID and logs to modLog. The check and the
// write are one transaction, so of two that arrive together one is refused. The challenger's open one with the same
// IdempotencyKey is answered as it is: a retry after a lost answer.
func (r *FirestoreRepo) CreateChallenge(ctx context.Context, c Challenge) (Challenge, error) {
	open := r.client.Collection(challengesCollection).
		Where("postId", "==", c.PostID).
		Where("status", "==", string(ChallengeStatusOpen)).
		Limit(1)
	reviewers, err := r.sampleReviewers(ctx, c.PostAuthorID, c.ChallengerID)
	if err != nil {
		return Challenge{}, err
	}
	c.AssignedReviewers = reviewers
	ref := r.client.Collection(challengesCollection).Doc(c.ID)
	var existing *Challenge
	err = r.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		existing = nil
		snaps, err := tx.Documents(open).GetAll()
		if err != nil {
			// A failed check is not "none exists" (audit H5): creating then could duplicate an open challenge.
			return fmt.Errorf("moderation: check open challenges: %w", err)
		}
		if len(snaps) == 0 {
			return tx.Create(ref, c)
		}
		var e Challenge
		if err := snaps[0].DataTo(&e); err != nil {
			return err
		}
		if c.IdempotencyKey == "" || e.IdempotencyKey != c.IdempotencyKey || e.ChallengerID != c.ChallengerID {
			return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_MODERATION_CONFLICT,
				"an active challenge already exists for this post")
		}
		e.ID = snaps[0].Ref.ID
		existing = &e
		return nil
	})
	if err != nil {
		return Challenge{}, err
	}
	if existing != nil {
		return *existing, nil
	}
	_ = r.AppendModLog(ctx, c.PostID, c.logOpened())
	return c, nil
}

// RespondToChallenge records the post author's response and advances the challenge stage.
func (r *FirestoreRepo) RespondToChallenge(ctx context.Context, challengeID, authorUID string, accept bool, note string, now time.Time) (Challenge, error) {
	ref := r.client.Collection(challengesCollection).Doc(challengeID)
	var updated Challenge
	err := r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		snap, err := tx.Get(ref)
		if err != nil {
			if status.Code(err) == codes.NotFound {
				return apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "challenge not found")
			}
			return err
		}
		var c Challenge
		if err := snap.DataTo(&c); err != nil {
			return err
		}
		c.ID = challengeID
		if c.PostAuthorID != authorUID {
			return apierr.New(connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, "only the post author can respond")
		}
		if c.Stage != ChallengeStageAuthorResponse || c.Status != ChallengeStatusOpen {
			return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_MODERATION_CONFLICT, "challenge is no longer awaiting author response")
		}
		c.ApplyAuthorResponse(accept, note, now)
		if c.Stage == ChallengeStagePeerValidation && len(c.AssignedReviewers) < peerValidationQuorum {
			// Too few reviewers were sampled to ever reach quorum (audit H5): the challenge would stay open forever and
			// block every later challenge on the post. An operator decides instead.
			c.Stage = ChallengeStageOperatorReview
		}
		updated = c
		return tx.Set(ref, c)
	})
	if err != nil {
		return Challenge{}, err
	}
	if updated.Status == ChallengeStatusUpheld {
		_, _ = r.client.Collection("posts").Doc(updated.PostID).Update(ctx, []firestore.Update{
			{Path: "contentLabel", Value: string(updated.ProposedLabel)},
		})
		_ = r.AppendModLog(ctx, updated.PostID, updated.logResolved(ModLogByAuthor, now))
		_ = r.UpdateReporterOutcome(ctx, updated.ChallengerID, true, now)
	} else {
		_ = r.AppendModLog(ctx, updated.PostID, updated.logReplied(now))
	}
	return updated, nil
}

// VoteChallenge records a peer reviewer's vote and resolves or escalates at quorum.
func (r *FirestoreRepo) VoteChallenge(ctx context.Context, challengeID, voterUID string, vote ChallengeVoteValue, now time.Time) (Challenge, error) {
	ref := r.client.Collection(challengesCollection).Doc(challengeID)
	voteRef := ref.Collection(votesSubcollection).Doc(voterUID)
	var updated Challenge
	var resolved bool
	err := r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		snap, err := tx.Get(ref)
		if err != nil {
			if status.Code(err) == codes.NotFound {
				return apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "challenge not found")
			}
			return err
		}
		var c Challenge
		if err := snap.DataTo(&c); err != nil {
			return err
		}
		c.ID = challengeID
		if c.Stage != ChallengeStagePeerValidation || c.Status != ChallengeStatusOpen {
			return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_MODERATION_CONFLICT, "challenge is not in peer validation")
		}
		if !slices.Contains(c.AssignedReviewers, voterUID) {
			return apierr.New(connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, "caller is not an assigned reviewer")
		}
		if _, err := tx.Get(voteRef); err == nil {
			return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_ALREADY_VOTED, "already voted on this challenge")
		}
		resolved = c.ApplyPeerVote(vote, now)
		updated = c
		if err := tx.Create(voteRef, challengeVoteDoc{Vote: string(vote), CreatedAt: now.UTC()}); err != nil {
			return err
		}
		return tx.Set(ref, c)
	})
	if err != nil {
		return Challenge{}, err
	}
	if resolved {
		upheld := updated.Status == ChallengeStatusUpheld
		if upheld {
			_, _ = r.client.Collection("posts").Doc(updated.PostID).Update(ctx, []firestore.Update{
				{Path: "contentLabel", Value: string(updated.ProposedLabel)},
			})
		}
		_ = r.AppendModLog(ctx, updated.PostID, updated.logResolved(ModLogByReaders, now))
		_ = r.UpdateReporterOutcome(ctx, updated.ChallengerID, upheld, now)
		if st, err := r.GetReporterStats(ctx, updated.ChallengerID); err == nil {
			_ = r.SyncReviewerPool(ctx, updated.ChallengerID, st.ReliabilityWeight, now)
		}
	}
	return updated, nil
}

// ResolveChallengeByOperator closes a challenge from opsctl. note stays on the challenge: the public log only says that a
// moderator decided.
func (r *FirestoreRepo) ResolveChallengeByOperator(ctx context.Context, challengeID string, upheld bool, note string, now time.Time) (Challenge, error) {
	ref := r.client.Collection(challengesCollection).Doc(challengeID)
	var updated Challenge
	err := r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		snap, err := tx.Get(ref)
		if err != nil {
			return err
		}
		var c Challenge
		if err := snap.DataTo(&c); err != nil {
			return err
		}
		c.ID = challengeID
		c.ApplyOperatorResolution(upheld, now)
		c.OperatorNote = note
		updated = c
		return tx.Set(ref, c)
	})
	if err != nil {
		return Challenge{}, err
	}
	if upheld {
		_, _ = r.client.Collection("posts").Doc(updated.PostID).Update(ctx, []firestore.Update{
			{Path: "contentLabel", Value: string(updated.ProposedLabel)},
		})
	}
	_ = r.AppendModLog(ctx, updated.PostID, updated.logResolved(ModLogByModerator, now))
	_ = r.UpdateReporterOutcome(ctx, updated.ChallengerID, upheld, now)
	return updated, nil
}

// GetPostModLog reads up to limit sanitized entries from posts/{postID}/modLog and any open challenge.
func (r *FirestoreRepo) GetPostModLog(ctx context.Context, postID string, limit int) ([]ModLogEntry, *Challenge, error) {
	if limit <= 0 || limit > MaxListLimit {
		limit = DefaultListLimit
	}
	iter := r.client.Collection("posts").Doc(postID).Collection(modLogSubcollection).
		OrderBy("createdAt", firestore.Desc).
		Limit(limit).
		Documents(ctx)
	defer iter.Stop()
	var entries []ModLogEntry
	for {
		snap, err := iter.Next()
		if err == iterator.Done {
			break
		}
		if err != nil {
			return nil, nil, err
		}
		var e ModLogEntry
		if err := snap.DataTo(&e); err != nil {
			return nil, nil, err
		}
		e.ID = snap.Ref.ID
		entries = append(entries, e)
	}
	var active *Challenge
	cIter := r.client.Collection(challengesCollection).
		Where("postId", "==", postID).
		Where("status", "==", string(ChallengeStatusOpen)).
		Limit(1).
		Documents(ctx)
	defer cIter.Stop()
	if snap, err := cIter.Next(); err == nil {
		var c Challenge
		if err := snap.DataTo(&c); err == nil {
			c.ID = snap.Ref.ID
			active = &c
		}
	}
	return entries, active, nil
}

// ListPendingChallenges returns PEER_VALIDATION challenges assigned to reviewerUID.
func (r *FirestoreRepo) ListPendingChallenges(ctx context.Context, reviewerUID string, limit int) ([]Challenge, error) {
	if limit <= 0 || limit > MaxListLimit {
		limit = DefaultListLimit
	}
	iter := r.client.Collection(challengesCollection).
		Where("stage", "==", string(ChallengeStagePeerValidation)).
		Where("assignedReviewers", "array-contains", reviewerUID).
		Limit(limit).
		Documents(ctx)
	defer iter.Stop()
	var out []Challenge
	for {
		snap, err := iter.Next()
		if err == iterator.Done {
			break
		}
		if err != nil {
			return nil, err
		}
		var c Challenge
		if err := snap.DataTo(&c); err != nil {
			return nil, err
		}
		c.ID = snap.Ref.ID
		out = append(out, c)
	}
	return out, nil
}

// ListOperatorChallenges returns challenges awaiting operator review for opsctl.
func (r *FirestoreRepo) ListOperatorChallenges(ctx context.Context, limit int) ([]Challenge, error) {
	if limit <= 0 || limit > MaxListLimit {
		limit = DefaultListLimit
	}
	iter := r.client.Collection(challengesCollection).
		Where("stage", "==", string(ChallengeStageOperatorReview)).
		Limit(limit).
		Documents(ctx)
	defer iter.Stop()
	var out []Challenge
	for {
		snap, err := iter.Next()
		if err == iterator.Done {
			break
		}
		if err != nil {
			return nil, err
		}
		var c Challenge
		if err := snap.DataTo(&c); err != nil {
			return nil, err
		}
		c.ID = snap.Ref.ID
		out = append(out, c)
	}
	return out, nil
}
