# Creator insights rollout: cost and hot creators

This is the go/no-go sheet for turning `FEATURE_CREATOR_INSIGHTS` on beyond `off` (audit items P1-3, P1-4 and P1-5).
It covers what the feature costs in Firestore reads and writes, where it stops, and what to watch.

## The one thing to know before the flag leaves `off`

Stats are staged for **every author** as soon as the flag is anything other than `off`, not only for the people it
enables (`backend/internal/identity/daily_stats.go`). An allowlist or a 1% ramp therefore controls who can **see**
insights, not what they **cost**. The write cost starts in full at the first non-`off` value.

## Costs

| What | Per | Cost |
| --- | --- | --- |
| Extra write on a like, repost, reply, quote or follow received | event | 1 Firestore write (same commit as the event) |
| View rollup and hot-post fold | fold batch, author and shard | at most 1 write |
| `GetCreatorInsights`, 28-day window | call that misses the cache | up to 224 dailyStats docs (2 × 28 days × 4 shards) + up to 15 post rows |
| `GetCreatorInsights`, repeat within 60 s | call that hits the cache | 0 reads |
| `GetCreatorInsights`, first manual refresh of a cached answer | call that skips the cache | same as a miss |

### Reads (P1-3)

The per-user limit (`RATE_LIMIT_CREATOR_INSIGHTS_PER_MIN`, 10) is kept per instance, so a client looping on the call
could reach about 60 calls a minute across 6 instances, about 14,000 reads a minute. Each instance now keeps the answer
for 60 s, keyed by user, window and IST day (`identity.InsightsCacheTTL`). A manual refresh (`X-Dz-Refresh: 1`, sent by
pull to refresh and Retry) skips an answer that a plain call cached, but not one that another refresh built. So the same
loop now costs at most two full reads per instance, window and minute: about 2,900 reads a minute for one window on 6
instances, a fifth of before (half that without the header). A shared limiter would close the rest, but there is no
shared store at Stage 0.

### Writes (P1-5)

The extra writes are about equal to the number of likes, reposts, replies, quotes and follows the platform commits in a
day. The api logs `creator_insights_stats_staged` once per 1,000 staged writes, by audience; the log-based metric of
the same name is on the monitoring module.

The budget alert `creator_insights_stats_staged_budget` fires when one day's sum is above
`creator_insights_staged_per_day` batches (default 20, so about 20,000 staging attempts a day). It is created only where `enable_creator_insights_staging_alert` is true, since its cost (about $0.20 a month
for one condition) is approved. KK approved it on 2026-12-12 and prod turns it on; dev leaves it off.

### Reconcile before changing the rollout

Pause expansion on an estimate alert. For the same project, database and complete UTC day, record all of the following.

- Sum the staging events across revisions and both audiences and multiply by 1,000. Processes can restart
  with up to 999 unreported attempts per audience. Failed transactions and retries inflate the count.
- Count successful, distinct operations that actually stage statistics, including rollup commits.
  Exclude aborted transactions, replayed requests and no-ops. Use commit evidence for attribution.
- Sum `firestore.googleapis.com/document/write_count` over the same period, and compare with the
  previous seven comparable days. This counts the whole database. Explain changes in unrelated traffic,
  workload mix, failed batches and restarts before attributing any difference to Insights.

Run `jq -ef scripts/promotion/checks/reconcile-insights.jq daily.json` on a redacted summary.
This example uses synthetic counts. Set `budget_batches` from the active Terraform threshold.
Only enter `confirmed_stats_writes` with independent commit evidence. Never substitute the project total
or zero for a missing count. `scripts/cost-firestore.sh` gives a whole-project rolling comparison only.

```json
{
  "staged_events": 2,
  "confirmed_stats_writes": 1850,
  "database_writes": 11500,
  "previous_days": [9600, 9800, 9400, 9500, 9900, 9700, 9650],
  "budget_batches": 20
}
```

Attach the figures, window, explanation and reviewer decision to the rollout record. If commit evidence is
unavailable or the estimates disagree materially, hold expansion and investigate. A quiet estimate alone
cannot authorize an increase. Recheck the verified spend against the approved budget before each change.

## Go / no-go

Go only when all of these hold:

1. **Projected writes fit the budget.** Take the last 7 days of like, repost, reply, quote and follow commits (the
   Firestore writes chart, or the api request log). Their daily average is the expected extra writes a day. It must be
   under `creator_insights_staged_per_day` × 1,000, or the owner has approved the paid spend above it in writing.
2. **The budget alert is on** in that environment, with its cost approved.
3. **The hot-creator load test passed** on the current main: `make loadtest SCENARIO=creator_hot` at the defaults, with
   `creator_like_other` and `creator_follow_other` at 0 and the `CREATOR VERIFY` line equal to `creator_like_ok` and
   `creator_follow_ok`.
4. **`CREATOR_INSIGHTS_STATS_SINCE`** is set to the IST day the flag leaves `off`.
5. **The dailyStats TTL** is deployed (the `creator_insights_ttl_guard` in `infra/terraform/envs/prod/main.tf` already
   refuses a plan without it).

## Stop lines after go

| Signal | Action |
| --- | --- |
| Staging estimate alert fires | Hold expansion and reconcile the day as above. |
| Confirmed committed spend exceeds budget two days in a row | Set `FEATURE_CREATOR_INSIGHTS=off`. Staging stops at once. |
| Likes or follows failing with ABORTED or UNAVAILABLE above 0.1% of calls in an hour | Set the flag `off`, then follow the hot-creator section below. |

When the flag goes back on after a stop, move `CREATOR_INSIGHTS_STATS_SINCE` to the day it resumes, so no window
compares against the gap.

## Hot creators (P1-4)

One creator's day is 4 shard docs. Firestore sustains about one write a second on a document, so a creator can take
about 4 stat writes a second, summed over every like, repost, reply, quote and follow they receive. Above that, the
like or follow that carries the stat contends with others and can be retried or fail, not just the stat.

Hot **posts** already move their likes and reposts to the counter rollup once `HOT_COUNTER_THRESHOLD` is set, which
writes the day once per fold. `HOT_SOCIAL_COUNTER_THRESHOLD` does the same for the follower count, but not for this daily stat. Follows and replies, and creators whose likes spread over many posts, are not covered.

`loadtest/scenarios/creator_hot.js` drives about 10 writes a second into one creator's day and checks that nothing is
lost. The emulator does not enforce the per-document limit, so it proves behaviour, not capacity.

Decision, in order:

1. **Now:** keep 4 shards. Set `HOT_COUNTER_THRESHOLD` in any environment where the flag is on, so viral posts fold.
2. **If any creator is seen above about 2 stat writes a second for 5 minutes** (half of capacity, read from the
   contention errors of the stop line above), raise `DailyStatsShards` to 8. That is a one-line change: existing docs
   keep their ids, capacity doubles, and a cache-missing insights call reads up to 448 docs instead of 224.
3. **If a creator outgrows 8 shards**, move their follow and engagement stats to the rollup above a per-creator
   threshold, as hot posts do. That needs a design of its own (how a writer learns the creator is hot without an extra
   read) and is not built.
