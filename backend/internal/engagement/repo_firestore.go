// repo_firestore.go is the Firestore implementation of Repo. Collections owned here:
// likes/{postId}_{uid}, reposts/{postId}_{uid} and userLikes/{uid} (bookmarks: repo_bookmarks.go). Every write that touches another module's
// document goes through that module's seam (posts.EngagementWriter, identity.Counters), appended to the batch or
// transaction this file commits.
//
// No query here has an ordering or a composite index: the like and repost docs are addressed by id.
package engagement

import (
	"context"
	"errors"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/snowflake"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	likesCollection     = "likes"
	postsCollection     = "posts" // read only by Unlike's fallback, to tell "post gone" from "like absent"
	repostsCollection   = "reposts"
	userLikesCollection = "userLikes"

	// txTimeout bounds one like/repost transaction (all attempts), like posts' createTxTimeout.
	txTimeout = 5 * time.Second
	// trimTimeout bounds the best-effort userLikes trim, which runs on a context detached from the request.
	trimTimeout = 2 * time.Second
	// maxTxRuns bounds the outer re-runs after the SDK's own attempts lost the lock race (a hot post, or ten
	// concurrent calls of one user): jittered, so concurrent callers de-synchronise.
	maxTxRuns          = 4
	txBackoff          = 20 * time.Millisecond
	maxBatchAttempts   = 4
	batchRetryBackoff  = 25 * time.Millisecond
	maxIDCollisionRuns = 2
	// maxUndoRuns bounds UndoRepost's read-then-commit rounds when the repost keeps changing under the batch (the same
	// user reposting and undoing from several devices at once).
	maxUndoRuns = 3
)

// IDGenerator draws REPOST post ids (*snowflake.Node).
type IDGenerator interface{ Generate() string }

// WriteDeps are the collaborators of the write paths.
type WriteDeps struct {
	Writer   posts.EngagementWriter
	Counters identity.Counters
	IDs      IDGenerator
	// Idempotency stores the idempotency docs of AddBookmark and RemoveBookmark; only they use it.
	Idempotency *idempotency.Store
	// Views stages a view's shard increment and rollup marker (posts owns them); only RecordImpressions uses it.
	Views posts.ViewWriter
	// Stats stages the post author's creator stats (F2, identity owns users/{uid}/dailyStats): +1 engagement per like or
	// repost received on the cold path, -1 per undo, in the same unit of work as the counter. Nil stages nothing.
	Stats identity.StatsWriter
}

// stageEngagementStat stages delta on author's engagements for today when the counter write took the cold path (a
// hot write's engagement is staged by the counter rollup when it folds the shard, never here too) and the actor is
// not the author. It must share the unit of work of the counter's Exists-preconditioned Update (identity.StatsWriter).
func (r *FirestoreRepo) stageEngagementStat(b store.Batch, author, actor string, delta, known int64) {
	if r.w.Stats == nil || author == "" || author == actor || r.w.Writer.Hot(known) {
		return
	}
	// The actor's uid picks the author day's shard, so a like and its unlike land on the same doc.
	r.w.Stats.StageDaily(b, author, identity.StatsDay(r.now()), actor, identity.DailyDelta{Engagements: delta})
}

// FirestoreRepo implements Repo (and Eraser, Exporter, the job's queries) against the shared client.
type FirestoreRepo struct {
	client *firestore.Client
	w      WriteDeps
	now    func() time.Time
	// Test seams for the batch retry loop; nil means the real commit and jittered wait.
	commitBatch func(ctx context.Context, b *store.FirestoreBatch) error
	backoff     func(ctx context.Context, ceiling time.Duration) error
}

// NewFirestoreRepo builds the repo.
func NewFirestoreRepo(client *firestore.Client, w WriteDeps) *FirestoreRepo {
	return &FirestoreRepo{client: client, w: w, now: time.Now}
}

var _ Repo = (*FirestoreRepo)(nil)

type likeDoc struct {
	PostID    string    `firestore:"postId"`
	UID       string    `firestore:"uid"`
	CreatedAt time.Time `firestore:"createdAt"`
}

type repostDoc struct {
	PostID       string    `firestore:"postId"`
	UID          string    `firestore:"uid"`
	RepostPostID string    `firestore:"repostPostId"`
	CreatedAt    time.Time `firestore:"createdAt"`
}

type userLikesDoc struct {
	Recent        []string `firestore:"recent"`
	RecentReposts []string `firestore:"recentReposts"`
	// Bookmarks is the complete bookmark set. Only repo_bookmarks.go writes it, always field-level.
	Bookmarks []string `firestore:"bookmarks"`
	// PollVotes is the viewer's poll choices, absent on documents written before polls.
	PollVotes []string `firestore:"pollVotes"`
}

