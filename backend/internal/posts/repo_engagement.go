// repo_engagement.go holds the storage paths engagement drives through posts' seams. posts owns
// posts/*, so every write to a post doc made on behalf of a like, a repost, a quote or its clean-up lives here:
//
//	batch staging (EngagementWriter): likeCount / repostCount / shareCount and poll.counts.<n> / poll.total increments
//	  (plain, or on the post's shards once it is hot: HOT_COUNTER_THRESHOLD), the REPOST create, the REPOST delete
//	opsctl recount-shares (ShareCounter): read and set posts/{id}.shareCount, shard-aware (repo_counter_repair.go)
//	clean-up (Cleanup): RemoveReposts, TombstoneQuotes
//	  Q-O  posts where repostOfId == X LIMIT n         -> automatic single-field index
//	  Q-Q  posts where quoteOfId == X LIMIT n          -> automatic single-field index
//	  Q-C  posts where embeddedAuthorId == uid LIMIT n -> automatic single-field index (purge copy phase)
//
// None of them needs a composite index: single-equality filters with a Limit and no ordering. Deleted and
// tombstoned documents drop out of the next page, so every loop is self-resuming.
package posts

import (
	"context"
	"errors"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/shardcount"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// CleanupPage is the page size of the clean-up queries (an ops path, under the purge rule; one page is at most
// 3 writes per document, so a batch stays under Firestore's 500).
const CleanupPage = 100

// EngagementWriter is the batch-staging seam engagement uses to change posts docs inside its own transaction or
// batch (the identity.Counters pattern: posts appends, engagement commits). *FirestoreRepo implements it.
type EngagementWriter interface {
	// StageLikeCount appends the change of posts/{id}.likeCount by delta. known is the post's likeCount as the caller
	// read it (0 when it has none: every clean-up path). actor is who liked or unliked ("" when unknown): on the hot path,
	// an actor the creator stats leave out (identity.ActorExcluder) is marked on the shard too (excludedFieldOf), so the
	// fold does not count it. Cold (HOT_COUNTER_THRESHOLD off, or known below it): one
	// FieldValue.Increment(delta) Update of the post; it carries an implicit Exists precondition, so a post deleted in
	// between fails the commit with NotFound. Hot: the delta goes to one random shard of posts/{id}/viewShards (field
	// likeCount) plus the post's counter rollup marker, which carry NO precondition on the post: a caller that needs the
	// post to exist calls GuardHot in its transaction first. committed must be called once the unit of work committed
	// (it records the marker in the memo, as ViewWriter.StageViews); it is a no-op on the cold path, and a transaction
	// body that re-runs keeps only its last one.
	StageLikeCount(b store.Batch, postID, actor string, delta, known int64) (committed func())
	// StageRepostCount is StageLikeCount for repostCount.
	StageRepostCount(b store.Batch, postID, actor string, delta, known int64) (committed func())
	// StageShareCount is StageLikeCount for shareCount (the postShares marker's counter, shares design D4).
	StageShareCount(b store.Batch, postID string, delta, known int64) (committed func())
	// GuardHot is the existence check of a hot counter write, which has lost the Update's implicit Exists: when a write
	// with known would take the hot path, it reads posts/{id} in tx (a read, so it must come before every write of the
	// transaction) and answers ErrNotFound when the post is gone; on the cold path it reads nothing and answers nil.
	GuardHot(tx *firestore.Transaction, postID string, known int64) error
	// Hot reports whether a counter write with known takes the hot path (HOT_COUNTER_THRESHOLD > 0 and known >= it).
	Hot(known int64) bool
	// StagePollVote appends the counter bump of one vote. known is the poll's total as the caller read it (0 when it has
	// none). Cold (HOT_COUNTER_THRESHOLD off, or known below it): Increment(poll.counts.<choice>) and Increment(poll.total)
	// on posts/{id} in ONE Update (one write), with the implicit Exists precondition, so a post deleted in between fails
	// the commit with NotFound. Hot: the same two increments in ONE write to a random shard of posts/{id}/viewShards plus
	// the post's counter marker, with NO precondition on the post (the caller runs GuardHot in its transaction first).
	// The field paths are firestore.FieldPath values, not dotted strings: the counts keys are numeric strings. committed
	// is StageLikeCount's (a no-op when cold).
	StagePollVote(b store.Batch, postID string, choice int, known int64) (committed func())
	// StagePollChange appends the counter move of one vote change: Increment(poll.counts.<from>, -1) and
	// Increment(poll.counts.<to>, +1) in ONE write; poll.total is not touched. Cold: one Update of posts/{id} (Exists).
	// Hot: one shard write plus the counter marker, as StagePollVote. With StagePollVote, the only poll counter writers.
	StagePollChange(b store.Batch, postID string, from, to int, known int64) (committed func())
	// StageRepost appends the Create of a REPOST post doc.
	StageRepost(b store.Batch, p *Post)
	// StageDelete appends the delete of posts/{id}; mustExist adds the Exists precondition.
	StageDelete(b store.Batch, postID string, mustExist bool)
}

// Cleanup is the dependants clean-up seam of a post that is gone or hidden (engagement's post_delete job, the
// account purge, opsctl takedown). *FirestoreRepo implements it. Every call handles one page and reports whether
// more may remain; calling again continues because handled documents leave the query.
type Cleanup interface {
	// RemoveReposts deletes up to max REPOST posts of originalID with their reposts docs (through RepostLinks) and
	// the reposters' postsCount -1; when originalExists it also decrements the original's repostCount in the same
	// batch (a takedown keeps the post, so the invariant must hold).
	RemoveReposts(ctx context.Context, originalID string, originalExists bool, max int) (removed int, more bool, err error)
	// TombstoneQuotes replaces the embed of up to max quotes of originalID with {postId, unavailable}, clearing
	// quoteOfId and embeddedAuthorId.
	TombstoneQuotes(ctx context.Context, originalID string, max int) (changed int, more bool, err error)
}

// CopiedLister finds the posts of one author that other accounts have copied (reposted or quoted), so a suspension
// can clean the copies up (issue #151). *FirestoreRepo implements it.
type CopiedLister interface {
	// ListCopied pages uid's posts newest first (up to hidePage = 250 per call) and returns the ids of those whose
	// repostCount or quoteCount is above zero. next is where to resume; done reports the last page. It writes nothing.
	// It reads the plain fields only: on a cold post they are written in the same batch as the copy, so they are not stale;
	// on a hot post (HOT_COUNTER_THRESHOLD) part of the count may wait on its shards for one rollup tick, which matters
	// only when the plain field reads 0 while copies exist (cold releases took it there): a suspension running in that
	// tick misses the post's copies. Reading the shards of every listed post would cost ViewShardCount reads per post.
	ListCopied(ctx context.Context, uid string, after *Position) (ids []string, next *Position, done bool, err error)
}

var (
	_ EngagementWriter = (*FirestoreRepo)(nil)
	_ Cleanup          = (*FirestoreRepo)(nil)
	_ CopiedLister     = (*FirestoreRepo)(nil)
)

// SetRepostLinks gives the repo engagement's reposts-doc seam, needed by RemoveReposts and the purge copy phase.
// Call once at startup (the service has its own SetRepostLinks). Any RepostLinks satisfies it.
func (r *FirestoreRepo) SetRepostLinks(l ReleaseStager) { r.links = l }

// SetHotCounterThreshold installs HOT_COUNTER_THRESHOLD (startup, and tests): 0 (the default) keeps every counter write
// cold. Per repo rather than process-wide, so opsctl and tests that build their own repo stay cold unless they ask.
func (r *FirestoreRepo) SetHotCounterThreshold(n int64) { r.hotThreshold = max(n, 0) }

// Hot implements EngagementWriter.
func (r *FirestoreRepo) Hot(known int64) bool { return r.hotThreshold > 0 && known >= r.hotThreshold }

// GuardHot implements EngagementWriter. The database runs with OPTIMISTIC concurrency (infra/terraform/modules/firestore):
// the read takes no lock, and the transaction fails at commit (and is retried) only when the post doc itself was
// written in between (a rollup fold, a cold Increment, an edit). Hot writers never write the post doc, so concurrent
// hot likers do not conflict with each other on it.
func (r *FirestoreRepo) GuardHot(tx *firestore.Transaction, postID string, known int64) error {
	if !r.Hot(known) {
		return nil
	}
	_, err := tx.Get(r.ref(postID))
	switch {
	case status.Code(err) == codes.NotFound:
		return ErrNotFound
	case err != nil:
		return fmt.Errorf("posts: read hot post: %w", err)
	}
	return nil
}

// StageLikeCount implements EngagementWriter.
func (r *FirestoreRepo) StageLikeCount(b store.Batch, postID, actor string, delta, known int64) func() {
	return r.stageCounter(b, postID, likeCountField, actor, delta, known)
}

// StageRepostCount implements EngagementWriter.
func (r *FirestoreRepo) StageRepostCount(b store.Batch, postID, actor string, delta, known int64) func() {
	return r.stageCounter(b, postID, repostCountField, actor, delta, known)
}

// StageShareCount implements EngagementWriter.
func (r *FirestoreRepo) StageShareCount(b store.Batch, postID string, delta, known int64) func() {
	return r.stageCounter(b, postID, shareCountField, "", delta, known)
}

// stageCounter routes one counter change: cold is exactly the plain Increment it always was (bumpCount); hot is one
// shard increment of the same field name on posts/{id}/viewShards plus the counter marker (repo_views.go), which the
// rollup folds into the plain field with a delta fold on its next tick. A stale hot decision is harmless either way: the
// plain field stays the source of truth and the fold only adds what the shards hold. On the hot path, an engagement by
// an actor the creator stats leave out also moves the counter's excluded field by delta in the same shard write
// (statExcluded): the fold subtracts it from the creator stat, as the cold path's StageDaily drops it.
func (r *FirestoreRepo) stageCounter(b store.Batch, postID string, field firestore.FieldPath, actor string, delta, known int64) func() {
	if !r.Hot(known) {
		bumpCount(b, r.ref(postID), field[0], delta)
		return func() {}
	}
	deltas := []shardcount.Delta{{Field: field, N: delta}}
	if ex, ok := excludedFieldOf(field); ok && r.statExcluded(actor) {
		deltas = append(deltas, shardcount.Delta{Field: ex, N: delta})
	}
	viewShards.StageIncrement(b, r.ref(postID), deltas...)
	return r.stageMarkers(b, counterMarkers, []string{postID}, r.clock())
}

// stageChildCounter is stageCounter(+1) for a reply's replyCount or a quote's quoteCount, actor being the child's author.
// When the write is hot and self (the parent's own author), the same shard write also adds 1 to the self field
// (selfFieldOf), which the counter fold drains without moving it onto the post and subtracts from the creator stat
// (repo_view_rollup.go engagementOfShard). A self child is never also marked excluded, so it is subtracted once.
func (r *FirestoreRepo) stageChildCounter(b store.Batch, postID string, field firestore.FieldPath, actor string, known int64, self bool) func() {
	if !self || !r.Hot(known) {
		return r.stageCounter(b, postID, field, actor, 1, known)
	}
	viewShards.StageIncrement(b, r.ref(postID), shardcount.Delta{Field: field, N: 1}, shardcount.Delta{Field: selfFieldOf(field), N: 1})
	return r.stageMarkers(b, counterMarkers, []string{postID}, r.clock())
}

// statExcluded reports whether actor's engagement is left out of the creator stats: the wired Stats writer says so
// (identity.ActorExcluder, SEED_ACCOUNT_UIDS). False with no Stats, no actor, or a writer that excludes nobody.
func (r *FirestoreRepo) statExcluded(actor string) bool {
	if actor == "" || r.w.Stats == nil {
		return false
	}
	ex, ok := r.w.Stats.(identity.ActorExcluder)
	return ok && ex.ExcludesActor(actor)
}

// SetClockForTest fixes the hot path's clock ([FirestoreRepo.clock]). It exists so tests in other packages can keep
// every write of a test in one marker window, whatever the wall clock does; never use it in wiring.
func (r *FirestoreRepo) SetClockForTest(now func() time.Time) { r.now = now }

// clock is the hot path's time: the marker window is taken when the write is staged (the rollup's foldBefore grace
// covers a commit that lands after that window closed).
func (r *FirestoreRepo) clock() time.Time {
	if r.now != nil {
		return r.now()
	}
	return time.Now()
}

// ShareCounter is the operator seam of opsctl recount-shares: the stored shareCount of one post, fresh from Firestore,
// and its repair. Both are shard-aware (repo_counter_repair.go): a hot post may hold part of its count as pending deltas
// on its viewShards until the next rollup tick. *FirestoreRepo implements it.
type ShareCounter interface {
	// StoredShareCount reads posts/{id}.shareCount (absent = 0) and the shareCount deltas pending on its shards, in one
	// GetAll. found is false for a missing post.
	StoredShareCount(ctx context.Context, postID string) (c StoredCount, found bool, err error)
	// SetShareCount sets posts/{id}.shareCount to n (below 0 is 0) and drains the post's pending shareCount shards in the
	// same transaction, so the next rollup fold adds nothing on top; a missing post is ErrNotFound.
	SetShareCount(ctx context.Context, postID string, n int64) error
}

var _ ShareCounter = (*FirestoreRepo)(nil)

// StoredShareCount implements ShareCounter: 1 + ViewShardCount reads.
func (r *FirestoreRepo) StoredShareCount(ctx context.Context, postID string) (StoredCount, bool, error) {
	if !ids.ValidPostID(postID) {
		return StoredCount{}, false, ErrInvalidID
	}
	return r.storedCounter(ctx, postID, shareCountField)
}

// SetShareCount implements ShareCounter: one transaction (1 + ViewShardCount reads; the post write plus one per
// non-zero shard).
func (r *FirestoreRepo) SetShareCount(ctx context.Context, postID string, n int64) error {
	if !ids.ValidPostID(postID) {
		return ErrInvalidID
	}
	return r.setCounter(ctx, postID, shareCountField, max(n, 0))
}

// EngagementCount names a post counter the engagement repair can set (opsctl recount-likes / recount-reposts).
type EngagementCount int

const (
	// EngagementLikes is posts/{id}.likeCount (the likes docs of the post).
	EngagementLikes EngagementCount = iota + 1
	// EngagementReposts is posts/{id}.repostCount (the reposts docs of the post).
	EngagementReposts
)

func (c EngagementCount) field() (firestore.FieldPath, bool) {
	switch c {
	case EngagementLikes:
		return likeCountField, true
	case EngagementReposts:
		return repostCountField, true
	}
	return nil, false
}

// EngagementCounter is the operator seam of opsctl recount-likes and recount-reposts, ShareCounter's shape for likeCount
// and repostCount: the stored value (plain field plus the deltas pending on a hot post's shards) and its shard-aware
// repair. *FirestoreRepo implements it.
type EngagementCounter interface {
	StoredEngagementCount(ctx context.Context, postID string, which EngagementCount) (c StoredCount, found bool, err error)
	SetEngagementCount(ctx context.Context, postID string, which EngagementCount, n int64) error
}

var _ EngagementCounter = (*FirestoreRepo)(nil)

// StoredEngagementCount implements EngagementCounter: 1 + ViewShardCount reads.
func (r *FirestoreRepo) StoredEngagementCount(ctx context.Context, postID string, which EngagementCount) (StoredCount, bool, error) {
	f, ok := which.field()
	if !ok {
		return StoredCount{}, false, fmt.Errorf("posts: unknown engagement counter %d", which)
	}
	if !ids.ValidPostID(postID) {
		return StoredCount{}, false, ErrInvalidID
	}
	return r.storedCounter(ctx, postID, f)
}

// SetEngagementCount implements EngagementCounter: one transaction (1 + ViewShardCount reads; the post write plus one
// per non-zero shard), n below 0 is 0, a missing post is ErrNotFound.
func (r *FirestoreRepo) SetEngagementCount(ctx context.Context, postID string, which EngagementCount, n int64) error {
	f, ok := which.field()
	if !ok {
		return fmt.Errorf("posts: unknown engagement counter %d", which)
	}
	if !ids.ValidPostID(postID) {
		return ErrInvalidID
	}
	return r.setCounter(ctx, postID, f, max(n, 0))
}

// StagePollVote implements EngagementWriter.
func (r *FirestoreRepo) StagePollVote(b store.Batch, postID string, choice int, known int64) func() {
	if !r.Hot(known) {
		b.Update(r.ref(postID), []firestore.Update{
			{FieldPath: pollCountField(choice), Value: firestore.Increment(1)},
			{FieldPath: pollTotalField, Value: firestore.Increment(1)},
		})
		return func() {}
	}
	viewShards.StageIncrement(b, r.ref(postID), shardcount.Delta{Field: pollCountField(choice), N: 1}, shardcount.Delta{Field: pollTotalField, N: 1})
	return r.stageMarkers(b, counterMarkers, []string{postID}, r.clock())
}

// StagePollChange implements EngagementWriter.
func (r *FirestoreRepo) StagePollChange(b store.Batch, postID string, from, to int, known int64) func() {
	if !r.Hot(known) {
		b.Update(r.ref(postID), []firestore.Update{
			{FieldPath: pollCountField(from), Value: firestore.Increment(-1)},
			{FieldPath: pollCountField(to), Value: firestore.Increment(1)},
		})
		return func() {}
	}
	viewShards.StageIncrement(b, r.ref(postID), shardcount.Delta{Field: pollCountField(from), N: -1}, shardcount.Delta{Field: pollCountField(to), N: 1})
	return r.stageMarkers(b, counterMarkers, []string{postID}, r.clock())
}

// StageRepost implements EngagementWriter.
func (r *FirestoreRepo) StageRepost(b store.Batch, p *Post) {
	b.Create(r.ref(p.ID), toDoc(p))
}

// StageDelete implements EngagementWriter.
func (r *FirestoreRepo) StageDelete(b store.Batch, postID string, mustExist bool) {
	if mustExist {
		b.Delete(r.ref(postID), firestore.Exists)
		return
	}
	b.Delete(r.ref(postID))
}

// pageDocs runs a single-equality query with a Limit.
func (r *FirestoreRepo) pageDocs(ctx context.Context, field, value string, limit int) ([]*firestore.DocumentSnapshot, error) {
	docs, err := r.client.Collection(postsCollection).Where(field, "==", value).Limit(limit).Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("posts: %s query: %w", field, err)
	}
	return docs, nil
}

