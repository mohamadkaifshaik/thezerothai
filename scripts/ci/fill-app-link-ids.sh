#!/usr/bin/env bash
# Usage: fill-app-link-ids.sh <web-out-dir>
# Writes the real app identities into the built web app's /.well-known files, so Android App Links and iOS Universal
# Links can verify. The checked-in files hold placeholders; this runs after `flutter build web` and before deploy.
#
#   APP_LINK_ANDROID_SHA256   comma-separated SHA-256 signing-certificate fingerprints (Play App Signing, and the
#                             upload key if wanted), each 32 colon-separated hex pairs: AB:CD:...
#   APP_LINK_APPLE_TEAM_ID    the 10-character Apple Developer Team ID
#   APP_LINK_IDS_REQUIRED     "true": fail when a value is missing; "android": fail when the Android one is (prod, until an
#                             iPhone build ships). Otherwise a missing value leaves its placeholder and prints a
#                             warning (the links then open the browser, not the app).
#
# A value that is set but malformed always fails, so a typo never ships.
set -euo pipefail

out=${1:-}
if [ -z "$out" ] || [ ! -d "$out/.well-known" ]; then
	echo "fill-app-link-ids: missing ${out:-<web-out-dir>}/.well-known (run flutter build web first)" >&2
	exit 1
fi
assetlinks=$out/.well-known/assetlinks.json
aasa=$out/.well-known/apple-app-site-association
for f in "$assetlinks" "$aasa"; do
	[ -f "$f" ] || { echo "fill-app-link-ids: missing $f" >&2; exit 1; }
done

android_placeholder=REPLACE_WITH_PLAY_APP_SIGNING_SHA256_FINGERPRINT
apple_placeholder=REPLACE_WITH_APPLE_TEAM_ID
required=${APP_LINK_IDS_REQUIRED:-false}
missing=0
case $required in true | false | android) ;; *) echo "fill-app-link-ids: APP_LINK_IDS_REQUIRED must be true, false or android" >&2; exit 1 ;; esac

# warn_missing <variable> <platform>
warn_missing() {
	if [ "$required" = true ] || [ "$required" = "$2" ]; then
		echo "fill-app-link-ids: $1 is not set (APP_LINK_IDS_REQUIRED=$required)" >&2
		missing=1
	else
		echo "::warning::fill-app-link-ids: $1 is not set; shared links will open the browser, not the app"
	fi
}

fps=${APP_LINK_ANDROID_SHA256:-}
if [ -n "$fps" ]; then
	json=""
	IFS=',' read -r -a list <<<"$fps"
	for fp in "${list[@]}"; do
		fp=$(printf '%s' "$fp" | tr -d '[:space:]' | tr '[:lower:]' '[:upper:]')
		if ! [[ "$fp" =~ ^([0-9A-F]{2}:){31}[0-9A-F]{2}$ ]]; then
			echo "fill-app-link-ids: APP_LINK_ANDROID_SHA256 holds a value that is not a SHA-256 fingerprint (AB:CD:... x32)" >&2
			exit 1
		fi
		json+="${json:+, }\"$fp\""
	done
	grep -q "\"$android_placeholder\"" "$assetlinks" || { echo "fill-app-link-ids: $assetlinks has no placeholder to fill" >&2; exit 1; }
	sed -i.bak "s|\"$android_placeholder\"|$json|" "$assetlinks" && rm -f "$assetlinks.bak"
	echo "fill-app-link-ids: assetlinks.json now lists ${#list[@]} fingerprint(s)"
else
	warn_missing APP_LINK_ANDROID_SHA256 android
fi

team=${APP_LINK_APPLE_TEAM_ID:-}
if [ -n "$team" ]; then
	if ! [[ "$team" =~ ^[A-Z0-9]{10}$ ]]; then
		echo "fill-app-link-ids: APP_LINK_APPLE_TEAM_ID is not a 10-character Apple Team ID" >&2
		exit 1
	fi
	grep -q "$apple_placeholder" "$aasa" || { echo "fill-app-link-ids: $aasa has no placeholder to fill" >&2; exit 1; }
	sed -i.bak "s|$apple_placeholder|$team|g" "$aasa" && rm -f "$aasa.bak"
	echo "fill-app-link-ids: apple-app-site-association now names team $team"
else
	warn_missing APP_LINK_APPLE_TEAM_ID ios
fi

exit "$missing"
