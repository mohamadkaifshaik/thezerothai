#!/usr/bin/env bash
# Usage: deploy-media-screen.sh [deploy|rollback]
# Deploys the dedicated media-screen image (./cmd/media-screen) to the private media-screen Cloud Run service, BEFORE the API that
# may send it a newer request (a new media-screen must accept the request of the API that serves today).
# Terraform owns the service's shape; this changes only the image.
#   deploy    A new revision starts without traffic. It is Ready only after its startup probe, which answers once ffmpeg is
#             compiled, so a Ready revision can build a sheet. Then it takes the traffic; if that fails, the old one gets it back.
#   rollback  Sends the traffic back to the revision that served before the last `deploy` of this run. Does nothing when none did.
# There is no request smoke: only the API's service account may call the service.
# Env: PROJECT, REGION, IMAGE (by digest, deploy only), MEDIA_SCREEN_SERVICE (default media-screen), MEDIA_SCREEN_STATE (file that
# holds the previous revision between the two commands; default $RUNNER_TEMP/media-screen-previous), SERVING_TAG=true (dev: tag the image `serving`, which the
# registry cleanup keeps; prod's v* tags are kept anyway and its deployer cannot move tags).
# Skips with a notice when the service does not exist yet (Terraform not applied in this project). While no revision serves, the
# API answers MEDIA_NOT_READY and the app retries, so nothing is rejected.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$here/lib.sh"
need_tool jq
: "${PROJECT:?}" "${REGION:?}"
svc=${MEDIA_SCREEN_SERVICE:-media-screen}
state=${MEDIA_SCREEN_STATE:-${RUNNER_TEMP:+$RUNNER_TEMP/media-screen-previous}}

service() { gcloud run services describe "$svc" --project="$PROJECT" --region="$REGION" --format=json; }
revision() { gcloud run revisions describe "$1" --project="$PROJECT" --region="$REGION" --format=json; }
shift_traffic() { gcloud run services update-traffic "$svc" --project="$PROJECT" --region="$REGION" "$1" --quiet; }
serving_of() { jqr '[.status.traffic[]? | select((.percent // 0) == 100)] | first | .revisionName // empty'; }
digest_of() { jqr '.spec.containers[0].image // empty | split("@") | last'; }
restore() {
  shift_traffic "--to-revisions=$1=100" && [ "$(service | serving_of)" = "$1" ] \
    || { echo "::error::$svc could not be sent back to $1; check it by hand" >&2; return 1; }
  echo "$svc is back on $1"
}

case "${1:-deploy}" in
  rollback)
    if [ -z "$state" ] || [ ! -s "$state" ]; then
      echo "$svc was not changed in this run; nothing to roll back"
      exit 0
    fi
    restore "$(cat "$state")"
    : >"$state"
    exit 0
    ;;
  deploy) ;;
  *) echo "usage: $0 [deploy|rollback]" >&2; exit 2 ;;
esac

: "${IMAGE:?}"
if [[ ! $IMAGE =~ ^[^@[:space:]]+@sha256:[a-f0-9]{64}$ ]]; then
  echo "FAIL: IMAGE must reference an image by digest" >&2
  exit 1
fi
# ko prints <repo>:<tag>@<digest>; Cloud Run reports the image without the tag. Drop it here, and compare digests below: they name
# the image, however the rest is written. A colon before the last slash is a registry port.
digest=${IMAGE##*@}
repo=${IMAGE%@*}
case ${repo##*/} in *:*) repo=${repo%:*} ;; esac
IMAGE=$repo@$digest

found=$(gcloud run services list --project="$PROJECT" --region="$REGION" \
  --filter="metadata.name=$svc" --format='value(metadata.name)')
if [ "$found" != "$svc" ]; then
  echo "::notice title=media-screen::service $svc does not exist in this project yet (apply Terraform); not deployed"
  exit 0
fi

before=$(service)
prev=$(serving_of <<<"$before")
[ -n "$prev" ] || { echo "FAIL: no single revision of $svc serves all traffic; fix that by hand first" >&2; exit 1; }

# The same image may still need a deploy: Terraform changes the shape by making a newer revision.
if [ "$(jqr '.status.latestCreatedRevisionName // empty' <<<"$before")" = "$prev" ] && [ "$(revision "$prev" | digest_of)" = "$digest" ]; then
  echo "ok: $svc already serves this image ($prev)"
  exit 0
fi

gcloud run services update "$svc" --project="$PROJECT" --region="$REGION" --image="$IMAGE" --no-traffic --tag=candidate --quiet
cand=$(service | jqr '[.status.traffic[]? | select(.tag == "candidate")] | first | .revisionName // empty')
[ -n "$cand" ] && [ "$cand" != "$prev" ] || { echo "FAIL: no new revision of $svc after the deploy" >&2; exit 1; }
cand_json=$(revision "$cand")
[ "$(digest_of <<<"$cand_json")" = "$digest" ] || { echo "FAIL: $cand runs another image than the one asked for" >&2; exit 1; }
[ "$(jqr '[.status.conditions[]? | select(.type == "Ready")] | first | .status // empty' <<<"$cand_json")" = "True" ] \
  || { echo "FAIL: $cand is not Ready; $prev keeps serving" >&2; exit 1; }

# Recorded before the traffic moves, so an interrupted run can be rolled back.
if [ -n "$state" ]; then printf '%s\n' "$prev" >"$state"; fi
# --to-latest, not the revision's name: a pinned name would leave Terraform's next revision without traffic.
if ! shift_traffic --to-latest || [ "$(service | serving_of)" != "$cand" ]; then
  echo "FAIL: $svc did not move to $cand" >&2
  restore "$prev"
  if [ -n "$state" ]; then : >"$state"; fi
  exit 1
fi
if [ "${SERVING_TAG:-false}" = "true" ]; then
  gcloud artifacts docker tags add "$IMAGE" "$repo:serving" --quiet \
    || echo "::warning::could not tag the media-screen image 'serving'; the registry cleanup may delete it"
fi
echo "ok: $svc now serves $cand (before: $prev)"
