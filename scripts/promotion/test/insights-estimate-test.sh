#!/usr/bin/env bash
set -euo pipefail
filter=$(cd "$(dirname "$0")/../checks" && pwd)/reconcile-insights.jq
sample='{"staged_events":1,"confirmed_stats_writes":0,"database_writes":1200,"previous_days":[1000,1000,1000,1000,1000,1000,1000],"budget_batches":1}'
jq -ef "$filter" <<<"$sample" | jq -e '
  .estimate_minus_confirmed == 1000 and .database_change_from_mean == 200
  and .confirmed_at_or_above_budget == false' >/dev/null
jq '.staged_events=0 | .confirmed_stats_writes=1000' <<<"$sample" | jq -ef "$filter" |
  jq -e '.estimate_minus_confirmed == -1000 and .confirmed_at_or_above_budget' >/dev/null
for change in 'del(.confirmed_stats_writes)' '.confirmed_stats_writes=1300' '.previous_days=[]' '.staged_events=-1'; do
  if jq "$change" <<<"$sample" | jq -ef "$filter" >/dev/null 2>&1; then
    echo "unexpected pass for $change"
    exit 1
  fi
done
echo "Insights reconciliation fixtures passed."
