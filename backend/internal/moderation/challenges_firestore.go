package moderation

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"slices"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"
	"google.golang.org/api/iterator"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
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

// ReviewerFilter reports whether uid may review the challenge: whether they can see its post.
type ReviewerFilter func(ctx context.Context, uid string) (bool, error)

// sampleReviewers queries top-20 active reviewers from reviewers/{uid} and picks up to 5 that may review (nil: any)
// excluding author & challenger.
// The query needs the reviewers (active, reliabilityWeight DESC) composite index; an error is returned, never read as
// "no reviewers" (audit H5): a challenge created with none could never be voted on and would block the post forever.
func (r *FirestoreRepo) sampleReviewers(ctx context.Context, may ReviewerFilter, exclude ...string) ([]string, error) {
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
		if slices.Contains(exclude, uid) {
			continue
		}
		if may != nil {
			ok, err := may(ctx, uid)
			if err != nil {
				return nil, fmt.Errorf("moderation: reviewer visibility: %w", err)
			}
			if !ok {
				continue
			}
		}
		out = append(out, uid)
	}
	return out, nil
}

// settleTx stages what a step of c commits with it: the post's new label when the challenge was upheld, and the entries of
// the post's public log. A post deleted meanwhile gets neither (Update would fail the whole step). It reads the post, so
// call it before the transaction's writes.
func (r *FirestoreRepo) settleTx(tx *firestore.Transaction, c Challenge, entries ...ModLogEntry) (func() error, error) {
	post := r.client.Collection("posts").Doc(c.PostID)
	snap, err := tx.Get(post)
	if err != nil && status.Code(err) != codes.NotFound {
		return nil, fmt.Errorf("moderation: read challenged post: %w", err)
	}
	return func() error {
		if !snap.Exists() {
			return nil
		}
		if c.Status == ChallengeStatusUpheld {
			if err := tx.Update(post, []firestore.Update{{Path: "contentLabel", Value: string(c.ProposedLabel)}}); err != nil {
				return err
			}
		}
		for _, e := range entries {
			if err := tx.Create(post.Collection(modLogSubcollection).NewDoc(), e); err != nil {
				return err
			}
		}
		return nil
	}, nil
}

// getChallengeTx reads challenges/{id}: NOT_FOUND when it is missing.
func (r *FirestoreRepo) getChallengeTx(tx *firestore.Transaction, id string) (Challenge, error) {
	return decodeChallenge(tx.Get(r.client.Collection(challengesCollection).Doc(id)))
}

func decodeChallenge(snap *firestore.DocumentSnapshot, err error) (Challenge, error) {
	if status.Code(err) == codes.NotFound {
		return Challenge{}, errChallengeNotFound()
	}
	if err != nil {
		return Challenge{}, fmt.Errorf("moderation: read challenge: %w", err)
	}
	var c Challenge
	if err := snap.DataTo(&c); err != nil {
		return Challenge{}, fmt.Errorf("moderation: decode challenge: %w", err)
	}
	c.ID = snap.Ref.ID
	return c, nil
}

func errChallengeNotFound() error {
	return apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "challenge not found")
}

// GetChallenge returns one challenge, NOT_FOUND when it is missing.
func (r *FirestoreRepo) GetChallenge(ctx context.Context, id string) (Challenge, error) {
	return decodeChallenge(r.client.Collection(challengesCollection).Doc(id).Get(ctx))
}

// noteOutcome gives the challenger's reliability the outcome of their settled challenge. The decision stands whatever
// happens here, so a failure is only logged.
func (r *FirestoreRepo) noteOutcome(ctx context.Context, c Challenge, now time.Time) {
	err := r.UpdateReporterOutcome(ctx, c.ChallengerID, c.Status == ChallengeStatusUpheld, now)
	if err == nil {
		var st ReporterStats
		if st, err = r.GetReporterStats(ctx, c.ChallengerID); err == nil {
			err = r.SyncReviewerPool(ctx, c.ChallengerID, st.ReliabilityWeight, now)
		}
	}
	if err != nil {
		slog.WarnContext(ctx, "moderation_challenge_outcome_failed", "error", logger.ScrubErr(err).Error())
	}
}

