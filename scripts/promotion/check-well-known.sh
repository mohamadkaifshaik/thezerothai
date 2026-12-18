#!/usr/bin/env bash
# check-well-known.sh — Fail-closed pre-promotion check for Universal Links (iOS)
# and App Links (Android). Exits non-zero if either .well-known file is missing,
# invalid JSON, or still contains REPLACE_WITH_ placeholders.
set -euo pipefail

ROOT_DIR="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
AASA="${ROOT_DIR}/app/web/.well-known/apple-app-site-association"
ASSETLINKS="${ROOT_DIR}/app/web/.well-known/assetlinks.json"

fail=0
for f in "${AASA}" "${ASSETLINKS}"; do
  if [[ ! -f "${f}" ]]; then
    echo "ERROR: missing required file: ${f}" >&2
    fail=1
    continue
  fi
  if command -v python3 >/dev/null 2>&1; then
    if ! python3 -m json.tool "${f}" >/dev/null 2>&1; then
      echo "ERROR: invalid JSON in ${f}" >&2
      fail=1
    fi
  elif command -v jq >/dev/null 2>&1; then
    if ! jq empty "${f}" >/dev/null 2>&1; then
      echo "ERROR: invalid JSON in ${f}" >&2
      fail=1
    fi
  fi
  if grep -q "REPLACE_WITH_" "${f}"; then
    echo "ERROR: unconfigured REPLACE_WITH_ placeholder found in ${f}" >&2
    fail=1
  fi
done

if [[ "${fail}" -ne 0 ]]; then
  echo "FAIL: .well-known deep-link verification files are not ready for production." >&2
  exit 1
fi

echo "OK: .well-known deep-link verification files are valid and configured."
