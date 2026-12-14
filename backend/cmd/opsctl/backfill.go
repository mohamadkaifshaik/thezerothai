package main

import (
	"context"
	"errors"
	"fmt"
	"io"
	"strings"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// backfillHasMedia is `opsctl backfill-has-media`: it gives every post document that lacks `hasMedia`
// the field, through posts.HasMediaBackfiller (the one definition, posts.HasMediaFor). Pages of <= 500 posts by __name__;
// at most posts.BackfillMaxWrites (5,000) writes per run, after which it stops, prints the checkpoint and says to rerun
// with --after on another day. A rerun (or a run after it finished) finds nothing missing and writes nothing. --dry-run scans
// and counts the same posts and writes nothing. The shared driveLoop retries a failed page (a post deleted between
// the read and the commit) and prints one progress line per page; the backfiller logs one `backfill_has_media` line each.
func backfillHasMedia(ctx context.Context, b *backends, after string, dryRun bool, out io.Writer) error {
	if b.backfiller == nil {
		return errors.New("backfill-has-media: no backfiller configured")
	}
	return runPostsBackfill(ctx, "backfill-has-media",
		"more posts may lack hasMedia: rerun on another day with --after %s (a rerun without --after is also correct, it only re-reads)\n",
		b.backfiller.BackfillHasMedia, after, dryRun, out)
}

// backfillThreadFields is `opsctl backfill-thread-fields`: populates isAuthorThread, threadIndex,
// threadLength, rootAuthorId and topReplyId on legacy post documents.
func backfillThreadFields(ctx context.Context, b *backends, after string, dryRun bool, out io.Writer) error {
	if b.threadBackfiller == nil {
		return errors.New("backfill-thread-fields: no thread backfiller configured")
	}
	return runPostsBackfill(ctx, "backfill-thread-fields",
		"more posts may lack thread fields: rerun on another day with --after %s\n",
		b.threadBackfiller.BackfillThreadFields, after, dryRun, out)
}

// backfillArticleExcerpts is `opsctl backfill-article-excerpts`: populates the denormalized `excerpt` field on legacy
// articles/{id} documents so ListArticles avoids fetching 180 KB bodies.
func backfillArticleExcerpts(ctx context.Context, b *backends, after string, dryRun bool, out io.Writer) error {
	if b.articleExcerptBackfiller == nil {
		return errors.New("backfill-article-excerpts: no article excerpt backfiller configured")
	}
	return runPostsBackfill(ctx, "backfill-article-excerpts",
		"more articles may lack excerpt: rerun on another day with --after %s (a rerun without --after is also idempotent)\n",
		b.articleExcerptBackfiller.BackfillExcerpts, after, dryRun, out)
}

func runPostsBackfill(
	ctx context.Context,
	name, cappedHint string,
	step func(context.Context, posts.BackfillCheckpoint, posts.BackfillOptions) (posts.BackfillCheckpoint, posts.BackfillState, error),
	after string,
	dryRun bool,
	out io.Writer,
) error {
	opts := posts.BackfillOptions{DryRun: dryRun}
	var last posts.BackfillCheckpoint
	var state posts.BackfillState
	err := driveLoop(ctx, out, posts.BackfillCheckpoint{After: after},
		func(ctx context.Context, cp posts.BackfillCheckpoint) (posts.BackfillCheckpoint, bool, error) {
			next, st, err := step(ctx, cp, opts)
			if err != nil {
				return cp, false, err
			}
			last, state = next, st
			return next, st != posts.BackfillMore, nil
		}, describeBackfill, name)
	if err != nil {
		return err
	}
	switch {
	case dryRun:
		fmt.Fprintf(out, "dry-run: scanned=%d missing=%d would_update=%d runs_needed=%d (nothing written)\n",
			last.Scanned, last.Missing, last.Missing, runsNeeded(last.Missing))
	case state == posts.BackfillCapped:
		fmt.Fprintf(out, "%s: write cap of %d reached: scanned=%d updated=%d checkpoint=%s\n"+cappedHint,
			name, posts.BackfillMaxWrites, last.Scanned, last.Updated, checkpointOrDash(last.After), last.After)
	default:
		fmt.Fprintf(out, "%s: complete: scanned=%d updated=%d checkpoint=%s\n",
			name, last.Scanned, last.Updated, checkpointOrDash(last.After))
	}
	return nil
}

// describeBackfill renders a checkpoint for driveLoop's per-page progress line.
func describeBackfill(cp posts.BackfillCheckpoint) string {
	return fmt.Sprintf("scanned=%d missing=%d updated=%d checkpoint=%s", cp.Scanned, cp.Missing, cp.Updated, checkpointOrDash(cp.After))
}

func checkpointOrDash(after string) string {
	if after == "" {
		return "-"
	}
	return after
}

// runsNeeded is how many capped runs finish missing writes: ceil(missing / BackfillMaxWrites), 0 when nothing is missing.
func runsNeeded(missing int) int {
	return (missing + posts.BackfillMaxWrites - 1) / posts.BackfillMaxWrites
}

// validBackfillAfter checks --after: a document id, so it cannot contain a path separator.
func validBackfillAfter(after string) bool { return !strings.Contains(after, "/") }