// CreateChallenge creates challenges/{id} if no OPEN challenge exists for c.PostID and logs to modLog. The check and the
// writes are one transaction, so of two that arrive together one is refused. The challenger's earlier one with the same
// IdempotencyKey, settled or not, is answered as it is with replay true: a retry after a lost answer. The same key for
// another post or label is IDEMPOTENCY_KEY_REUSED. may filters the sampled reviewers.
func (r *FirestoreRepo) CreateChallenge(ctx context.Context, c Challenge, may ReviewerFilter) (out Challenge, replay bool, err error) {
	col := r.client.Collection(challengesCollection)
	open := col.Where("postId", "==", c.PostID).Where("status", "==", string(ChallengeStatusOpen)).Limit(1)
	if c.AssignedReviewers, err = r.sampleReviewers(ctx, may, c.PostAuthorID, c.ChallengerID); err != nil {
		return Challenge{}, false, err
	}
	err = r.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		out, replay = c, false
		if c.IdempotencyKey != "" {
			// By the key alone (an automatic index); another user's challenge under the same key is not a replay.
			sent, err := tx.Documents(col.Where("idempotencyKey", "==", c.IdempotencyKey).Limit(MaxListLimit)).GetAll()
			if err != nil {
				return fmt.Errorf("moderation: check challenge replay: %w", err)
			}
			for _, snap := range sent {
				e, err := decodeChallenge(snap, nil)
				if err != nil {
					return err
				}
				if e.ChallengerID != c.ChallengerID {
					continue
				}
				if e.PostID != c.PostID || e.ProposedLabel != c.ProposedLabel {
					return apierr.New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_IDEMPOTENCY_KEY_REUSED,
						"idempotency key reused with different request")
				}
				out, replay = e, true
				return nil
			}
		}
		snaps, err := tx.Documents(open).GetAll()
		if err != nil {
			// A failed check is not "none exists" (audit H5): creating then could duplicate an open challenge.
			return fmt.Errorf("moderation: check open challenges: %w", err)
		}
		if len(snaps) > 0 {
			return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_MODERATION_CONFLICT,
				"an active challenge already exists for this post")
		}
		settle, err := r.settleTx(tx, c, c.logOpened())
		if err != nil {
			return err
		}
		if err := tx.Create(col.Doc(c.ID), c); err != nil {
			return err
		}
		return settle()
	})
	if err != nil {
		return Challenge{}, false, err
	}
	return out, replay, nil
}

// RespondToChallenge records the post author's response and advances the challenge stage; the label an accepted one sets
// and the log entry commit with it. The response sent again under its own key answers the challenge as it is.
func (r *FirestoreRepo) RespondToChallenge(ctx context.Context, challengeID, authorUID, key string, accept bool, note string, now time.Time) (Challenge, error) {
	var updated Challenge
	replay := false
	err := r.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		replay = false
		c, err := r.getChallengeTx(tx, challengeID)
		if err != nil {
			return err
		}
		if c.PostAuthorID != authorUID {
			return apierr.New(connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, "only the post author can respond")
		}
		if key != "" && c.ResponseKey == key {
			updated, replay = c, true
			return nil
		}
		if c.Stage != ChallengeStageAuthorResponse || c.Status != ChallengeStatusOpen {
			return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_MODERATION_CONFLICT, "challenge is no longer awaiting author response")
		}
		c.ApplyAuthorResponse(accept, note, now)
		c.ResponseKey = key
		if c.Stage == ChallengeStagePeerValidation && len(c.AssignedReviewers) < peerValidationQuorum {
			// Too few reviewers were sampled to ever reach quorum (audit H5): the challenge would stay open forever and
			// block every later challenge on the post. An operator decides instead.
			c.Stage = ChallengeStageOperatorReview
		}
		entry := c.logReplied(now)
		if c.Status == ChallengeStatusUpheld {
			entry = c.logResolved(ModLogByAuthor, now)
		}
		settle, err := r.settleTx(tx, c, entry)
		if err != nil {
			return err
		}
		updated = c
		if err := tx.Set(r.client.Collection(challengesCollection).Doc(challengeID), c); err != nil {
			return err
		}
		return settle()
	})
	if err != nil {
		return Challenge{}, err
	}
	if !replay && updated.Status == ChallengeStatusUpheld {
		r.noteOutcome(ctx, updated, now)
	}
	return updated, nil
}

