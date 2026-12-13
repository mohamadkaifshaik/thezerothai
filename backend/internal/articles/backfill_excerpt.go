package articles

import (
	"context"
	"fmt"
	"log/slog"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	excerptBackfillPageSize = 200
	excerptBackfillPace     = 100 * time.Millisecond
)

// ExcerptBackfiller populates the denormalized `excerpt` field on legacy articles/{id} documents that were saved
// before M-7 added it. Idempotent: documents that already carry `excerpt` are skipped.
type ExcerptBackfiller interface {
	BackfillExcerpts(ctx context.Context, cp posts.BackfillCheckpoint, opts posts.BackfillOptions) (posts.BackfillCheckpoint, posts.BackfillState, error)
}

type firestoreExcerptBackfiller struct {
	client *firestore.Client
}

// NewExcerptBackfiller returns an ExcerptBackfiller backed by Firestore.
func NewExcerptBackfiller(client *firestore.Client) ExcerptBackfiller {
	return &firestoreExcerptBackfiller{client: client}
}

func (b *firestoreExcerptBackfiller) BackfillExcerpts(ctx context.Context, cp posts.BackfillCheckpoint, opts posts.BackfillOptions) (posts.BackfillCheckpoint, posts.BackfillState, error) {
	maxWrites := opts.MaxWrites
	if maxWrites <= 0 {
		maxWrites = posts.BackfillMaxWrites
	}
	pageSize := opts.PageSize
	if pageSize <= 0 || pageSize > excerptBackfillPageSize {
		pageSize = excerptBackfillPageSize
	}

	q := b.client.Collection("articles").OrderBy(firestore.DocumentID, firestore.Asc).Limit(pageSize)
	if cp.After != "" {
		q = q.StartAfter(cp.After)
	}
	docs, err := q.Documents(ctx).GetAll()
	if err != nil {
		return cp, posts.BackfillMore, fmt.Errorf("articles: backfill excerpts list: %w", err)
	}
	if len(docs) == 0 {
		return cp, posts.BackfillDone, nil
	}

	next := cp
	batch := store.NewFirestoreBatch(b.client)
	batchWrites := 0
	capped := false

	for _, d := range docs {
		prevAfter := next.After
		next.Scanned++
		next.After = d.Ref.ID
		data := d.Data()
		if _, hasExcerpt := data["excerpt"]; hasExcerpt {
			continue
		}
		next.Missing++
		if opts.DryRun {
			continue
		}
		if next.Updated >= maxWrites {
			capped = true
			// Keep checkpoint before this unwritten doc so a rerun with --after picks it up.
			next.After = prevAfter
			next.Scanned--
			next.Missing--
			break
		}
		var rec record
		if err := d.DataTo(&rec); err != nil {
			return cp, posts.BackfillMore, fmt.Errorf("articles: backfill excerpts decode %s: %w", d.Ref.ID, err)
		}
		batch.Update(d.Ref, []firestore.Update{{Path: "excerpt", Value: excerptOf(rec.Body)}})
		batchWrites++
		next.Updated++
	}

	if batchWrites > 0 {
		if err := batch.Commit(ctx); err != nil {
			return cp, posts.BackfillMore, fmt.Errorf("articles: backfill excerpts commit: %w", err)
		}
		// Pace consecutive write batches to stay well below Firestore write limits.
		select {
		case <-ctx.Done():
			return next, posts.BackfillMore, ctx.Err()
		case <-time.After(excerptBackfillPace):
		}
	}

	slog.InfoContext(ctx, "backfill_article_excerpts", "scanned", next.Scanned, "missing", next.Missing, "updated", next.Updated, "dry_run", opts.DryRun)

	if capped {
		return next, posts.BackfillCapped, nil
	}
	if len(docs) < pageSize {
		return next, posts.BackfillDone, nil
	}
	return next, posts.BackfillMore, nil
}
