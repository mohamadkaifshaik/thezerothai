# Hot social counters

Firestore sustains about one write a second on one document. An account, community or list that gains people faster than
that makes the follows and joins themselves contend, not just the count. `HOT_SOCIAL_COUNTER_THRESHOLD` moves those count
changes to `hotCounters/{family}_{id}_{0..9}` once the count reaches the threshold. A cron tick (every five minutes in prod,
hourly in dev, which has no publish-scheduled job) folds them back into `followersCount`, `memberCount` or `followerCount` (`backend/pkg/platform/hotcount`).

| Setting | Meaning |
| --- | --- |
| `0` (default, prod today) | Off. Every change writes the count directly. |
| `1000` (dev) | At 1,000 or more, changes go to the pending documents. |

People see one difference: the shown count of a hot account can be up to about five minutes behind (an hour in dev). The relationship itself
(following, member) is immediate.

## Turn it on in prod

1. Apply the dev Terraform, which sets the threshold there, and let it run for a few days. Check that the `hot_counter_fold` log line shows `error` absent and `more=false`.
2. Set `HOT_SOCIAL_COUNTER_THRESHOLD` to `1000` in `infra/terraform/envs/prod/main.tf` and apply it the usual way.

## Turn it off

Set it to `0`. The fold keeps running on every tick, so pending changes still reach the counts.

Rolling the API back to a build that does not have this feature stops the fold. Pending changes then wait, uncounted, until a newer build
runs. Set the threshold to `0` and wait for one tick (or call `/internal/cron/hot-counter-fold`) before such a rollback.

## Check or repair a count

`opsctl graph-verify` and `opsctl recount-list-follows` count the pending changes as stored, and a repair with `--write` removes
them in the same transaction.

## What it does not cover

- Creator insights: a follow also writes one of the creator's 4 `dailyStats` documents, so with `creator_insights` on an account
  still takes about 4 follows a second. See "Hot creators" in `creator-insights-rollout.md`.
- Blocks, bans, accepted follow requests and account deletion always write the count directly.
