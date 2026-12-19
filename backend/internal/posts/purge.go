// purge.go implements Eraser, PurgePlan and Exporter on FirestoreRepo: the
// right-to-delete and right-to-access paths for `posts`.
//
// Q-E:  posts where authorId == uid ORDER BY createdAt DESC, __name__ DESC LIMIT 500 (export) or LIMIT purgeOwnPage
// (purge phase 0, which also selects replyToId and quoteOfId). Descending, so it uses the existing (authorId ASC,
// createdAt DESC) index (no firestore.indexes.json change). The limits are an ops path (purge rule); the query-limit
// rule's maximum of 50 governs RPC pagination only.
package posts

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

// opsPage is the page size of the purge and export queries, and the batch bound (Firestore's 500 writes).
const opsPage = 500

// purgeShardChunk is how many posts' view shards one blind delete batch takes (viewShardWrites each, under 500).
const purgeShardChunk = maxBatchWrites / viewShardWrites

// planCountCap bounds the dry-run count aggregation.
const planCountCap = 100_000

var (
	_ Eraser   = (*FirestoreRepo)(nil)
	_ Exporter = (*FirestoreRepo)(nil)
)

// PurgePlan is the dry-run result of PlanPurge.
type PurgePlan struct {
	// Posts is the number of posts authored by the user (capped at planCountCap).
	Posts int64
}

// authorQuery is Q-E: the user's posts, newest first, with the explicit tie-breaker.
func (r *FirestoreRepo) authorQuery(uid string) firestore.Query {
	return r.client.Collection(postsCollection).Where("authorId", "==", uid).
		OrderBy("createdAt", firestore.Desc).OrderBy(firestore.DocumentID, firestore.Desc)
}

// PurgeUser implements Eraser. Phase 0: one call deletes one page (the newest <= purgeOwnPage remaining posts)
// in one atomic batch, together with the replyCount / quoteCount decrements those posts held on the posts they
// replied to or quoted (purge_release.go). Each delete carries an Exists precondition and deleted docs drop out of
// the next page, so the purge is self-resuming after a crash, a redelivery never decrements twice, and the
// checkpoint only carries the running count. The user's own postsCount is not touched: the user doc is deleted anyway.
//
// F1: the page's view shards are deleted first, in their own blind batches (purgeShardChunk posts each), and the
// posts after. A crash in between leaves posts without shards, and the resumed page deletes them again (a no-op), so a
// post is never deleted while its shards survive. A view committed after the shard delete recreates a shard together
// with its rollup marker; the rollup then finds the post gone and deletes the shards (FoldViews).
func (r *FirestoreRepo) PurgeUser(ctx context.Context, uid string, cp Checkpoint) (Checkpoint, bool, error) {
	if cp.Phase >= 2 {
		return r.purgeRemovals(ctx, uid, cp)
	}
	if cp.Phase >= 1 {
		return r.purgeCopies(ctx, uid, cp)
	}
	docs, err := r.authorQuery(uid).Select(fieldReplyToID, fieldQuoteOfID).Limit(purgeOwnPage).Documents(ctx).GetAll()
	if err != nil {
		return cp, false, fmt.Errorf("posts: purge %s: query: %w", logger.HashUID(uid), err)
	}
	if len(docs) == 0 {
		return Checkpoint{Deleted: cp.Deleted, Phase: 1}, false, nil
	}
	if err := r.purgeViewShards(ctx, uid, docs); err != nil {
		return cp, false, err
	}
	deleted, released, err := r.purgeOwn(ctx, uid, docs)
	if err != nil {
		return cp, false, err
	}
	next := Checkpoint{Deleted: cp.Deleted + deleted}
	slog.InfoContext(ctx, "posts_purge_batch", "uid_hash", logger.HashUID(uid), "posts", deleted, "counters_released", released, "deleted_total", next.Deleted)
	// A short page was the last one (the account is DELETING, so nothing new arrives): continue with the copies.
	if len(docs) < purgeOwnPage {
		next.Phase = 1
	}
	return next, false, nil
}