func docID(postID, uid string) string { return postID + "_" + uid }

func (r *FirestoreRepo) likeRef(postID, uid string) *firestore.DocumentRef {
	return r.client.Collection(likesCollection).Doc(docID(postID, uid))
}

func (r *FirestoreRepo) repostRef(postID, uid string) *firestore.DocumentRef {
	return r.client.Collection(repostsCollection).Doc(docID(postID, uid))
}

func (r *FirestoreRepo) userLikesRef(uid string) *firestore.DocumentRef {
	return r.client.Collection(userLikesCollection).Doc(uid)
}

func (r *FirestoreRepo) ready() error {
	if r.w.Writer == nil || r.w.Counters == nil || r.w.IDs == nil {
		return errors.New("engagement: repo has no writers configured")
	}
	return nil
}

// LoadUserLikes implements Repo.
func (r *FirestoreRepo) LoadUserLikes(ctx context.Context, uid string) (UserLikes, error) {
	snap, err := r.userLikesRef(uid).Get(ctx)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return UserLikes{}, nil
		}
		return UserLikes{}, fmt.Errorf("engagement: get userLikes: %w", err)
	}
	var d userLikesDoc
	if err := snap.DataTo(&d); err != nil {
		return UserLikes{}, fmt.Errorf("engagement: decode userLikes: %w", err)
	}
	return UserLikes(d), nil
}

// runTx runs fn in a transaction, re-running it a bounded number of times when
// Firestore reports contention (Aborted) after its own attempts. It returns the number of body runs.
func (r *FirestoreRepo) runTx(ctx context.Context, fn store.TxnFunc) (int, error) {
	ctx, cancel := context.WithTimeout(ctx, txTimeout)
	defer cancel()
	total := 0
	var err error
	for run := 0; run < maxTxRuns; run++ {
		if run > 0 {
			if werr := store.Wait(ctx, txBackoff<<(run-1)); werr != nil {
				return total, werr
			}
		}
		var n int
		n, err = store.RunTransaction(ctx, r.client, fn)
		total += n
		if !store.IsContention(err) {
			break
		}
	}
	return total, err
}

// Like implements Repo: one transaction that writes the like doc, likeCount and userLikes. On a hot post
// (p.Known at or above HOT_COUNTER_THRESHOLD) the count goes to the post's shards, which carry no precondition, so the
// transaction first reads the post (GuardHot): a post that is gone is still ErrPostGone with nothing written.
func (r *FirestoreRepo) Like(ctx context.Context, p LikeParams) (bool, error) {
	if err := r.ready(); err != nil {
		return false, err
	}
	var committed func()
	attempts, err := r.runTx(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		committed = nil
		if err := r.w.Writer.GuardHot(tx, p.PostID, p.Known); err != nil {
			return err
		}
		b := store.NewFirestoreTxBatch(tx)
		now := r.now().UTC()
		b.Create(r.likeRef(p.PostID, p.UID), likeDoc{PostID: p.PostID, UID: p.UID, CreatedAt: now})
		done := r.w.Writer.StageLikeCount(b, p.PostID, 1, p.Known)
		r.stageEngagementStat(b, p.AuthorID, p.UID, 1, p.Known)
		b.Set(r.userLikesRef(p.UID), map[string]any{
			"recent": firestore.ArrayUnion(p.PostID), "updatedAt": now,
		}, firestore.MergeAll)
		if err := b.Err(); err != nil {
			return err
		}
		committed = done
		return nil
	})
	store.NoteTxnAttempts(ctx, "engagement_txn_contention", attempts)
	if errors.Is(err, posts.ErrNotFound) {
		return false, ErrPostGone // the hot path's read found no post
	}
	switch status.Code(err) {
	case codes.OK:
		committed()
		return false, nil
	case codes.AlreadyExists:
		return true, nil // the like exists: a replay, nothing was written
	case codes.NotFound:
		return false, ErrPostGone // the Update of likeCount found no post
	default:
		return false, err
	}
}

func (r *FirestoreRepo) newBatch() *store.FirestoreBatch {
	return store.NewFirestoreBatch(r.client)
}

func (r *FirestoreRepo) retryConfig() store.RetryConfig {
	return store.RetryConfig{MaxAttempts: maxBatchAttempts, Backoff: batchRetryBackoff, Commit: r.commitBatch, Sleep: r.backoff}
}