// repostRow is the part of a REPOST doc the removal needs.
type repostRow struct{ id, authorID, originalID string }

// RemoveReposts implements Cleanup.
func (r *FirestoreRepo) RemoveReposts(ctx context.Context, originalID string, originalExists bool, limit int) (int, bool, error) {
	if r.w.Counters == nil || r.links == nil {
		return 0, false, errors.New("posts: repo has no Counters or RepostLinks configured")
	}
	limit = min(limit, CleanupPage)
	docs, err := r.pageDocs(ctx, "repostOfId", originalID, limit)
	if err != nil {
		return 0, false, err
	}
	rows := make([]repostRow, 0, len(docs))
	for _, d := range docs {
		var pd postDoc
		if err := d.DataTo(&pd); err != nil {
			return 0, false, fmt.Errorf("posts: decode repost %s: %w", d.Ref.ID, err)
		}
		if Kind(pd.Kind) != KindRepost {
			continue // only REPOST docs carry repostOfId; anything else is never touched
		}
		rows = append(rows, repostRow{id: d.Ref.ID, authorID: pd.AuthorID, originalID: originalID})
	}
	removed, err := r.removeRepostRows(ctx, rows, originalExists)
	return removed, len(docs) >= limit, err
}

// removeRepostRows deletes the rows in one batch and falls back to one batch per row, with
// fewer counters each time, when the batch fails with a precondition error: a REPOST deleted concurrently, a
// reposter's users doc that is gone, or an original that is gone.
func (r *FirestoreRepo) removeRepostRows(ctx context.Context, rows []repostRow, originalExists bool) (int, error) {
	if len(rows) == 0 {
		return 0, nil
	}
	b := store.NewFirestoreBatch(r.client)
	for _, row := range rows {
		r.stageRepostRemoval(b, row, true)
	}
	if originalExists {
		bumpCount(b, r.ref(rows[0].originalID), "repostCount", -int64(len(rows)))
	}
	err := b.Commit(ctx)
	switch {
	case err == nil:
		return len(rows), nil
	case !store.IsPreconditionFailed(err):
		return 0, fmt.Errorf("posts: remove reposts: %w", err)
	}
	removed := 0
	for _, row := range rows {
		ok, err := r.removeOneRepost(ctx, row, originalExists)
		if err != nil {
			return removed, err
		}
		if ok {
			removed++
		}
	}
	return removed, nil
}

