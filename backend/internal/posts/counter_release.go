// counter_release.go makes the replyCount and quoteCount releases of a deleted reply or quote durable.
//
// Before: DeletePost decremented the parent's replyCount (or the quoted post's quoteCount) after its batch committed,
// best effort. A failure there left the count one too high until someone ran opsctl recount.
//
// Now the delete batch also writes postCounterReleases/{postId}_{reply|quote} {targetId}, so the pending release exists
// exactly when the delete committed. The release is one batch that deletes that doc with an Exists precondition and
// decrements the target: it applies at most once, whoever runs it. DeletePost runs it straight after the commit as
// before; the post_delete job (CounterReleaseJobs, wired into the job chain by apiserver) runs it again, which finds
// nothing to do after a successful inline release and finishes the release after a failed one. A lost job publish is
// republished by the outbox sweep, so a release is never left behind for long.
//
// The doc holds two post ids and nothing about a person, so it needs no account eraser (lifecycle guard row).
package posts

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const counterReleasesCollection = "postCounterReleases"

// releaseKind names the counter a deleted post holds on another post.
type releaseKind string

const (
	releaseReply releaseKind = "reply" // the parent's replyCount
	releaseQuote releaseKind = "quote" // the quoted post's quoteCount
)

func (k releaseKind) field() string {
	if k == releaseQuote {
		return "quoteCount"
	}
	return "replyCount"
}

// releaseOutcome is what one release attempt found.
type releaseOutcome int

const (
	releaseApplied     releaseOutcome = iota + 1 // the target's count went down by one
	releaseTargetGone                            // the target is gone; the pending release was cleared
	releaseNothingToDo                           // no pending release: already applied, or never staged
)

type counterReleaseDoc struct {
	TargetID string `firestore:"targetId"`
}

// counterReleaser is the durable release seam. FirestoreRepo implements it; a Repo without it (the unit-test fakes)
// keeps the old best-effort release.
type counterReleaser interface {
	stageCounterRelease(b store.Batch, postID string, k releaseKind, targetID string)
	releaseCounter(ctx context.Context, postID string, k releaseKind, targetID, targetAuthor, actor string) (releaseOutcome, error)
	pendingCounterRelease(ctx context.Context, postID string, k releaseKind) (targetID string, ok bool, err error)
}

var _ counterReleaser = (*FirestoreRepo)(nil)

func (r *FirestoreRepo) counterReleaseRef(postID string, k releaseKind) *firestore.DocumentRef {
	return r.client.Collection(counterReleasesCollection).Doc(postID + "_" + string(k))
}

// stageCounterRelease adds the pending release to the delete batch.
func (r *FirestoreRepo) stageCounterRelease(b store.Batch, postID string, k releaseKind, targetID string) {
	b.Set(r.counterReleaseRef(postID, k), counterReleaseDoc{TargetID: targetID})
}

// releaseCounter applies the pending release of postID once: one batch deletes the pending doc (Exists) and decrements
// the target (Update, so a target that is gone fails it). A failed batch is ambiguous, the way Unlike's is, so it is
// retried with the pending doc alone: committing then means the target is gone, failing means there was nothing to do.
// The target stays cold whatever HOT_COUNTER_THRESHOLD says, as AddReplyCount does.
func (r *FirestoreRepo) releaseCounter(ctx context.Context, postID string, k releaseKind, targetID, targetAuthor, actor string) (releaseOutcome, error) {
	marker := r.counterReleaseRef(postID, k)
	b := store.NewFirestoreBatch(r.client)
	b.Delete(marker, firestore.Exists)
	bumpCount(b, r.ref(targetID), k.field(), -1)
	if targetAuthor != "" {
		r.stageEngagementStat(b, targetAuthor, actor, -1)
	}
	err := b.Commit(ctx)
	if err == nil {
		return releaseApplied, nil
	}
	if !missingDoc(err) {
		return 0, fmt.Errorf("posts: release %s: %w", k.field(), err)
	}
	b = store.NewFirestoreBatch(r.client)
	b.Delete(marker, firestore.Exists)
	err = b.Commit(ctx)
	switch {
	case err == nil:
		return releaseTargetGone, nil
	case missingDoc(err):
		return releaseNothingToDo, nil
	default:
		return 0, fmt.Errorf("posts: release %s (target gone): %w", k.field(), err)
	}
}

