package main

import (
	"bytes"
	"context"
	"strings"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

type fakeArticleExcerptBackfiller struct {
	pages []struct {
		cp    posts.BackfillCheckpoint
		state posts.BackfillState
	}
	idx  int
	seen []posts.BackfillCheckpoint
	dry  []bool
}

func (f *fakeArticleExcerptBackfiller) BackfillExcerpts(_ context.Context, cp posts.BackfillCheckpoint, opts posts.BackfillOptions) (posts.BackfillCheckpoint, posts.BackfillState, error) {
	f.seen = append(f.seen, cp)
	f.dry = append(f.dry, opts.DryRun)
	p := f.pages[f.idx]
	f.idx++
	return p.cp, p.state, nil
}

func TestBackfillArticleExcerpts_DryRunAndCapped(t *testing.T) {
	t.Run("dry-run", func(t *testing.T) {
		bf := &fakeArticleExcerptBackfiller{pages: []struct {
			cp    posts.BackfillCheckpoint
			state posts.BackfillState
		}{
			{cp: posts.BackfillCheckpoint{After: "a10", Scanned: 10, Missing: 4}, state: posts.BackfillDone},
		}}
		var out bytes.Buffer
		err := backfillArticleExcerpts(context.Background(), &backends{articleExcerptBackfiller: bf}, "", true, &out)
		if err != nil {
			t.Fatal(err)
		}
		if !bf.dry[0] || !strings.Contains(out.String(), "dry-run: scanned=10 missing=4 would_update=4") {
			t.Fatalf("unexpected dry-run output: %s", out.String())
		}
	})

	t.Run("capped prints checkpoint", func(t *testing.T) {
		bf := &fakeArticleExcerptBackfiller{pages: []struct {
			cp    posts.BackfillCheckpoint
			state posts.BackfillState
		}{
			{cp: posts.BackfillCheckpoint{After: "a200", Scanned: 200, Missing: 200, Updated: 200}, state: posts.BackfillMore},
			{cp: posts.BackfillCheckpoint{After: "a5000", Scanned: 5000, Missing: 5000, Updated: 5000}, state: posts.BackfillCapped},
		}}
		var out bytes.Buffer
		err := backfillArticleExcerpts(context.Background(), &backends{articleExcerptBackfiller: bf}, "a000", false, &out)
		if err != nil {
			t.Fatal(err)
		}
		if bf.seen[0].After != "a000" {
			t.Fatalf("initial checkpoint = %q, want a000", bf.seen[0].After)
		}
		if !strings.Contains(out.String(), "backfill-article-excerpts: write cap of 5000 reached: scanned=5000 updated=5000 checkpoint=a5000") {
			t.Fatalf("unexpected capped output: %s", out.String())
		}
	})
}
