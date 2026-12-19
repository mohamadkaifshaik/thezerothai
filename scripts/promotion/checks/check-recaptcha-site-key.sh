#!/usr/bin/env bash
# Refuse a web build without a reCAPTCHA site key (auth audit P2-3). The app turns App Check off on the web when
# RECAPTCHA_SITE_KEY is empty (app/lib/app/app_config.dart, resolveAppCheckAttestation), and the production API enforces
# App Check, so such a build would fail every API call with APP_CHECK_REQUIRED. The key itself is public (it ships in
# the page); only its presence and shape are checked, and it is never printed.
set -euo pipefail
key=${RECAPTCHA_SITE_KEY:-}
if [[ ! $key =~ ^[A-Za-z0-9_-]{20,64}$ ]]; then
  echo "RECAPTCHA_SITE_KEY is missing or malformed: a web build without it ships with App Check off and the API refuses it." >&2
  exit 1
fi
