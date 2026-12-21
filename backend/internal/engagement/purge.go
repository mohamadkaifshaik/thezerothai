// purge.go implements Eraser and the export section for engagement: the right-to-delete and
// right-to-access paths for likes/*, reposts/*, postShares/* and userLikes/*.
//
//	Q-U  likes      where uid == X LIMIT 100         -> automatic single-field index
//	Q-V  reposts    where uid == X LIMIT 100         -> automatic single-field index
//	Q-S1 postShares where uid == X LIMIT 100         -> automatic single-field index
//	Q-X  export: the same with ORDER BY __name__, StartAfter(last), pages of 500
//
// The Limit(100) pages are an ops path (purge rule; the query-limit rule's maximum of 50 governs RPC pagination only).
// The step runs after the posts step: the user's own REPOST posts are gone by then, so only the
// reposts docs and the original's repostCount remain.
package engagement

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	purgePage  = 100
	exportPage = 500

	purgeStepLikes   = 0
	purgeStepReposts = 1
	purgeStepDoc     = 2
	// purgeStepShares runs between the reposts and userLikes/{uid}. It is numbered 3, not inserted as 2, so a checkpoint
	// stored by an older revision keeps its meaning (2 is still the last step).
	purgeStepShares = 3
)

var _ Eraser = (*FirestoreRepo)(nil)

// PurgeUser implements Eraser. One call does one bounded unit of work. Each like/repost/share marker is an atomic pair
// (delete with Exists, the post's counter -1, so an account deletion lowers share_count like like_count); a page whose
// batch hits a deleted post falls back to one delete-only batch per doc. Reads: one per doc paged (1 for an empty page);
// writes: one counter per doc; deletes: one per doc, +1 for userLikes. Order: likes, reposts, shares, userLikes.
func (r *FirestoreRepo) PurgeUser(ctx context.Context, uid string, cp Checkpoint) (Checkpoint, bool, error) {
	if err := r.ready(); err != nil {
		return cp, false, err
	}
	switch cp.Step {
	case purgeStepLikes:
		n, full, err := r.purgePage(ctx, uid, likesCollection, coldBy(uid, r.w.Writer.StageLikeCount))
		if err != nil {
			return cp, false, err
		}
		next := Checkpoint{Step: purgeStepLikes, Deleted: cp.Deleted + n}
		if !full {
			next.Step = purgeStepReposts
		}
		return next, false, nil
	case purgeStepReposts:
		n, full, err := r.purgePage(ctx, uid, repostsCollection, coldBy(uid, r.w.Writer.StageRepostCount))
		if err != nil {
			return cp, false, err
		}
		next := Checkpoint{Step: purgeStepReposts, Deleted: cp.Deleted + n}
		if !full {
			next.Step = purgeStepShares
		}
		return next, false, nil
	case purgeStepShares:
		n, full, err := r.purgePage(ctx, uid, postSharesCollection, cold(r.w.Writer.StageShareCount))
		if err != nil {
			return cp, false, err
		}
		next := Checkpoint{Step: purgeStepShares, Deleted: cp.Deleted + n}
		if !full {
			next.Step = purgeStepDoc
		}
		return next, false, nil
	default:
		b := store.NewFirestoreBatch(r.client)
		b.Delete(r.userLikesRef(uid))
		if err := b.Commit(ctx); err != nil {
			return cp, false, fmt.Errorf("engagement: purge %s: delete userLikes: %w", logger.HashUID(uid), err)
		}
		slog.InfoContext(ctx, "engagement_purge_done", "uid_hash", logger.HashUID(uid), "deleted_total", cp.Deleted)
		return Checkpoint{Step: purgeStepDoc, Deleted: cp.Deleted}, true, nil
	}
}

// cold adapts a counter stager to the purge's -1: the purge reads no post, so it passes known = 0 (always the plain
// Increment, exactly as before hot counters) and has no marker to record.
func cold(stage func(b store.Batch, postID string, delta, known int64) func()) func(store.Batch, string, int64) {
	return func(b store.Batch, postID string, delta int64) { stage(b, postID, delta, 0) }
}

// coldBy is cold for a counter stager that takes the actor (StageLikeCount, StageRepostCount): uid, the account being
// purged, is the actor of every -1.
func coldBy(uid string, stage func(b store.Batch, postID, actor string, delta, known int64) func()) func(store.Batch, string, int64) {
	return func(b store.Batch, postID string, delta int64) { stage(b, postID, uid, delta, 0) }
}

