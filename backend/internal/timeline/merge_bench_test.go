package timeline

import (
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// Home-scale benchmarks for Merge and markRefills. BenchmarkTimelineMerge (merge_test.go) covers 334 posts; these use
// the author-recent pseudo source homeSources builds, at the instance cap (CACHE_AUTHOR_RECENT_ENTRIES = 2,000 authors
// x posts.MaxRecent = 20 posts) and above it. Compare runs with benchstat:
//
//	go test -run '^$' -bench 'MergeHome|MarkRefills' -benchmem -count=10 ./internal/timeline/ > old.txt
//	go test -run '^$' -bench 'MergeHome|MarkRefills' -benchmem -count=10 ./internal/timeline/ > new.txt
//	benchstat old.txt new.txt

// authorRuns returns authors newest-first runs of perAuthor posts each, with ids unique and times spread
// deterministically across authors (as covered authors' cache entries are).
func authorRuns(authors, perAuthor int) [][]*posts.Post {
	runs := make([][]*posts.Post, authors)
	id := int64(1)
	for a := range runs {
		run := make([]*posts.Post, perAuthor)
		for i := range run {
			run[i] = &posts.Post{ID: pid(id), CreatedAt: time.UnixMilli(1000 + (id*7919)%1_000_003).UTC()}
			id++
		}
		sortDesc(run)
		runs[a] = run
	}
	return runs
}

// pseudoSource concatenates runs the way homeSources builds its author-recent pseudo source.
func pseudoSource(runs [][]*posts.Post) Source {
	var src Source
	for _, r := range runs {
		src.Posts = append(src.Posts, r...)
	}
	return src
}

func benchMergeHome(b *testing.B, authors int) {
	srcs := []Source{pseudoSource(authorRuns(authors, posts.MaxRecent))}
	b.ReportAllocs()
	b.ResetTimer()
	for b.Loop() {
		Merge(srcs, 50, nil)
	}
}

func BenchmarkMergeHome2k(b *testing.B) { benchMergeHome(b, 2_000) }
func BenchmarkMergeHome5k(b *testing.B) { benchMergeHome(b, 5_000) }

// BenchmarkMarkRefills5k: one refill round with 5,000 covered authors and ten filled uncovered chunks.
func BenchmarkMarkRefills5k(b *testing.B) {
	extra := []Source{pseudoSource(authorRuns(5_000, posts.MaxRecent))}
	chunkRuns := authorRuns(10, 5)
	cs := make([]chunkState, len(chunkRuns))
	b.ReportAllocs()
	b.ResetTimer()
	for b.Loop() {
		for i := range cs {
			cs[i] = chunkState{posts: chunkRuns[i], filled: true}
		}
		markRefills(cs, extra, 50)
	}
}
