#!/usr/bin/env bash
# The rollback floors of flag-ceiling.json, shared by resolve-rollback.sh (dev) and prod-rollback.sh. Source it after lib.sh; do not
# run it.
#
# Rollback floors (M-1(b)): a flag with a floor in <flag-ceiling.json> may only be rolled back to an image built
# from the floor commit or later, unless the flag is `off` on the rollback target and the floor is not sticky. The revision pins only @sha256:, so the image's
# commit is its Artifact Registry tag: 40-hex (dev, the github.sha IMAGE_TAG) or vX.Y.Z-<40-hex> (prod, release-prod.yml). Everything unreadable or unproven REFUSES.
# ROLLBACK_REPO (default: the repo holding this script) is where `git merge-base --is-ancestor` runs; it needs full history.
# A floor may carry `"sticky": true` (E2EE Plan 6 Task 7.A, fact F15): it then applies whatever the flag's mode is on the
# target, `off` and unset included, because the flag's data outlives the flag (an encrypted conversation or a removed
# device mark already exists, and an older image would mishandle it even with the flag off). No `sticky`, or
# `"sticky": false`, is a plain floor. Any other value, or a floor entry that is not an object, REFUSES in every mode:
# a typo such as "true" must never turn a sticky floor into a plain one.
# Only a missing "rollback_floors" means "no floors": a string, array, number, false or null REFUSES (`// {}` would read
# false and null as {}). The keys are read by a plain assignment so a jq error exits here (set -e does not fire inside a
# `for ... in $(...)` word list), and mapfile keeps them free of word splitting and globbing. "_comment" holding a string
# is the one underscore key allowed; any other underscore key, or a non-string "_comment", would be a floor skipped silently.

# floor_flag_mode <revision.json> <FLAG> <ceiling> <env>: the flag's effective mode on a revision (unset: the code default).
floor_flag_mode() {
  local m
  m=$(jqr --arg f "FEATURE_$2" '[.spec.containers[0].env // [] | .[] | select(.name == $f)] | first | .value // empty' "$1") || return 1
  [ -n "$m" ] || m=$(jqr --arg e "$4" --arg f "$2" '.unset_default[$e][$f] // "off"' "$3") || return 1
  echo "$m"
}

# check_rollback_floors <target-revision.json> <images.json> <ceiling> <env> [<replaced-revision.json>]
# Returns 0 when the target may be rolled back to, else 1 with the reason on stderr. With <replaced-revision.json> (the revision
# the target would replace) a floor also applies when its flag is off on the target but not there: users of the newer
# revision have already written data an older image would mishandle.
# Every assignment is checked by hand: `set -e` does not apply inside a function called in a condition.
check_rollback_floors() {
  local rev=$1 images=$2 ceil=$3 env=$4 replaced=${5:-}
  local repo target image digest pkg floors_type bad_keys floor_keys flag sticky mode desc floor commits c
  local flags_with_floor=()
  repo=${ROLLBACK_REPO:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}
  target=$(jqr '.metadata.name // empty' "$rev") || return 1
  image=$(jqr '.spec.containers[0].image // empty' "$rev") || return 1
  digest=sha256:${image##*@sha256:}
  pkg=${image%@*}
  floors_type=$(jqr 'if has("rollback_floors") then (.rollback_floors | type) else "object" end' "$ceil") || return 1
  [ "$floors_type" = "object" ] || { echo "FAIL: rollback_floors must be an object (it is $floors_type); refusing" >&2; return 1; }
  bad_keys=$(jqr '[.rollback_floors // {} | to_entries[] | select((.key | startswith("_")) and (.key != "_comment" or (.value | type) != "string")) | .key] | join(" ")' "$ceil") || return 1
  [ -z "$bad_keys" ] || { echo "FAIL: rollback floor key(s) $bad_keys: an underscore key other than a string \"_comment\" is not allowed; refusing" >&2; return 1; }
  floor_keys=$(jqr '.rollback_floors // {} | keys[] | select(startswith("_") | not)' "$ceil") || return 1
  [ -z "$floor_keys" ] || mapfile -t flags_with_floor <<<"$floor_keys"
  for flag in "${flags_with_floor[@]}"; do
    sticky=$(jqr --arg f "$flag" '.rollback_floors[$f] | if type != "object" then "malformed" elif (has("sticky") | not) then "false" elif (.sticky | type) == "boolean" then (.sticky | tostring) else "malformed" end' "$ceil") || return 1
    case $sticky in
      true | false) ;;
      *) echo "FAIL: rollback floor for $flag is malformed (it must be an object, and \"sticky\", when present, the JSON boolean true or false); refusing" >&2; return 1 ;;
    esac
    mode=$(floor_flag_mode "$rev" "$flag" "$ceil" "$env") || return 1
    desc=$mode # only used in the refusal messages below
    if [ "$mode" = "off" ] && [ -n "$replaced" ]; then
      mode=$(floor_flag_mode "$replaced" "$flag" "$ceil" "$env") || return 1
      desc="off on the target, $mode on the revision it would replace"
    fi
    if [ "$sticky" = "true" ]; then
      [ "$mode" != "off" ] || echo "ok: $flag is off on '$target', but its rollback floor is sticky and applies in every mode" >&2
      desc="$mode, sticky floor"
    else
      [ "$mode" != "off" ] || { echo "ok: $flag is off on '$target'; its rollback floor is not enforced" >&2; continue; }
    fi
    floor=$(jqr --arg f "$flag" '.rollback_floors[$f].commit // empty' "$ceil") || return 1
    [[ $floor =~ ^[0-9a-f]{40}$ ]] || { echo "FAIL: rollback floor for $flag is not a 40-hex commit; refusing" >&2; return 1; }
    git -C "$repo" cat-file -e "$floor^{commit}" 2>/dev/null \
      || { echo "FAIL: rollback floor ${floor:0:8} for $flag is not in the checkout (shallow clone? the job needs full history); refusing" >&2; return 1; }
    commits=$(jqr --arg d "$digest" --arg p "$pkg" '[.[] | select(.version == $d and .package == $p) | .tags[]? | capture("^(v[0-9]+[.][0-9]+[.][0-9]+-)?(?<commit>[0-9a-f]{40})$") | .commit] | unique | .[]' "$images") || return 1
    [ -n "$commits" ] || { echo "FAIL: image of '$target' has no commit tag, so it cannot be shown to be at or after the $flag rollback floor ${floor:0:8}; refusing (flag is $desc)" >&2; return 1; }
    for c in $commits; do
      git -C "$repo" merge-base --is-ancestor "$floor" "$c" 2>/dev/null \
        || { echo "FAIL: image of '$target' (commit ${c:0:8}) is older than, or not provably after, the $flag rollback floor ${floor:0:8} (flag is $desc); roll forward with a fix instead" >&2; return 1; }
    done
  done
  return 0
}