func (r *FirestoreRepo) stageRepostRemoval(b store.Batch, row repostRow, postsCount bool) {
	b.Delete(r.ref(row.id), firestore.Exists)
	r.links.StageRelease(b, row.originalID, row.authorID)
	if postsCount {
		r.w.Counters.AddPostsCount(b, row.authorID, -1)
	}
}

// removeOneRepost tries the full variant, then without the reposter's postsCount (users doc gone), then without
// the original's repostCount (original gone). A last failure means the REPOST is already gone: nothing to do.
func (r *FirestoreRepo) removeOneRepost(ctx context.Context, row repostRow, originalExists bool) (bool, error) {
	return r.removeOneRepostWith(ctx, row, originalExists, nil)
}

// removeOneRepostWith is removeOneRepost; extra, when set, stages more writes in the same batch of every variant
// (Takedown adds the removal-log entry, so a REPOST is never deleted without being logged).
func (r *FirestoreRepo) removeOneRepostWith(ctx context.Context, row repostRow, originalExists bool, extra func(store.Batch)) (bool, error) {
	for _, v := range []struct{ postsCount, repostCount bool }{
		{true, originalExists}, {false, originalExists}, {true, false}, {false, false},
	} {
		if !originalExists && v.repostCount {
			continue
		}
		b := store.NewFirestoreBatch(r.client)
		r.stageRepostRemoval(b, row, v.postsCount)
		if extra != nil {
			extra(b)
		}
		if v.repostCount {
			bumpCount(b, r.ref(row.originalID), "repostCount", -1)
		}
		err := b.Commit(ctx)
		switch {
		case err == nil:
			return true, nil
		case !store.IsPreconditionFailed(err):
			return false, fmt.Errorf("posts: remove repost: %w", logger.RedactErr(err, row.authorID))
		}
	}
	return false, nil
}

