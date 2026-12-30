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

The raw output is in [`timeline-merge-baseline-2026-12-20.txt`](data/timeline-merge-baseline-2026-12-20.txt). It was taken at `bc17098` on 4 vCPU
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
benchstat ../docs/audits/data/timeline-merge-baseline-2026-12-20.txt new.txt
go test -race -run Diff ./internal/timeline/
```

Absolute times depend on the machine. Compare runs from the same machine, and re-take the baseline there if needed.

## Milestone 3 result

`Merge` and `markRefills` no longer sort:
- Each source is split into its newest-first runs. The author-recent pseudo source has one run per author, and each chunk result is one run.
- Posts older than the bound are dropped run by run.
- A heap merges the runs, breaking position ties by run order, which is the order a stable sort keeps. It stops one kept post past the page.
- `markRefills` reads its cut off the same heap.

The differential and property tests pass unchanged. The raw output is in
[`timeline-merge-m3-2026-12-20.txt`](data/timeline-merge-m3-2026-12-20.txt). Same machine, `-count=10`, benchstat against the baseline:

| Benchmark | Before | After | Change | B/op before → after |
|---|---:|---:|---:|---:|
| MergeHome2k | 22.64 ms | 1.35 ms | −94.0% (p=0.000) | 320.5 KiB → 458.6 KiB |
| MergeHome5k | 138.1 ms | 10.78 ms | −92.2% (p=0.000) | 784.5 KiB → 1,362.6 KiB |
| MarkRefills5k | 47.17 ms | 10.56 ms | −77.6% (p=0.000) | 21.19 MiB → 1.33 MiB |
| TimelineMerge | 9.88 µs | 13.93 µs | +41% (p=0.000) | 2.7 KiB → 544 B |

**Trade-offs**

- *Small chunk-only pages.* `TimelineMerge` models 167 chunk results of two posts with no cached authors, and it got slower by about 4 µs per page. Finding the runs costs one comparison per post. The old code rejected most of these posts with a single comparison against the bound before sorting the few that remained. A page like this also makes 11 or more Firestore round trips, so the 4 µs does not show up in practice.
- *Home-scale memory per call.* It grows by one run cursor per author, about 72 B, plus the slice growth. The 5k refill target of under 100 KB was not met: 1.33 MiB remains, almost all of it run cursors.
- *What remains at Home scale.* The remaining time is reading each cached post once to find where runs end, which the sorting version also did. Removing it would need the caller to promise that each source is already sorted (a new `Source` field). That changes the API, so it is left out.

The `time.Time.Compare` form of `Compare` was also tried. It made no measurable difference and was not kept.

## Milestone 4 result

**Why M4.1 was done.** After Milestone 3, a CPU profile of a fully cached Home showed where the time went. The setup was 2,000 followees whose author-recent entries are all complete, the production `posts.Cache` with its LRU and single mutex, the real `GetHomeTimeline` handler and 16 concurrent callers on 4 CPUs.

| Function | Share of Home CPU |
|---|---:|
| `posts.Cache.AuthorRecent` → `cache.LRU.Get`, mostly mutex lock and unlock slow paths | 43% |
| `Merge` | 17% |

Home took the LRU's lock once per followee on every request.

**Change.** The batched path answers exactly what per-key lookups answer and falls back to `AuthorRecent` for any other `Reader`.
- `cache.LRU.GetMany` locks once per 256 keys.
- `posts.Cache.AuthorRecentMany` keeps stale entries evicted, not served.
- The new optional `posts.AuthorRecentBatcher` interface carries it, and `homeSources` uses it when the reader implements it.

**Measured** on the same machine:

| Workload | Per author | Batched | Change |
|---|---:|---:|---:|
| Cached Home, 2,000 followees, 16 callers (whole request, n=8) | 1.53 ms | 0.645 ms | −57.8% (p=0.000) |
| `BenchmarkLRUHomeLookups2kGet` / `…GetMany` (2,000 lookups, 16 goroutines) | 817 µs | 192 µs | −77% |

Bytes and allocations per Home request did not change.

**Checks.**
- `TestHomeBatchedAuthorRecentMatchesPerAuthor` runs a cold open, a cached reopen and a refresh through both paths. It requires equal responses (token bytes aside, since they are sealed with a random nonce), equal per-step chunk query counts, and one batch call per request. Two planted bugs failed it: every lookup missing, and entries served without posts.
- A compile-time assertion keeps the posts service implementing the batch, so Home cannot silently fall back.

**B7 withdrawn.** The group security sheet's `ListView(shrinkWrap: true)` builds at most the 32 members of a group (`MaxGroupMembers`, `kMaxGroupMembers`) plus three rows. `shrinkWrap` is what sizes the bottom sheet to its content, and with `shrinkWrap` a `ListView.builder` would lay out every child anyway. There is nothing to gain, so nothing was changed.

**End-to-end regression check** (`loadtest/scenarios/timeline_read.js`, defaults: 200 viewers following 10–45 authors, 2 min). This was run against the local emulators with the API configured as the loadtest README says, plus `RATE_LIMIT_GRAPH_FOLLOW_PER_MIN=100000` so setup can seed the follows. The emulator data was cleared before each run. With so few followees per viewer this scenario cannot show the 2k-author gain; it checks only that nothing regressed. Main was run twice to measure the noise between two runs of the same build.

| k6 p95 | main | main again | M4 |
|---|---:|---:|---:|
| `home_refresh` | 26.76 ms | 29.87 ms | 29.86 ms |
| `home_older` | 19.91 ms | 26.05 ms | 23.81 ms |
| `user_timeline` (not touched by M4) | 12.08 ms | 18.52 ms | 15.42 ms |
| failed requests | 0 / 9,330 | 0 / 9,349 | 0 / 9,331 |

All three runs passed every threshold. M4 lies within the main-vs-main spread on every RPC. Server-side, a refresh answered from cache alone (`query_waves_min=0`) had p95 3 ms in all three runs.

## Milestone 5: final verification

All four milestones together (M1's fixes merged into the M2→M3→M4 stack) on branch `claude/m5-audit-final-verification`:
- `make fmt` and `make vet` are clean, `git diff --check` against main is clean, and golangci-lint v2.14.0 reports 0 issues.
- `go test -race -shuffle=on ./...` passes in all 62 packages.
- Only backend Go files and this audit directory changed. There are no proto, Firestore schema or Flutter changes.

**Final comparison.** Main's code and the final code ran interleaved on the same machine, 10 samples each. Main ran a second time to measure noise: every row of that comparison is `~` (p ≥ 0.143). The raw data is in [`timeline-merge-final-2026-12-20.txt`](data/timeline-merge-final-2026-12-20.txt).

| Benchmark | main | final | time | bytes/op | allocs/op |
|---|---:|---:|---:|---:|---:|
| Cached Home request, 2,000 followees, 16 callers | 1.81 ms | 0.587 ms | −67.5% | −0.4% | 323 → 331 |
| `MergeHome2k` | 23.1 ms | 1.29 ms | −94.4% | +43% (321 → 459 KiB) | 5 → 15 |
| `MergeHome5k` | 142 ms | 8.09 ms | −94.3% | +74% (785 KiB → 1.33 MiB) | 5 → 18 |
| `MarkRefills5k` | 46.1 ms | 7.71 ms | −83.3% | −93.7% (21.2 → 1.33 MiB) | 32 → 17 |
| `TimelineMerge` (3 small sources) | 9.12 µs | 12.1 µs | **+32.6%** | −81% | 5 → 3 |

Every change is significant at p = 0.000.

**Costs to weigh before merging:**
- The small merge (three short sources, the common case on profile and user timelines) is about 3 µs slower per call.
- The large merges hold a heap of run cursors, so they allocate more bytes than the old flat sort, but far less time.
- Neither changes output: the 10,000-case diff tests still pass against the frozen copies of the old code.

**Not measured:**
- Production latency. Local emulators are not Cloud Run with Firestore, so the k6 check above only shows that nothing regressed end to end.
- M1's fixes, which are correctness fixes and are covered by tests, not benchmarks.