// Unlike implements Repo: one blind batch (Delete with Exists, likeCount -1, ArrayRemove). A failed
// precondition is ambiguous (the like is absent, or the post is gone), so the post is read: while it exists the
// unlike is the 0-write no-op, and only a gone post is retried once without the counter (failing again is the
// no-op). On a hot post (known) the -1 is a shard write with no precondition, so the like's Exists is the batch's
// only one: a failure means the like is absent, and the post read ends it as the same no-op. A hot unlike of a post
// that is gone still commits: the like is deleted, and a shard -1 plus a counter marker are written under the gone
// post; the next rollup tick finds the post gone through that marker and deletes its shards (the gone path), so
// nothing is left behind.
//
// authorID is the post's author ("" when it was not found): their engagements for today move by -1 with the counter,
// and the retry without the counter drops the stat too.
func (r *FirestoreRepo) Unlike(ctx context.Context, uid, postID string, known int64, authorID string) (bool, error) {
	if err := r.ready(); err != nil {
		return false, err
	}
	remove := func(b store.Batch) {
		b.Set(r.userLikesRef(uid), map[string]any{
			"recent": firestore.ArrayRemove(postID), "updatedAt": r.now().UTC(),
		}, firestore.MergeAll)
	}
	committed := func() {}
	res, err := store.CommitWithRetry(ctx, r.newBatch, r.retryConfig(), func(b store.Batch) {
		b.Delete(r.likeRef(postID, uid), firestore.Exists)
		committed = r.w.Writer.StageLikeCount(b, postID, -1, known)
		r.stageEngagementStat(b, authorID, uid, -1, known)
		remove(b)
	})
	store.NoteTxnAttempts(ctx, "engagement_txn_contention", res.Attempts)
	if err != nil {
		return false, fmt.Errorf("engagement: unlike: %w", err)
	}
	if res.Committed {
		committed()
		return true, nil
	}
	// The failed precondition is ambiguous, so settle it before the counter-less retry. While the post exists, the
	// like was absent when the batch ran: that is the no-op. Retrying without the counter there would race a
	// concurrent Like (it creates the doc and +1 in between, the retry deletes the doc and skips the -1), leaving
	// likeCount one too high for good. Only a post that is gone takes the counter-less delete.
	if _, gerr := r.client.Collection(postsCollection).Doc(postID).Get(ctx); gerr == nil {
		return false, nil
	} else if status.Code(gerr) != codes.NotFound {
		return false, fmt.Errorf("engagement: unlike: read post: %w", gerr)
	}
	res, err = store.CommitWithRetry(ctx, r.newBatch, r.retryConfig(), func(b store.Batch) {
		b.Delete(r.likeRef(postID, uid), firestore.Exists)
		remove(b)
	})
	if err != nil {
		return false, fmt.Errorf("engagement: unlike (post gone): %w", err)
	}
	return res.Committed, nil
}

// Repost implements Repo: one transaction that writes the reposts doc, REPOST post, repostCount,
// postsCount and userLikes. The REPOST id is drawn inside every attempt (the settle watermark).
func (r *FirestoreRepo) Repost(ctx context.Context, p RepostParams) (RepostResult, error) {
	if err := r.ready(); err != nil {
		return RepostResult{}, err
	}
	var err error
	for try := 0; try <= maxIDCollisionRuns; try++ {
		var post *posts.Post
		var committed func()
		var attempts int
		attempts, err = r.runTx(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
			post, committed = nil, nil
			id := r.w.IDs.Generate()
			createdAt, err := snowflake.Time(id)
			if err != nil {
				return fmt.Errorf("engagement: %w", err)
			}
			np := posts.NewRepostPost(id, createdAt, p.Author, p.SnapshotVersion, p.Original)
			// A hot original's repostCount goes to its shards: read it first (before any write) so a gone one is
			// still ErrPostGone with nothing written.
			if err := r.w.Writer.GuardHot(tx, p.Original.ID, p.Original.RepostCount); err != nil {
				return err
			}
			b := store.NewFirestoreTxBatch(tx)
			b.Create(r.repostRef(p.Original.ID, p.UID), repostDoc{PostID: p.Original.ID, UID: p.UID, RepostPostID: id, CreatedAt: createdAt.UTC()})
			r.w.Writer.StageRepost(b, np)
			done := r.w.Writer.StageRepostCount(b, p.Original.ID, 1, p.Original.RepostCount)
			r.stageEngagementStat(b, p.Original.AuthorID, p.UID, 1, p.Original.RepostCount)
			r.w.Counters.AddPostsCount(b, p.UID, 1)
			b.Set(r.userLikesRef(p.UID), map[string]any{
				"recentReposts": firestore.ArrayUnion(p.Original.ID), "updatedAt": createdAt.UTC(),
			}, firestore.MergeAll)
			if err := b.Err(); err != nil {
				return err
			}
			post, committed = np, done
			return nil
		})
		store.NoteTxnAttempts(ctx, "engagement_txn_contention", attempts)
		if errors.Is(err, posts.ErrNotFound) {
			return RepostResult{}, ErrPostGone
		}
		switch status.Code(err) {
		case codes.OK:
			committed()
			return RepostResult{Post: post}, nil
		case codes.NotFound:
			return RepostResult{}, ErrPostGone
		case codes.AlreadyExists:
			// Either the reposts doc exists (a replay: return the repost it points to) or the drawn REPOST id
			// collided (practically never: draw again).
			snap, gerr := r.repostRef(p.Original.ID, p.UID).Get(ctx)
			if gerr == nil {
				var d repostDoc
				if derr := snap.DataTo(&d); derr != nil {
					return RepostResult{}, fmt.Errorf("engagement: decode repost: %w", derr)
				}
				return RepostResult{ReplayPostID: d.RepostPostID}, nil
			}
			if status.Code(gerr) != codes.NotFound {
				return RepostResult{}, fmt.Errorf("engagement: get repost: %w", gerr)
			}
			continue
		default:
			return RepostResult{}, err
		}
	}
	return RepostResult{}, fmt.Errorf("engagement: repost id collided %d times: %w", maxIDCollisionRuns+1, err)
}