// VoteChallenge records a peer reviewer's vote and resolves or escalates at quorum; the label and the log entry commit
// with it. The same vote sent again answers the challenge as it is, also once it is settled.
func (r *FirestoreRepo) VoteChallenge(ctx context.Context, challengeID, voterUID string, vote ChallengeVoteValue, now time.Time) (Challenge, error) {
	ref := r.client.Collection(challengesCollection).Doc(challengeID)
	voteRef := ref.Collection(votesSubcollection).Doc(voterUID)
	var updated Challenge
	var resolved bool
	err := r.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		resolved = false
		c, err := r.getChallengeTx(tx, challengeID)
		if err != nil {
			return err
		}
		if !slices.Contains(c.AssignedReviewers, voterUID) {
			return apierr.New(connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, "caller is not an assigned reviewer")
		}
		prev, err := tx.Get(voteRef)
		if err != nil && status.Code(err) != codes.NotFound {
			return fmt.Errorf("moderation: read vote: %w", err)
		}
		if err == nil {
			var v challengeVoteDoc
			if err := prev.DataTo(&v); err != nil {
				return fmt.Errorf("moderation: decode vote: %w", err)
			}
			if v.Vote != string(vote) {
				return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_ALREADY_VOTED, "already voted on this challenge")
			}
			updated = c
			return nil
		}
		if c.Stage != ChallengeStagePeerValidation || c.Status != ChallengeStatusOpen {
			return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_MODERATION_CONFLICT, "challenge is not in peer validation")
		}
		resolved = c.ApplyPeerVote(vote, now)
		var entries []ModLogEntry
		if resolved {
			entries = append(entries, c.logResolved(ModLogByReaders, now))
		}
		settle, err := r.settleTx(tx, c, entries...)
		if err != nil {
			return err
		}
		updated = c
		if err := tx.Create(voteRef, challengeVoteDoc{Vote: string(vote), CreatedAt: now.UTC()}); err != nil {
			return err
		}
		if err := tx.Set(ref, c); err != nil {
			return err
		}
		return settle()
	})
	if err != nil {
		return Challenge{}, err
	}
	if resolved {
		r.noteOutcome(ctx, updated, now)
	}
	return updated, nil
}

// ResolveChallengeByOperator closes a challenge from opsctl. note stays on the challenge: the public log only says that a
// moderator decided.
func (r *FirestoreRepo) ResolveChallengeByOperator(ctx context.Context, challengeID string, upheld bool, note string, now time.Time) (Challenge, error) {
	var updated Challenge
	err := r.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		c, err := r.getChallengeTx(tx, challengeID)
		if err != nil {
			return err
		}
		c.ApplyOperatorResolution(upheld, now)
		c.OperatorNote = note
		settle, err := r.settleTx(tx, c, c.logResolved(ModLogByModerator, now))
		if err != nil {
			return err
		}
		updated = c
		if err := tx.Set(r.client.Collection(challengesCollection).Doc(challengeID), c); err != nil {
			return err
		}
		return settle()
	})
	if err != nil {
		return Challenge{}, err
	}
	r.noteOutcome(ctx, updated, now)
	return updated, nil
}

// ModLogPage is one page of a post's public log, newest first. Next is "" on the last one.
type ModLogPage struct {
	Entries []ModLogEntry
	Next    string
	// Active is the post's open challenge, if any.
	Active *Challenge
}

// pageLimit is a page size of 1..MaxListLimit: the default for none, the largest for more.
func pageLimit(n int) int {
	if n <= 0 {
		return DefaultListLimit
	}
	return min(n, MaxListLimit)
}

// GetPostModLog reads up to limit sanitized entries from posts/{postID}/modLog after token and any open challenge.
// ErrBadPageToken: token is not one of this post's.
func (r *FirestoreRepo) GetPostModLog(ctx context.Context, postID string, limit int, token string) (ModLogPage, error) {
	limit = pageLimit(limit)
	binding := "moderation|modlog|" + postID
	q := r.client.Collection("posts").Doc(postID).Collection(modLogSubcollection).
		OrderBy("createdAt", firestore.Desc).OrderBy(firestore.DocumentID, firestore.Desc)
	if token != "" {
		cur, err := r.openPage(binding, token)
		if err != nil {
			return ModLogPage{}, err
		}
		q = q.StartAfter(cur.CreatedAt, cur.DocID)
	}
	iter := q.Limit(limit + 1).Documents(ctx)
	defer iter.Stop()
	var entries []ModLogEntry
	for {
		snap, err := iter.Next()
		if err == iterator.Done {
			break
		}
		if err != nil {
			return ModLogPage{}, err
		}
		var e ModLogEntry
		if err := snap.DataTo(&e); err != nil {
			return ModLogPage{}, err
		}
		e.ID = snap.Ref.ID
		entries = append(entries, e)
	}
	page := ModLogPage{Entries: entries}
	if len(entries) > limit {
		page.Entries = entries[:limit]
		last := page.Entries[limit-1]
		page.Next = r.sealPage(binding, last.CreatedAt, last.ID)
	}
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
			page.Active = &c
		}
	}
	return page, nil
}

// ListPendingChallenges returns PEER_VALIDATION challenges assigned to reviewerUID.
func (r *FirestoreRepo) ListPendingChallenges(ctx context.Context, reviewerUID string, limit int) ([]Challenge, error) {
	limit = pageLimit(limit)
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
	limit = pageLimit(limit)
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