// purgeViewShards blind-deletes the view shards of docs (the page PurgeUser is about to delete), purgeShardChunk posts
// per batch. Idempotent: deleting a missing shard is a no-op.
func (r *FirestoreRepo) purgeViewShards(ctx context.Context, uid string, docs []*firestore.DocumentSnapshot) error {
	for start := 0; start < len(docs); start += purgeShardChunk {
		b := store.NewFirestoreBatch(r.client)
		for _, d := range docs[start:min(start+purgeShardChunk, len(docs))] {
			r.stageViewShardsDelete(b, d.Ref.ID)
		}
		if err := b.Commit(ctx); err != nil {
			return fmt.Errorf("posts: purge %s: view shards: %w", logger.HashUID(uid), err)
		}
	}
	return nil
}

// purgeCopies is phase 1 of PurgeUser: the deleted user's text also lives inside other users'
// REPOST docs (removed, with their reposts docs and the reposter's postsCount) and QUOTE docs (embed replaced by
// a tombstone). One page of at most CleanupPage per call (Q-C, single equality, no index change). Each doc
// takes at most 3 writes, so a page stays under the batch limit.
func (r *FirestoreRepo) purgeCopies(ctx context.Context, uid string, cp Checkpoint) (Checkpoint, bool, error) {
	if r.w.Counters == nil || r.links == nil {
		return cp, false, fmt.Errorf("posts: purge %s: repo has no Counters or RepostLinks configured", logger.HashUID(uid))
	}
	docs, err := r.pageDocs(ctx, "embeddedAuthorId", uid, CleanupPage)
	if err != nil {
		return cp, false, fmt.Errorf("posts: purge %s: %w", logger.HashUID(uid), err)
	}
	var rows []repostRow
	var quotes []*firestore.DocumentSnapshot
	for _, d := range docs {
		var pd postDoc
		if err := d.DataTo(&pd); err != nil {
			return cp, false, fmt.Errorf("posts: purge decode %s: %w", d.Ref.ID, err)
		}
		switch Kind(pd.Kind) {
		case KindRepost:
			rows = append(rows, repostRow{id: d.Ref.ID, authorID: pd.AuthorID, originalID: pd.RepostOfID})
		case KindQuote:
			quotes = append(quotes, d)
		}
	}
	// The original (the deleted user's post) is gone or going: no repostCount to keep exact.
	removed, err := r.removeRepostRows(ctx, rows, false)
	if err != nil {
		return cp, false, fmt.Errorf("posts: purge %s: %w", logger.HashUID(uid), err)
	}
	items := make([]quoteItem, 0, len(quotes))
	for _, q := range quotes {
		var pd postDoc
		if err := q.DataTo(&pd); err != nil {
			return cp, false, fmt.Errorf("posts: purge decode %s: %w", q.Ref.ID, err)
		}
		items = append(items, quoteItem{ref: q.Ref, originalID: pd.QuoteOfID})
	}
	// One commit per page (CleanupPage <= 500 writes), not one per quote.
	tombstoned, err := r.tombstoneItems(ctx, items)
	if err != nil {
		return cp, false, fmt.Errorf("posts: purge %s: %w", logger.HashUID(uid), err)
	}
	next := Checkpoint{Deleted: cp.Deleted, Phase: 1, Copies: cp.Copies + removed + tombstoned}
	slog.InfoContext(ctx, "posts_purge_copies", "uid_hash", logger.HashUID(uid), "reposts", removed, "quotes", tombstoned)
	// A full page that made no progress would repeat forever; stop and let the residue sweep name it.
	stuck := len(docs) > 0 && removed+tombstoned == 0
	if stuck {
		// Error severity: this reaches Error Reporting; the residue sweep names the way out.
		slog.ErrorContext(ctx, "posts_purge_copies_stuck", "uid_hash", logger.HashUID(uid), "docs", len(docs))
	}
	// A short page was the last one: continue with the user's postRemovals entries (phase 2) unless stuck.
	if len(docs) < CleanupPage && !stuck {
		next.Phase = 2
		return next, false, nil
	}
	return next, stuck, nil
}

