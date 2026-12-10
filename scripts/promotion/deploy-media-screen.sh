#!/usr/bin/env bash
# Deploy the API's image to the private media-screen service (it runs the same binary with the `media-screen` argument),
# so the sheet builder always matches the API that calls it. Terraform owns the service's shape; this changes only the image.
# Env: PROJECT, REGION, IMAGE (by digest), MEDIA_SCREEN_SERVICE (default media-screen).
# Skips with a notice when the service does not exist yet (Terraform not applied in this project). A failed deploy leaves
# the previous revision serving; the API then answers MEDIA_NOT_READY and the app retries, so nothing is rejected.
set -euo pipefail
: "${PROJECT:?}" "${REGION:?}" "${IMAGE:?}"
svc=${MEDIA_SCREEN_SERVICE:-media-screen}

if [[ ! $IMAGE =~ ^[^@[:space:]]+@sha256:[a-f0-9]{64}$ ]]; then
  echo "FAIL: IMAGE must reference an image by digest" >&2
  exit 1
fi

found=$(gcloud run services list --project="$PROJECT" --region="$REGION" \
  --filter="metadata.name=$svc" --format='value(metadata.name)')
if [ "$found" != "$svc" ]; then
  echo "::notice title=media-screen::service $svc does not exist in this project yet (apply Terraform); not deployed"
  exit 0
fi

gcloud run services update "$svc" --project="$PROJECT" --region="$REGION" --image="$IMAGE" --quiet
echo "ok: $svc now runs the API image"
