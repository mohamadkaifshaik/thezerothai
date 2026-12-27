#!/usr/bin/env bash
# Usage: prod-rollback.sh arm <10|100> | disarm | recover
# The automatic rollback of promote-prod.yml. `arm` runs just before traffic moves and records the baseline (the revision that
# served before the canary, from prod-canary.sh's canary.json) in the marker file. `disarm` runs once the new traffic is verified.
# `recover` runs in an `if: always()` step: a marker still there means the run failed, was cancelled or timed out in between, and
# all traffic goes back to the baseline. The marker is a file because a cancelled step's shell cannot be relied on to clean up.
#
# `arm` checks the rollback floors (rollback-floors.sh), a flag that is on in the new revision included.
#   stage 10:  a refusal only warns. The baseline still serves 90%, so sending it the other 10% exposes nothing new.
#   stage 100: a refusal stops the promotion, unless ALLOW_NO_ROLLBACK=true. Then the marker says "none", and a failure is
#              reported for a fix forward instead of being rolled back.
# Env: PROJECT REGION SERVICE RUNNER_TEMP; arm also REVISION. Optional: PROMOTE_MARKER (default $RUNNER_TEMP/promote-unverified),
# CEILING, ROLLBACK_REPO, ALLOW_NO_ROLLBACK.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$here/lib.sh"
# shellcheck source=rollback-floors.sh
. "$here/rollback-floors.sh"
need_tool jq
: "${PROJECT:?}" "${REGION:?}" "${SERVICE:?}" "${RUNNER_TEMP:?}"
PROMOTE_MARKER=${PROMOTE_MARKER:-$RUNNER_TEMP/promote-unverified}
ceil=${CEILING:-$here/flag-ceiling.json}

rev_json() { gcloud run revisions describe "$2" --project="$PROJECT" --region="$REGION" --format=json | tr -d '\r' >"$1"; }

# usable <baseline>: the image is still in the registry and no rollback floor refuses it.
usable() {
  local image pkg found
  rev_json "$work/base.json" "$1" || { echo "FAIL: cannot read revision $1" >&2; return 1; }
  rev_json "$work/new.json" "$REVISION" || { echo "FAIL: cannot read revision $REVISION" >&2; return 1; }
  image=$(jqr '.spec.containers[0].image // empty' "$work/base.json") || return 1
  case $image in *@sha256:*) pkg=${image%@*} ;; *) echo "FAIL: the image of $1 is not pinned by digest" >&2; return 1 ;; esac
  gcloud artifacts docker images list "$pkg" --include-tags --format=json | tr -d '\r' >"$work/images.json" || { echo "FAIL: cannot list the images" >&2; return 1; }
  found=$(jqr --arg d "sha256:${image##*@sha256:}" --arg p "$pkg" '[.[] | select(.version == $d and .package == $p)] | length' "$work/images.json") || return 1
  [ "$found" -ge 1 ] || { echo "FAIL: the image of $1 is no longer in Artifact Registry" >&2; return 1; }
  check_rollback_floors "$work/base.json" "$work/images.json" "$ceil" prod "$work/new.json"
}

case "${1:-}" in
  arm)
    stage=${2:-}
    case $stage in 10 | 100) ;; *) echo "usage: $0 arm <10|100>" >&2; exit 2 ;; esac
    : "${REVISION:?}"
    baseline=$(jq -er '.baseline | select(type == "string" and length > 0)' "$RUNNER_TEMP/canary.json") \
      || { echo "FAIL: canary.json names no baseline revision" >&2; exit 1; }
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    if usable "$baseline"; then
      printf '%s\n' "$baseline" >"$PROMOTE_MARKER"
      echo "armed: a failure sends all traffic back to $baseline"
    elif [ "$stage" = 10 ]; then
      printf '%s\n' "$baseline" >"$PROMOTE_MARKER"
      echo "::warning title=No rollback at stage 100::$baseline cannot be restored once this release serves everyone (reason above). Stage 100 will stop unless it is started with allow_no_rollback."
    elif [ "${ALLOW_NO_ROLLBACK:-false}" = "true" ]; then
      printf 'none\n' >"$PROMOTE_MARKER"
      echo "::warning title=No automatic rollback::allow_no_rollback is set and $baseline cannot be restored (reason above). If this promotion fails, fix forward."
    else
      echo "::error title=No safe rollback::$baseline cannot be restored after this release (reason above). Turn the flag off for this release, or start stage 100 again with allow_no_rollback to accept that a failure needs a fix forward."
      exit 1
    fi
    ;;
  disarm)
    : >"$PROMOTE_MARKER"
    echo "verified: the automatic rollback is off"
    ;;
  recover)
    if [ ! -s "$PROMOTE_MARKER" ]; then
      echo "no unverified traffic shift; nothing to roll back"
      exit 0
    fi
    baseline=$(cat "$PROMOTE_MARKER")
    if [ "$baseline" = none ]; then
      echo "::error title=Not rolled back::the traffic shift was not verified and the previous release cannot be restored (allow_no_rollback). Check the service now and fix forward."
      exit 1
    fi
    echo "::warning title=Rolling back::the traffic shift was not verified; sending all traffic back to $baseline"
    # Idempotent, and always issued: a status read right after a failed update-traffic can be stale.
    gcloud run services update-traffic "$SERVICE" --project="$PROJECT" --region="$REGION" --to-revisions="$baseline=100" --quiet \
      || { echo "::error title=ROLLBACK FAILED::run by hand: gcloud run services update-traffic $SERVICE --project=$PROJECT --region=$REGION --to-revisions=$baseline=100"; exit 1; }
    serving=$(gcloud run services describe "$SERVICE" --project="$PROJECT" --region="$REGION" --format=json \
      | jqr '[.status.traffic[] | select((.percent // 0) > 0) | .revisionName] | unique | join(",")')
    [ "$serving" = "$baseline" ] || { echo "::error title=ROLLBACK FAILED::traffic is on '$serving', not on $baseline; check the service by hand"; exit 1; }
    : >"$PROMOTE_MARKER"
    echo "Rolled back: all traffic is on $baseline." | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
    ;;
  *) echo "usage: $0 arm <10|100> | disarm | recover" >&2; exit 2 ;;
esac