// purgeRemovals is phase 2 of PurgeUser (amendment 2026-10-18 (b)): postRemovals entries carry the author's uid
// (pseudonymous link), so they are deleted with the account: authorId == uid, one equality filter served by the
// single-field index, Limit(opsPage), no ordering. Deleted docs drop out of the next page (self-resuming).
// Normally 0 or a handful of entries (only moderated posts).
func (r *FirestoreRepo) purgeRemovals(ctx context.Context, uid string, cp Checkpoint) (Checkpoint, bool, error) {
	docs, err := r.client.Collection(removalsCollection).Where("authorId", "==", uid).Select().Limit(opsPage).Documents(ctx).GetAll()
	if err != nil {
		return cp, false, fmt.Errorf("posts: purge %s: removals query: %w", logger.HashUID(uid), err)
	}
	if len(docs) == 0 {
		return cp, true, nil
	}
	b := store.NewFirestoreBatch(r.client)
	for _, d := range docs {
		b.Delete(d.Ref)
	}
	if err := b.Commit(ctx); err != nil {
		return cp, false, fmt.Errorf("posts: purge %s: removals: %w", logger.HashUID(uid), err)
	}
	slog.InfoContext(ctx, "posts_purge_removals", "uid_hash", logger.HashUID(uid), "entries", len(docs))
	return cp, len(docs) < opsPage, nil
}

// PlanPurge counts the user's posts without writing anything (opsctl purge-posts --dry-run).
func (r *FirestoreRepo) PlanPurge(ctx context.Context, uid string) (PurgePlan, error) {
	q := r.client.Collection(postsCollection).Where("authorId", "==", uid).Limit(planCountCap)
	res, err := q.NewAggregationQuery().WithCount("n").Get(ctx)
	if err != nil {
		return PurgePlan{}, fmt.Errorf("posts: plan purge %s: %w", logger.HashUID(uid), err)
	}
	var out struct {
		N int64 `firestore:"n"`
	}
	if err := res.DataTo(&out); err != nil {
		return PurgePlan{}, fmt.Errorf("posts: plan purge decode: %w", err)
	}
	return PurgePlan{Posts: out.N}, nil
}

// exportedPost is one post in the manual export ("Deletes & privacy"): id, text, createdAt, hashtags and
// mentions as handles only (never the mentioned users' uids).
type exportedPost struct {
	ID        string    `json:"id"`
	Text      string    `json:"text"`
	CreatedAt time.Time `json:"createdAt"`
	Hashtags  []string  `json:"hashtags"`
	Mentions  []string  `json:"mentions"`
	// ReplyToPostID is set for replies; the parent's author is not exported (not the user's data).
	ReplyToPostID string `json:"replyToPostId,omitempty"`
	// Kind is set only for REPOST and QUOTE docs, with the id of the post they copy, so plain posts export
	// byte for byte as before. The copied text and its author are not the user's data and are not exported.
	Kind       string `json:"kind,omitempty"`
	RepostOfID string `json:"repostOfPostId,omitempty"`
	QuoteOfID  string `json:"quoteOfPostId,omitempty"`
	// The author's own disclosure labels; omitted when false so older exports are byte-identical.
	PaidPartnership bool   `json:"paidPartnership,omitempty"`
	MadeWithAI      bool   `json:"madeWithAi,omitempty"`
	ContentLabel    string `json:"contentLabel,omitempty"`
	// The effective reply policy of the conversation (a reply exports the policy it inherited); omitted when EVERYONE. Holds no user id.
	ReplyPolicy string `json:"replyPolicy,omitempty"`
	// The author's own poll: choices, closesAt, per-choice counts and the total; omitted for a post without a poll,
	// so plain posts export byte for byte as before. Counts are anonymous totals.
	Poll *exportedPoll `json:"poll,omitempty"`
	// BeaconID is the id of the author's own plan the post shared (FEATURE_POST_BEACON_EMBED); omitted without one, so plain
	// posts export byte for byte as before. The plan itself is exported by the beacons section.
	BeaconID string `json:"beaconId,omitempty"`
	// ViewCount is the post's rolled-up view count (F1 post views): an anonymous total, never who viewed. Always present
	// (0 for a post nobody viewed, or not yet rolled up).
	ViewCount int64 `json:"viewCount"`
}

// exportedPoll is a poll in the export.
type exportedPoll struct {
	Choices  []string  `json:"choices"`
	ClosesAt time.Time `json:"closesAt"`
	Counts   []int64   `json:"counts"`
	Total    int64     `json:"total"`
}

