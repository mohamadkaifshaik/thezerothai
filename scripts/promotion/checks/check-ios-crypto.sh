#!/usr/bin/env bash
# Keys audit K-4: refuse an iOS release build while prod can require encryption and the app has no MLS engine on iOS.
# Usage: check-ios-crypto.sh <app/lib/core/crypto/crypto_engine_factory_io.dart> <flag-ceiling.json>
# An iOS build with no engine cannot open or send encrypted DMs; where E2EE_REQUIRED or E2EE_CLAIM can be on in prod,
# such a build would leave its users unable to message. The engine counts as present once the io factory names
# Platform.isIOS (today it returns NativeCryptoEngine only for Android). The ceiling is the most prod can be set to,
# so the gate holds until the prod ceiling for both flags is off or an iOS engine lands.
set -euo pipefail
factory=$1
ceil=$2
[ -f "$factory" ] || { echo "FAIL: no crypto engine factory at $factory" >&2; exit 1; }
if grep -q 'Platform\.isIOS' "$factory"; then
  echo "ok: the app has an MLS engine on iOS"
  exit 0
fi
blocking=""
for f in E2EE_REQUIRED E2EE_CLAIM; do
  m=$(jq -r --arg f "$f" '.envs.prod.flags[$f].mode // "missing"' "$ceil")
  case $m in
    off) ;;
    allowlist | percent | on) blocking="$blocking $f=$m" ;;
    *) echo "FAIL: cannot judge the prod ceiling for $f ('$m')" >&2; exit 1 ;;
  esac
done
if [ -n "$blocking" ]; then
  echo "FAIL: no iOS build while the app has no MLS engine on iOS and prod can require encryption (prod ceiling:$blocking). Ship the iOS engine, or set those prod ceilings to off (Keys audit K-4)." >&2
  exit 1
fi
echo "ok: prod cannot require encryption, so an iOS build without an engine can still message"