// UndoRepost implements Repo: it reads reposts/{id}, then commits one batch guarded by that read's update time, so the
// batch deletes exactly the repost it read and the REPOST post that repost points to. known is the original's
// repostCount as the service read it (0 when it was not found): it routes the -1 to the shards on a hot original,
// like Unlike, so an undo never writes a hot post's own doc. authorID is the original's author ("" when it was not
// found): their engagements for today move by -1 with the repostCount, never in the retry without it.
//
// A failed precondition is ambiguous: the repost was undone or recreated since the read, or (cold) the original is
// gone. The original is read to tell them apart. While it exists the counter-less retry is never taken (it would race
// a concurrent Repost, leaving repostCount one too high for good, the race Unlike closed): the repost doc is read
// again instead, so a repost that is now absent is the no-op and one recreated in between is the one undone. Only an
// original that is gone takes the delete without the counter.
func (r *FirestoreRepo) UndoRepost(ctx context.Context, uid, originalID string, known int64, authorID string) (UndoResult, error) {
	if err := r.ready(); err != nil {
		return UndoResult{}, err
	}
	for run := 0; run < maxUndoRuns; run++ {
		snap, err := r.repostRef(originalID, uid).Get(ctx)
		if err != nil {
			if status.Code(err) == codes.NotFound {
				return UndoResult{}, nil
			}
			return UndoResult{}, fmt.Errorf("engagement: get repost: %w", err)
		}
		var d repostDoc
		if err := snap.DataTo(&d); err != nil {
			return UndoResult{}, fmt.Errorf("engagement: decode repost: %w", err)
		}
		ok, err := r.commitUndo(ctx, uid, originalID, snap.UpdateTime, d.RepostPostID, known, authorID, true)
		if err != nil {
			return UndoResult{}, fmt.Errorf("engagement: undo repost: %w", err)
		}
		if ok {
			return UndoResult{Removed: true, RepostPostID: d.RepostPostID}, nil
		}
		if _, gerr := r.client.Collection(postsCollection).Doc(originalID).Get(ctx); gerr == nil {
			continue // the repost changed under the batch: read it again
		} else if status.Code(gerr) != codes.NotFound {
			return UndoResult{}, fmt.Errorf("engagement: undo repost: read original: %w", gerr)
		}
		ok, err = r.commitUndo(ctx, uid, originalID, snap.UpdateTime, d.RepostPostID, 0, "", false)
		if err != nil {
			return UndoResult{}, fmt.Errorf("engagement: undo repost (original gone): %w", err)
		}
		if ok {
			return UndoResult{Removed: true, RepostPostID: d.RepostPostID}, nil
		}
	}
	return UndoResult{}, fmt.Errorf("engagement: undo repost: the repost changed %d times during the undo", maxUndoRuns)
}