// tombstoneUpdates is the Update that turns a QUOTE's embed into the tombstone.
func tombstoneUpdates(originalID string) []firestore.Update {
	return []firestore.Update{
		{Path: "embedded", Value: map[string]any{"postId": originalID, "unavailable": true}},
		{Path: "quoteOfId", Value: firestore.Delete},
		{Path: "embeddedAuthorId", Value: firestore.Delete},
	}
}

// TombstoneQuotes implements Cleanup.
func (r *FirestoreRepo) TombstoneQuotes(ctx context.Context, originalID string, limit int) (int, bool, error) {
	limit = min(limit, CleanupPage)
	docs, err := r.pageDocs(ctx, "quoteOfId", originalID, limit)
	if err != nil {
		return 0, false, err
	}
	n, err := r.tombstoneDocs(ctx, docs, originalID)
	return n, len(docs) >= limit, err
}

// tombstoneDocs updates the quote docs of one original in one batch, one by one when the batch hits a deleted quote.
func (r *FirestoreRepo) tombstoneDocs(ctx context.Context, docs []*firestore.DocumentSnapshot, originalID string) (int, error) {
	items := make([]quoteItem, len(docs))
	for i, d := range docs {
		items[i] = quoteItem{ref: d.Ref, originalID: originalID}
	}
	return r.tombstoneItems(ctx, items)
}