// purgePage deletes up to purgePage docs of the user's likes, reposts or share markers with their post's counter
// (counter stages the -1: StageLikeCount, StageRepostCount or StageShareCount).
func (r *FirestoreRepo) purgePage(ctx context.Context, uid, collection string, counter func(store.Batch, string, int64)) (n int, full bool, err error) {
	docs, err := r.client.Collection(collection).Where("uid", "==", uid).Limit(purgePage).Documents(ctx).GetAll()
	if err != nil {
		return 0, false, fmt.Errorf("engagement: purge %s: query: %w", logger.HashUID(uid), err)
	}
	if len(docs) == 0 {
		return 0, false, nil
	}
	type row struct {
		ref    *firestore.DocumentRef
		postID string
	}
	rows := make([]row, 0, len(docs))
	for _, d := range docs {
		pid, _ := d.DataAt("postId")
		s, _ := pid.(string)
		rows = append(rows, row{ref: d.Ref, postID: s})
	}
	stage := func(b store.Batch, rw row, withCounter bool) {
		b.Delete(rw.ref, firestore.Exists)
		if !withCounter || rw.postID == "" {
			return
		}
		counter(b, rw.postID, -1)
	}
	b := store.NewFirestoreBatch(r.client)
	for _, rw := range rows {
		stage(b, rw, true)
	}
	switch err := b.Commit(ctx); {
	case err == nil:
		return len(rows), len(docs) >= purgePage, nil
	case !store.IsPreconditionFailed(err):
		return 0, false, redactLikeDocErr(fmt.Errorf("engagement: purge %s: %w", logger.HashUID(uid), err), uid, docs)
	}
	// A post in the page is gone (its job removes the likes, but may not have run yet), or a doc was deleted by
	// a concurrent run: one batch per doc, with the counter first and without it second.
	done := 0
	for _, rw := range rows {
		// Up to 2 commits per doc: stop at the invocation deadline and let the checkpointed job resume.
		if err := ctx.Err(); err != nil {
			return done, false, fmt.Errorf("engagement: purge %s: %w", logger.HashUID(uid), err)
		}
		for _, counter := range []bool{true, false} {
			sb := store.NewFirestoreBatch(r.client)
			stage(sb, rw, counter)
			err := sb.Commit(ctx)
			if err == nil {
				done++
				break
			}
			if !store.IsPreconditionFailed(err) {
				return done, false, redactLikeDocErr(fmt.Errorf("engagement: purge %s: %w", logger.HashUID(uid), err), uid, docs)
			}
		}
	}
	return done, len(docs) >= purgePage, nil
}

// Exporter writes the `engagement` export section: the user's likes, reposts and shares as post id and time.
type Exporter interface {
	ExportUser(ctx context.Context, uid string, w io.Writer) error
}

var _ Exporter = (*FirestoreRepo)(nil)

type exportedEntry struct {
	PostID    string    `json:"postId" firestore:"postId"`
	CreatedAt time.Time `json:"createdAt" firestore:"createdAt"`
}

// ExportUser implements Exporter: {"likes":[...],"reposts":[...],"shares":[...]} streamed in pages of exportPage (bounded
// memory). A share is the post id and when the account first shared it (the marker holds no channel or recipient).
// Reads: one per doc, minimum 1 per collection.
func (r *FirestoreRepo) ExportUser(ctx context.Context, uid string, w io.Writer) error {
	if _, err := io.WriteString(w, `{"likes":[`); err != nil {
		return fmt.Errorf("engagement: write export: %w", err)
	}
	if err := r.exportCollection(ctx, uid, likesCollection, w); err != nil {
		return err
	}
	if _, err := io.WriteString(w, `],"reposts":[`); err != nil {
		return fmt.Errorf("engagement: write export: %w", err)
	}
	if err := r.exportCollection(ctx, uid, repostsCollection, w); err != nil {
		return err
	}
	if _, err := io.WriteString(w, `],"shares":[`); err != nil {
		return fmt.Errorf("engagement: write export: %w", err)
	}
	if err := r.exportCollection(ctx, uid, postSharesCollection, w); err != nil {
		return err
	}
	if _, err := io.WriteString(w, "]}\n"); err != nil {
		return fmt.Errorf("engagement: write export: %w", err)
	}
	return nil
}

func (r *FirestoreRepo) exportCollection(ctx context.Context, uid, collection string, w io.Writer) error {
	enc := json.NewEncoder(w)
	first := true
	var last *firestore.DocumentSnapshot
	for {
		q := r.client.Collection(collection).Where("uid", "==", uid).OrderBy(firestore.DocumentID, firestore.Asc).Limit(exportPage)
		if last != nil {
			q = q.StartAfter(last)
		}
		docs, err := q.Documents(ctx).GetAll()
		if err != nil {
			return fmt.Errorf("engagement: export %s: query: %w", logger.HashUID(uid), err)
		}
		for _, s := range docs {
			var e exportedEntry
			if err := s.DataTo(&e); err != nil {
				return logger.RedactErrPostDocs(fmt.Errorf("engagement: export decode %s: %w", s.Ref.ID, err), uid, s.Ref.ID)
			}
			e.CreatedAt = e.CreatedAt.UTC()
			if !first {
				if _, err := io.WriteString(w, ","); err != nil {
					return fmt.Errorf("engagement: write export: %w", err)
				}
			}
			first = false
			if err := enc.Encode(e); err != nil {
				return fmt.Errorf("engagement: write export: %w", err)
			}
		}
		if len(docs) < exportPage {
			return nil
		}
		last = docs[len(docs)-1]
	}
}

// redactLikeDocErr redacts a purge error that may name the page's likes/reposts documents (<postId>_<uid>) through
// logger.RedactErrPostDocs: keyed HashPost for the post id, HashUID for the uid, never a plain id.
func redactLikeDocErr(err error, uid string, docs []*firestore.DocumentSnapshot) error {
	ids := make([]string, len(docs))
	for i, d := range docs {
		ids[i] = d.Ref.ID
	}
	return logger.RedactErrPostDocs(err, uid, ids...)
}