// commitUndo is UndoRepost's batch: the reposts doc (only as read at readAt), its REPOST post, postsCount and
// userLikes, plus with withCount the original's repostCount and the creator stat. It reports whether it committed.
func (r *FirestoreRepo) commitUndo(ctx context.Context, uid, originalID string, readAt time.Time, repostPostID string, known int64, authorID string, withCount bool) (bool, error) {
	committed := func() {}
	res, err := store.CommitWithRetry(ctx, r.newBatch, r.retryConfig(), func(b store.Batch) {
		b.Delete(r.repostRef(originalID, uid), firestore.LastUpdateTime(readAt))
		r.w.Writer.StageDelete(b, repostPostID, false)
		if withCount {
			committed = r.w.Writer.StageRepostCount(b, originalID, -1, known)
			r.stageEngagementStat(b, authorID, uid, -1, known)
		}
		r.w.Counters.AddPostsCount(b, uid, -1)
		b.Set(r.userLikesRef(uid), map[string]any{
			"recentReposts": firestore.ArrayRemove(originalID), "updatedAt": r.now().UTC(),
		}, firestore.MergeAll)
	})
	store.NoteTxnAttempts(ctx, "engagement_txn_contention", res.Attempts)
	if err != nil {
		return false, err
	}
	if res.Committed {
		committed()
	}
	return res.Committed, nil
}

// TrimLikes implements Repo: one field-level Update, no read (D8). Like TrimPollVotes it never creates the document, so a
// trim that races the account-deletion eraser cannot bring it back. A missing document is success.
func (r *FirestoreRepo) TrimLikes(ctx context.Context, uid string, recent, reposts []string) error {
	upd := []firestore.Update{{Path: "updatedAt", Value: r.now().UTC()}}
	if len(recent) > 0 {
		upd = append(upd, firestore.Update{Path: "recent", Value: firestore.ArrayRemove(toAny(recent)...)})
	}
	if len(reposts) > 0 {
		upd = append(upd, firestore.Update{Path: "recentReposts", Value: firestore.ArrayRemove(toAny(reposts)...)})
	}
	if _, err := r.userLikesRef(uid).Update(ctx, upd); err != nil && status.Code(err) != codes.NotFound {
		return fmt.Errorf("engagement: trim userLikes: %w", err)
	}
	return nil
}

func toAny(ss []string) []any {
	out := make([]any, len(ss))
	for i, s := range ss {
		out[i] = s
	}
	return out
}

// StageRelease appends the blind delete of reposts/{originalID}_{uid} to a DeletePost batch (posts.RepostLinks).
func (r *FirestoreRepo) StageRelease(b store.Batch, originalID, uid string) {
	b.Delete(r.repostRef(originalID, uid))
}

// release is the post-commit half of DeletePost(REPOST): repostCount -1 on the original and ArrayRemove on
// userLikes.recentReposts in one batch. The original is read first (one read; a release is rare): a gone original
// skips the counter, and a hot one takes the -1 on its shards instead of its own doc, like UndoRepost. NotFound on the
// batch means the original was deleted since the read, or the account's userLikes document is gone (erased; the Update
// never brings it back): the two parts are then written apart, and a missing document is success for its part.
// Best effort: the caller logs a failure.
func (r *FirestoreRepo) release(ctx context.Context, originalID, uid string) error {
	if err := r.ready(); err != nil {
		return err
	}
	withCount, known := true, int64(0)
	snap, err := r.client.Collection(postsCollection).Doc(originalID).Get(ctx)
	switch {
	case status.Code(err) == codes.NotFound:
		withCount = false
	case err != nil:
		return fmt.Errorf("engagement: release repost: read original: %w", err)
	default:
		if v, derr := snap.DataAt("repostCount"); derr == nil {
			known, _ = v.(int64)
		}
	}
	commit := func(count, likes bool) error {
		b := store.NewFirestoreBatch(r.client)
		committed := func() {}
		if count {
			committed = r.w.Writer.StageRepostCount(b, originalID, -1, known)
		}
		if likes {
			b.Update(r.userLikesRef(uid), []firestore.Update{
				{Path: "recentReposts", Value: firestore.ArrayRemove(originalID)},
				{Path: "updatedAt", Value: r.now().UTC()},
			})
		}
		if err := b.Commit(ctx); err != nil {
			return err
		}
		committed()
		return nil
	}
	if withCount {
		err := commit(true, true)
		if err == nil {
			return nil
		}
		if status.Code(err) != codes.NotFound {
			return fmt.Errorf("engagement: release repost: %w", err)
		}
		if err := commit(true, false); err != nil && status.Code(err) != codes.NotFound {
			return fmt.Errorf("engagement: release repost: count: %w", err)
		}
	}
	if err := commit(false, true); err != nil && status.Code(err) != codes.NotFound {
		return fmt.Errorf("engagement: release repost: %w", err)
	}
	return nil
}