// quoteItem is one quote doc to tombstone with the id of the original it quotes (which may differ per item).
type quoteItem struct {
	ref        *firestore.DocumentRef
	originalID string
}

// tombstoneItems updates the quote docs in one batch (the caller keeps it within one page, <= 500 writes), one
// by one when the batch hits a deleted quote.
func (r *FirestoreRepo) tombstoneItems(ctx context.Context, items []quoteItem) (int, error) {
	if len(items) == 0 {
		return 0, nil
	}
	b := store.NewFirestoreBatch(r.client)
	for _, it := range items {
		b.Update(it.ref, tombstoneUpdates(it.originalID))
	}
	err := b.Commit(ctx)
	switch {
	case err == nil:
		return len(items), nil
	case !store.IsPreconditionFailed(err):
		return 0, fmt.Errorf("posts: tombstone quotes: %w", err)
	}
	n := 0
	for _, it := range items {
		sb := store.NewFirestoreBatch(r.client)
		sb.Update(it.ref, tombstoneUpdates(it.originalID))
		switch err := sb.Commit(ctx); {
		case err == nil:
			n++
		case store.IsPreconditionFailed(err):
			// the quote itself was deleted in the meantime
		default:
			return n, fmt.Errorf("posts: tombstone quote: %w", err)
		}
	}
	return n, nil
}

