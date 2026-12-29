#!/usr/bin/env bash
set -euo pipefail
check=$(cd "$(dirname "$0")/../checks" && pwd)/check-retention.py
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
python3 - "$check" > "$tmp/fields" <<'PY'
import json, runpy, sys
policies = runpy.run_path(sys.argv[1])["expected_policies"]()
assert len(policies) == 33 and ("riskSignals", "expireAt") in policies
print(json.dumps([{
    "name": f"projects/demo/databases/(default)/collectionGroups/{group}/fields/{key}",
    "ttlConfig": {"state": "ACTIVE"}
} for group, key in sorted(policies)]))
PY
cat > "$tmp/bucket" <<'JSON'
{"name":"demo-media","iamConfiguration":{"publicAccessPrevention":"enforced","uniformBucketLevelAccess":{"enabled":true}},
 "lifecycle":{"rule":[{"action":{"type":"Delete"},"condition":{"daysSinceCustomTime":1}}]}}
JSON
check_files() {
  python3 "$check" demo "$tmp/fields" "$tmp/bucket"
}
check_files
reject() {
  cp "$tmp/$1" "$tmp/base"
  jq "$2" "$tmp/base" > "$tmp/$1"
  if check_files >/dev/null 2>&1; then echo "unexpected pass: $2"; exit 1; fi
  cp "$tmp/base" "$tmp/$1"
}
reject fields '.[1:]'
reject fields '.+[.[0]]'
reject fields '.[0].ttlConfig.state="CREATING"'
reject fields '.[0].name="projects/other/databases/(default)/collectionGroups/riskSignals/fields/expireAt"'
reject bucket '.name="other-media"'
reject bucket '.iamConfiguration.publicAccessPrevention="inherited"'
reject bucket '.softDeletePolicy.retentionDurationSeconds="604800"'
reject bucket '.lifecycle.rule[0].condition.daysSinceCustomTime=2'
reject bucket '.lifecycle.rule[0].condition.matchesPrefix=["profile/"]'
reject bucket '.lifecycle.rule=[]'
echo "Retention fixtures passed."