// pendingCounterRelease reads the pending release of postID, if any.
func (r *FirestoreRepo) pendingCounterRelease(ctx context.Context, postID string, k releaseKind) (string, bool, error) {
	snap, err := r.counterReleaseRef(postID, k).Get(ctx)
	if status.Code(err) == codes.NotFound {
		return "", false, nil
	}
	if err != nil {
		return "", false, fmt.Errorf("posts: read pending release: %w", err)
	}
	var d counterReleaseDoc
	if err := snap.DataTo(&d); err != nil {
		return "", false, fmt.Errorf("posts: decode pending release: %w", err)
	}
	if !ids.ValidPostID(d.TargetID) {
		return "", false, errors.New("posts: pending release has an invalid target id")
	}
	return d.TargetID, true, nil
}

// missingDoc reports a failed Exists precondition or an Update of a missing document.
func missingDoc(err error) bool {
	c := status.Code(err)
	return c == codes.NotFound || c == codes.FailedPrecondition
}

// counterReleasesOf lists the releases a deleted post owes: its parent's replyCount and its quoted post's quoteCount.
func counterReleasesOf(p *Post) map[releaseKind]string {
	out := map[releaseKind]string{}
	if p.ReplyToID != "" {
		out[releaseReply] = p.ReplyToID
	}
	if p.Kind == KindQuote && p.QuoteOfID != "" {
		out[releaseQuote] = p.QuoteOfID
	}
	return out
}

// CounterReleaseJobs is the posts step of the post_delete job: it finishes any replyCount or quoteCount release that
// DeletePost's inline attempt left pending. The pending doc exists only when the delete committed, so the step never
// acts on the message's word alone. It is idempotent: a replay finds nothing pending.
type CounterReleaseJobs struct {
	repo *FirestoreRepo
}

// NewCounterReleaseJobs builds the step over the posts repo.
func NewCounterReleaseJobs(repo *FirestoreRepo) *CounterReleaseJobs {
	return &CounterReleaseJobs{repo: repo}
}

// postDeleteJobKind is the jobs-topic kind of the post_delete job (media.JobKindPostDelete spells the same string;
// posts does not import media).
const postDeleteJobKind = "post_delete"

// postDeleteMessage is the part of the post_delete payload this step reads.
type postDeleteMessage struct {
	Kind   string `json:"kind"`
	UID    string `json:"uid"`
	PostID string `json:"postId"`
}

// Handle releases what is pending for the deleted post: outcome "counts_released" when a count went down, "noop"
// otherwise. A malformed message is acknowledged and dropped; a Firestore error nacks so Pub/Sub redelivers.
func (j *CounterReleaseJobs) Handle(ctx context.Context, data []byte) (string, error) {
	var m postDeleteMessage
	if err := json.Unmarshal(data, &m); err != nil {
		return "dropped:malformed_message", nil
	}
	if m.Kind != postDeleteJobKind || !ids.ValidUID(m.UID) || !ids.ValidPostID(m.PostID) {
		return "dropped:invalid_message", nil
	}
	released := false
	for _, k := range []releaseKind{releaseReply, releaseQuote} {
		target, ok, err := j.repo.pendingCounterRelease(ctx, m.PostID, k)
		if err != nil {
			return "", logger.RedactErr(fmt.Errorf("posts: post_delete: %w", err), m.UID)
		}
		if !ok {
			continue
		}
		author := ""
		if j.repo.statsOn() { // the creator stats undo needs the target's author: one read, only while stats are on
			got, err := j.repo.GetAll(ctx, []string{target})
			if err != nil {
				return "", logger.RedactErr(fmt.Errorf("posts: post_delete: read target: %w", err), m.UID)
			}
			if t := got[target]; t != nil {
				author = t.AuthorID
			}
		}
		out, err := j.repo.releaseCounter(ctx, m.PostID, k, target, author, m.UID)
		if err != nil {
			return "", logger.RedactErr(fmt.Errorf("posts: post_delete: %w", err), m.UID)
		}
		if out == releaseApplied {
			released = true
			slog.InfoContext(ctx, "posts_counter_release_recovered", "counter", k.field())
		}
	}
	if released {
		return "counts_released", nil
	}
	return "noop", nil
}
