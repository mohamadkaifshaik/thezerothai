# Timeline merge: benchmarks and baseline

Home builds one page from the author-recent pseudo source (up to `CACHE_AUTHOR_RECENT_ENTRIES` = 2,000 authors ×
`posts.MaxRecent` = 20 posts) plus the chunk queries, through `timeline.Merge` and, when chunks are refilled,
`markRefills`. Both currently sort every known post to return one page. This file records the measured baseline that
a faster implementation is compared against.

## Workloads

`backend/internal/timeline/merge_bench_test.go`:

| Benchmark | Input |
|---|---|
| `BenchmarkMergeHome2k` | one pseudo source, 2,000 authors × 20 posts, limit 50 (the instance cap) |
| `BenchmarkMergeHome5k` | the same with 5,000 authors (cap raised) |
| `BenchmarkMarkRefills5k` | one refill round: 5,000 × 20 covered posts and 10 filled chunks |
| `BenchmarkTimelineMerge` | the existing small case in `merge_test.go` (167 chunks × 2 posts) |

## Correctness guard

`backend/internal/timeline/merge_diff_test.go` compares `Merge` and `markRefills` with frozen reference copies on
10,000 random inputs each. The inputs include duplicates across sources (sometimes as different pointers), ties on
`createdAt`, moderation and author filters, mixed `Filled`, and limits below 1. Every `Page` field must match, including
which pointer survives a duplicate. `TestMergeDiffRunSources` also pins that passing each author's run as its own
source gives the same page as the concatenated pseudo source.

The guard was checked against three planted bugs (applied with `go test -overlay`, never committed): `sort.Slice` in
place of `sort.SliceStable`, no duplicate skip, and `<=` in place of `<` at the refill cut. Each one failed the tests.

## Baseline

The raw output is in [`timeline-merge-baseline-2026-12-20.txt`](timeline-merge-baseline-2026-12-20.txt). It was taken at `bc17098` on 4 vCPU
Intel Xeon @ 2.30 GHz, go1.26, with `-count=10`.

| Benchmark | sec/op | B/op | allocs/op |
|---|---:|---:|---:|
| MergeHome2k | 22.64 ms ± 20% | 320.5 KiB | 5 |
| MergeHome5k | 138.1 ms ± 9% | 784.5 KiB | 5 |
| MarkRefills5k | 47.17 ms ± 7% | 21.19 MiB | 32 |
| TimelineMerge | 9.88 µs ± 11% | 2.74 KiB | 5 |

**Noise floor.** A second run on the unchanged tree showed no significant difference on any row (benchstat `~`,
p ≥ 0.089). The spread between runs is ±7–20%, so a claimed gain must be well past that and significant at p < 0.05.

## Reproduce and compare

From `backend/`:

```sh
go install golang.org/x/perf/cmd/benchstat@latest
go test -run '^$' -bench 'MergeHome|MarkRefills|TimelineMerge' -benchmem -count=10 ./internal/timeline/ > new.txt
benchstat ../docs/audits/timeline-merge-baseline-2026-12-20.txt new.txt
go test -race -run Diff ./internal/timeline/
```

Absolute times depend on the machine. Compare runs from the same machine, and re-take the baseline there if needed.