// ExportUser implements Exporter: it streams {"userId": ..., "posts": [...]} to w, newest first, in pages of
// opsPage (memory stays bounded). It is ExportUserPage called until done, so the bytes are the same either way.
func (r *FirestoreRepo) ExportUser(ctx context.Context, uid string, w io.Writer) error {
	var cur ExportCursor
	for {
		next, done, err := r.ExportUserPage(ctx, uid, cur, w)
		if err != nil || done {
			return err
		}
		cur = next
	}
}

// ExportCursor resumes ExportUserPage: the createdAt and id of the last post written. The zero value starts the
// section (writes its opening). It is saved between export deliveries, so its JSON shape is a persisted contract.
type ExportCursor struct {
	AfterAt time.Time `json:"afterAt"`
	AfterID string    `json:"afterId"`
}

// ExportUserPage implements PagedExporter: one call reads one page (<= opsPage posts, Q-E resumed after cur) and writes
// it; the first call also writes the opening and the call whose page comes back short the closing ]}. Written one after
// another the pieces are exactly what ExportUser writes, so an export too large for one delivery can stop between pages
// and resume in the next one (audit P1-4).
func (r *FirestoreRepo) ExportUserPage(ctx context.Context, uid string, cur ExportCursor, w io.Writer) (ExportCursor, bool, error) {
	q := r.authorQuery(uid).Limit(opsPage)
	if cur.AfterID == "" {
		if _, err := fmt.Fprintf(w, `{"userId":%q,"posts":[`, uid); err != nil {
			return ExportCursor{}, false, fmt.Errorf("posts: write export: %w", err)
		}
	} else {
		q = q.StartAfter(cur.AfterAt, r.client.Collection(postsCollection).Doc(cur.AfterID))
	}
	docs, err := q.Documents(ctx).GetAll()
	if err != nil {
		return ExportCursor{}, false, fmt.Errorf("posts: export %s: query: %w", logger.HashUID(uid), err)
	}
	enc := json.NewEncoder(w)
	var next ExportCursor
	for i, s := range docs {
		var d postDoc
		if err := s.DataTo(&d); err != nil {
			return ExportCursor{}, false, fmt.Errorf("posts: export decode post %s: %w", s.Ref.ID, err)
		}
		ep := exportedPost{ID: s.Ref.ID, Text: d.Text, CreatedAt: d.CreatedAt.UTC(), Hashtags: d.Hashtags, Mentions: make([]string, 0, len(d.Mentions)), ReplyToPostID: d.ReplyToID,
			PaidPartnership: d.PaidPartnership, MadeWithAI: d.MadeWithAI, ContentLabel: d.ContentLabel, ReplyPolicy: d.ReplyPolicy, BeaconID: d.BeaconID,
			ViewCount: max(d.ViewCount, 0)}
		if po := d.Poll.toPoll(); po != nil {
			ep.Poll = &exportedPoll{Choices: po.Options, ClosesAt: po.ClosesAt, Counts: po.Counts, Total: po.Total}
		}
		if k := Kind(d.Kind); k == KindRepost || k == KindQuote {
			ep.Kind, ep.RepostOfID, ep.QuoteOfID = d.Kind, d.RepostOfID, d.QuoteOfID
		}
		if ep.Hashtags == nil {
			ep.Hashtags = []string{}
		}
		for _, m := range d.Mentions {
			ep.Mentions = append(ep.Mentions, m.Handle)
		}
		if i > 0 || cur.AfterID != "" {
			if _, err := io.WriteString(w, ","); err != nil {
				return ExportCursor{}, false, fmt.Errorf("posts: write export: %w", err)
			}
		}
		if err := enc.Encode(ep); err != nil {
			return ExportCursor{}, false, fmt.Errorf("posts: write export: %w", err)
		}
		next = ExportCursor{AfterAt: d.CreatedAt, AfterID: s.Ref.ID}
	}
	if len(docs) == opsPage {
		return next, false, nil
	}
	if _, err := io.WriteString(w, "]}\n"); err != nil {
		return ExportCursor{}, false, fmt.Errorf("posts: write export: %w", err)
	}
	return ExportCursor{}, true, nil
}
