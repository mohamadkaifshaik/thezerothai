#!/usr/bin/env bash
# Usage: check-ttl-before-flag.sh <infra/terraform directory>
# The dailyStats TTL (F2 Creator Studio insights) must exist before FEATURE_CREATOR_INSIGHTS leaves off, or every
# creator's stat docs are kept forever. Each env's terraform_data.creator_insights_ttl_guard enforces that, but only at
# plan time. This check is the same rule as a pure local file check, so CI catches a removed TTL entry or a removed
# guard on the pull request, before any plan runs. It reads files only: no terraform, no network, no credentials.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=../lib.sh
. "$here/../lib.sh"
[ $# -eq 1 ] || { echo "usage: $0 <infra/terraform directory>" >&2; exit 2; }
tf=$1
[ -d "$tf" ] || { echo "FAIL: cannot read $tf" >&2; exit 2; }
vars=$tf/modules/firestore/variables.tf
need_file "$vars"

# 1. The module's ttl_fields default has the daily_stats_expire_at entry: collection dailyStats, field expireAt.
entry=$(tr -d '\r' <"$vars" | awk '
  /^[[:space:]]*#/ { next }
  /daily_stats_expire_at[[:space:]]*=[[:space:]]*\{/ { inb = 1; next }
  inb && /\}/ { exit }
  inb { gsub(/[[:space:]]/, ""); print }')
if grep -qx 'collection="dailyStats"' <<<"$entry" && grep -qx 'field="expireAt"' <<<"$entry"; then
  note "ttl_fields has the dailyStats expireAt policy"
else
  fail "modules/firestore/variables.tf: ttl_fields.daily_stats_expire_at must be { collection = \"dailyStats\", field = \"expireAt\" }"
fi

# 2. No env passes its own ttl_fields to the module (that would replace the default and could drop the entry unseen).
for main in "$tf"/envs/*/main.tf; do
  env=$(basename "$(dirname "$main")")
  if tr -d '\r' <"$main" | grep -v '^[[:space:]]*#' | grep -Eq '^[[:space:]]*ttl_fields[[:space:]]*='; then
    fail "envs/$env/main.tf sets ttl_fields; keep the module default so the dailyStats TTL cannot be dropped"
  fi
  # 3. Each env keeps the plan-time guard, and the guard checks dailyStats.
  guard=$(tr -d '\r' <"$main" | awk '
    /resource[[:space:]]+"terraform_data"[[:space:]]+"creator_insights_ttl_guard"/ { inr = 1 }
    inr { print }
    inr && /^\}/ { exit }')
  if [ -z "$guard" ]; then
    fail "envs/$env/main.tf has no terraform_data.creator_insights_ttl_guard"
  elif ! grep -q 'contains(module.firestore.ttl_collections, "dailyStats")' <<<"$guard" || ! grep -q 'var.feature_creator_insights == "off"' <<<"$guard"; then
    fail "envs/$env/main.tf: creator_insights_ttl_guard must allow only off without the dailyStats TTL"
  else
    note "envs/$env keeps creator_insights_ttl_guard"
  fi
done
finish
