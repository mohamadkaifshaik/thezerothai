#!/usr/bin/env bash
# Usage: changed-groups.sh < <changed paths, one per line>     (repo-relative; `git diff --name-only --no-renames`)
#        changed-groups.sh --all                               (every group on: not a pull request, or the diff failed)
# Prints which of ci.yml's job groups a change needs, as `name=true|false` lines for $GITHUB_OUTPUT:
#   go_checks  gofmt/vet/lint/buf/govulncheck/osv-scanner   backend, app (osv-scanner reads pubspec.lock)
#   go_unit    go unit shards + their coverage gate          backend, infra (Go tests read infra/terraform/modules/*)
#   int        test-int shards + their coverage gate         backend
#   flutter    flutter analyze + test shards                 app
#   promotion  promotion scripts (shellcheck, actionlint, fixture tests, flag registry, until-dates)
#                                                            backend (config.go), infra (flag registry, until-dates)
#   crypto     MLS core (Rust): the crypto job (in make-ci)  crypto, app/rust, app/lib/core/crypto, app/integration_test,
#                                                            app/web
#                                                            (testdata/mls and scripts/crypto are shared paths: everything runs)
#   crypto_web the required browser integration job  whenever crypto is on, and app/lib/core/vault,
#                                                            app/lib/features/keys (Dart only: no Rust job for them)
#   android    Android debug build on Linux (Rust via cargo-ndk)  crypto, app/rust, app/rust_builder, app/android,
#                                                            app/pubspec.yaml, app/pubspec.lock (not other app code; .github is shared: everything runs)
#   speech     the speech engine (Rust): the speech job      app/rust_asr, app/web/asr_worker.js and its test
#                                                            (scripts/asr is a shared path: everything runs)
#   e2ee_smoke the encrypted-messaging and accounts smokes (make e2ee-smoke)  the paths those tests run: the messaging,
#                                                            keys, moderation, graph, identity and wiring modules, pkg, cmd, go.mod/go.sum,
#                                                            backend/gen, and on the app side messages, keys, vault, crypto, storage,
#                                                            network, feature_flags, gen, the onboarding and account data layers,
#                                                            pubspec and app/test/e2e_emulator (its own
#                                                            script, scripts/e2ee-smoke.sh, and the Makefile are shared paths: everything runs).
#                                                            Checked on its own before the first-match kinds below, so it never changes them.
# Every path is classified by its first match; anything that is not clearly one of the kinds below, anything shared
# (proto, testdata, scripts, Makefile, .github, firebase, root files, loadtest, ...) turns every group on. Fail open:
# an empty list or an unreadable one is "everything", never "nothing". A path in the docs kind (docs/, .claude/,
# scratchpad/, README.md, releases/*.md) needs no job at all.
set -uo pipefail

groups="go_checks go_unit int flutter promotion crypto crypto_web android e2ee_smoke speech"

emit_all() {
	local g
	for g in $groups; do echo "$g=true"; done
}

if [ "${1:-}" = "--all" ]; then
	emit_all
	exit 0
fi

backend=0 app=0 infra=0 crypto=0 crypto_web=0 android=0 e2ee=0 speech=0 other=0 seen=0
while IFS= read -r p || [ -n "$p" ]; do
	p=${p%$'\r'}
	[ -n "$p" ] || continue
	seen=1
	# The e2ee smoke group is a second, independent classification: a path can be in it and in one of the kinds below.
	case "$p" in
	backend/internal/messaging/* | backend/internal/keys/* | backend/internal/moderation/* | backend/internal/graph/* | backend/internal/identity/* | backend/internal/apiserver/* | backend/pkg/* | backend/cmd/* | backend/gen/* | backend/go.mod | backend/go.sum) e2ee=1 ;;
	app/lib/features/messages/* | app/lib/features/keys/* | app/lib/features/graph/data/* | app/lib/features/moderation/data/* | app/lib/features/onboarding/data/* | app/lib/features/account/data/* | app/lib/core/vault/* | app/lib/core/crypto/* | app/lib/core/session/* | app/lib/core/storage/* | app/lib/core/network/* | app/lib/core/feature_flags/* | app/lib/gen/* | app/test/e2e_emulator/* | app/test/support/fakes/fake_crypto_engine.dart | app/pubspec.yaml | app/pubspec.lock) e2ee=1 ;;
	esac
	case "$p" in
	docs/* | .claude/* | scratchpad/* | README.md | releases/*.md) ;;
	backend/*) backend=1 ;;
	crypto/*) crypto=1 android=1 ;;
	app/rust/*) app=1 crypto=1 android=1 ;;
	app/rust_asr/*) app=1 android=1 speech=1 ;;
	app/web/asr_worker.js | app/test/web/asr_worker_test.mjs) app=1 speech=1 ;;
	app/integration_test/post_video_test.dart | app/integration_test/fixtures/feed-clip.mp4) app=1 android=1 crypto_web=1 ;;
	app/lib/core/crypto/*) app=1 crypto=1 android=1 ;;
	app/integration_test/* | app/web/*) app=1 crypto=1 ;;
	app/lib/features/media/* | app/lib/shared/media/*) app=1 android=1 crypto_web=1 ;;
	app/lib/core/vault/* | app/lib/core/session/* | app/lib/core/storage/* | app/lib/features/keys/* | app/lib/features/messages/* | app/lib/features/posts/* | app/lib/shared/widgets/post/* | app/test_driver/*) app=1 crypto_web=1 ;;
	app/pubspec.yaml | app/pubspec.lock) app=1 android=1 crypto_web=1 ;;
	app/rust_builder/* | app/android/*) app=1 android=1 ;;
	app/*) app=1 ;;
	infra/terraform/*) infra=1 ;;
	*) other=1 ;;
	esac
done

if [ "$seen" = 0 ] || [ "$other" = 1 ]; then
	emit_all
	exit 0
fi

flag() { [ "$1" = 1 ] && echo true || echo false; }
echo "go_checks=$(flag $((backend | app)))"
echo "go_unit=$(flag $((backend | infra)))"
echo "int=$(flag "$backend")"
echo "flutter=$(flag "$app")"
echo "promotion=$(flag $((backend | infra)))"
echo "crypto=$(flag "$crypto")"
echo "crypto_web=$(flag $((crypto | crypto_web)))"
echo "android=$(flag "$android")"
echo "e2ee_smoke=$(flag "$e2ee")"
echo "speech=$(flag "$speech")"
