# Rankings release runbook (dev → prod)

The Regional Rankings feature ships behind `FEATURE_RANKINGS`. It is off in both envs. No prod data exists yet: before
the upgrade (M1–M7) no Scheduler job called the rollup and prod had no flag at all, so there is nothing to backfill.

## What runs where

| Piece | How it runs | Cost |
|---|---|---|
| Scoring | Inline on engagement and post events (likes, reposts, comments, shares, plan check-ins, watch/read signals). Capped per actor→creator pair (20 pts a day without plans, 40 pts in any 7 days with them), per creator (the best 3 posts, videos or articles of a day) and per organiser (3 scored plans/day). The rules and why: [fair scoring](../design/RANKINGS.md). Unlikes and deletes are revoked. | 1 Firestore transaction per scored event. No-op (1 read) when the creator is not opted in. |
| Daily rollup | It runs on the existing hourly `trends-refresh` Scheduler tick (`withRankingsRollup`), at most once a day from 02:30 IST, and is protected by a 10-minute lease in `rankingsMeta/rollupLock`. | It streams `rankingsDaily` for 30 days, rewrites only boards whose content hash changed, and writes one `rankingsUserRanks/{uid}` per opted-in creator. The first run of a week also notes each creator's place in their city in `rankingsUserRanks/weeks_{uid}`, the last six weeks of it. It uses no new Scheduler job, which keeps us inside the free tier of 3 jobs. |
| Reads | `GetLeaderboard` reads 1 snapshot + 1 rank doc + the profile. The app caches boards on the device until `next_refresh_at`. | About 3 reads per board open, and 0 on a repeat open the same day. |
| Alert | `rankings_rollup_missing` (logs metric `rankings_rollup_success`), behind `enable_rankings_rollup_alert` (default false). | About $0.35 per month. Needs cost approval in prod. |

## 1. Dev validation (`dzeroth-dev`)

1. Deploy the indexes and field overrides: `firebase deploy --only firestore:indexes --project dzeroth-dev`. Confirm
   that `check-field-overrides.sh` passes in CI (159 overrides). `rankingsDaily.tally` and `rankingsEvents.days` should be exempt before the
   server that writes them serves traffic.
2. Set `feature_rankings = "allowlist"` and `feature_rankings_allowlist` (at most 6 uids, per the dev ceiling) in the dev
   tfvars. Then run `terraform plan` (it should show only the env var change) and `apply`.
3. With 3 or more allowlisted test accounts in the same city:
   - [ ] Join from Rankings. The consent dialog appears, and the city is the catalogue city (no GPS stored: check
     `rankingsProfiles/{uid}` holds only area id, city, state and country codes).
   - [ ] Cross-engage (like, comment, share, plan check-in). `rankingsEvents` gets ledger docs, and the pair cap stops
     at 20 pts a day (posts, videos, articles) and at 40 pts in 7 days. A 4th post liked by one account the same day adds
     nothing.
   - [ ] Self-engagement, accounts younger than 7 days and non-opted-in creators score nothing.
   - [ ] Unlike or delete a post. The points are revoked (`rankingsDaily` total goes down).
   - [ ] Wait for the 02:30 IST tick (or the next hourly tick after it). Logs show `rankings_rollup_success` with the
     board counts. A city with fewer than 3 scored creators shows "Not enough creators yet". A creator counts
     once 10 different accounts responded in the window: any account 7 days old can respond, it need not be allowlisted.
   - [ ] Ties show as `=N`. Movement arrows appear on the second day.
   - [ ] Change city: the 24 h free correction works, then the 30-day cooldown message shows the date. Leave: the
     account disappears from boards right away.
   - [ ] App: kill and reopen offline. The board paints from the cache. Sign out and sign in as another account: no
     cached board from the first.
   - [ ] An 11th region change in one day (limit 10) shows the "Try again tomorrow" copy.
4. Watch for 3 days:
   - Firestore reads and writes in the billing report stay flat.
   - There are no `rankings_rollup` error logs.
   - The rollup run time stays under 20 s (one tick budget).

## 2. Prod rollout (`dzeroth-prod`). Founder go-ahead needed for each step.

1. Merge the M8 PR. Prod Terraform now has `FEATURE_RANKINGS*` (default off), so `plan` shows three new env vars with
   no behaviour change.
2. Deploy the indexes to prod: `firebase deploy --only firestore:indexes --project dzeroth-prod`.
3. Cost approval for the alert. Then set `enable_rankings_rollup_alert = true` in the prod monitoring module call,
   **in the same apply** that turns the flag on. While the flag is off the rollup never runs, so the alert would open.
4. Ramp: `allowlist` (staff) → `percent` 10 → 50 → `on`. Prod ceiling: on, percent up to 100. Hold each step for at
   least 2 rollups.

## District → city data rename (one-off, per environment)

The first tier used to be stored as "district" (`districtCode`, `districtName`, `scope: "district"`). New code writes
only the city names and reads both, so nothing breaks before the rename runs. **Old code cannot read the new names**, so
the order matters:

1. Deploy the new API and jobs to the environment. Check that no old revision still gets traffic. **From here on, do not
   roll back to a revision from before the rename** (see below).
2. Look first: `go run ./cmd/opsctl rankings migrate-city --project dzeroth-dev --dry-run` (from `backend/`).
3. Run it without `--dry-run`. Prod asks you to type the project name.
4. If it reports pending boards, run it again after the next nightly rollup (02:30 IST). It is safe to repeat.

The no-rollback point is step 1, not the migration: the new code writes the city names from its first write (a region
change, a scored event, the nightly rollup), and old code reads those documents as having no city. To back out after
step 1, turn the feature off (Rollback, below) and fix forward. Prod has no rankings data yet, so there the migration
should report zero. Once both environments report zero, `internal/rankings/city_names.go` can be deleted.

## Rollback

- **Fast:** set `feature_rankings = "off"` and apply. The RPCs return FeatureDisabled (the app shows a calm "not
  available" state). Scoring and the rollup stop. No data is lost.
- **Data:** every collection is `rankings*` and isolated. To reset a board, delete `rankingsSnapshots/*` and
  `rankingsMeta/rollup`. The next rollup rebuilds them from `rankingsDaily`.
- **Alert:** set `enable_rankings_rollup_alert = false` together with the flag-off apply.