// ListCopied implements CopiedLister.
func (r *FirestoreRepo) ListCopied(ctx context.Context, uid string, after *Position) ([]string, *Position, bool, error) {
	q := r.authorQuery(uid).Select("createdAt", "repostCount", "quoteCount")
	if after != nil {
		q = q.StartAfter(after.CreatedAt, r.ref(after.ID))
	}
	docs, err := q.Limit(hidePage).Documents(ctx).GetAll()
	if err != nil {
		return nil, after, false, fmt.Errorf("posts: list copied %s: %w", logger.HashUID(uid), err)
	}
	if len(docs) == 0 {
		return nil, after, true, nil
	}
	var ids []string
	for _, s := range docs {
		var d struct {
			RepostCount int64 `firestore:"repostCount"`
			QuoteCount  int64 `firestore:"quoteCount"`
		}
		if err := s.DataTo(&d); err != nil {
			return nil, after, false, fmt.Errorf("posts: list copied decode %s: %w", s.Ref.ID, err)
		}
		if d.RepostCount > 0 || d.QuoteCount > 0 {
			ids = append(ids, s.Ref.ID)
		}
	}
	last := docs[len(docs)-1]
	var ld struct {
		CreatedAt time.Time `firestore:"createdAt"`
	}
	if err := last.DataTo(&ld); err != nil {
		return nil, after, false, fmt.Errorf("posts: list copied decode %s: %w", last.Ref.ID, err)
	}
	return ids, &Position{CreatedAt: ld.CreatedAt.UTC(), ID: last.Ref.ID}, len(docs) < hidePage, nil
}
