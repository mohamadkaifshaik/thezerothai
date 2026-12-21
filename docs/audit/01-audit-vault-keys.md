# Vault, device keys and crypto adapters

Phase 1 · Module 5 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

Vault startup resolves pending ends only on definitive restore and checks support at sign-in (`app/lib/core/vault/vault_session.dart:287-316`). Retry consults existing device state before reopening (`app/lib/core/vault/vault_session.dart:444-460`). The keyed mutex releases gates in finally at `app/lib/core/vault/keyed_mutex.dart:58-80`. The Web engine drains pending requests on failure at `app/lib/core/crypto/web_crypto_engine.dart:116-127` and the guard bounds execution at `app/lib/core/crypto/guarded_crypto_engine.dart:114-134`.

## 5.1 · P1 · Native initialization failure survives a visible retry

`app/lib/core/crypto/native_crypto_engine.dart:12-21` memoizes a Future, including its failure. Every later native call awaits that same future and maps the error to a load failure at `app/lib/core/crypto/native_crypto_engine.dart:46-51`. Resume clears the guard counter at `app/lib/core/crypto/guarded_crypto_engine.dart:50-54` without changing that cached result. A retry after transient initialization failure cannot recover in this process.

**Recommended change** — Represent permanent missing-library errors separately. Allow single-flight retry only where the native binding permits safe reinitialization. Otherwise show restart guidance instead of a retry loop.

## 5.2 · P1 · iOS has no MLS engine

`app/lib/core/crypto/crypto_engine_factory_io.dart:7-17` constructs only the Android engine. The unsupported branch means a user moving from Web or Android cannot assume the same encrypted device capabilities on iOS.

**Recommended change** — Keep capability checks ahead of enrollment. Explain the limitation before setup and expose existing recovery options. Require native adapter and storage parity tests before enabling iOS.

## Platform and experience checks

Kill a Web worker mid-call, resume Android after load failure and open the same chat on iOS. Verify unsupported, temporary unavailability and confirmed key loss stay visually distinct. A timeout alone must never prompt destructive recovery.

## Ownership and decomposition

Extract `app/lib/core/vault/vault_transition_queue.dart` from `app/lib/core/vault/vault_session.dart:623-636` and `app/lib/core/vault/vault_open_policy.dart` from `app/lib/core/vault/vault_session.dart:444-460`. Keep device mutation serialized and expose outcome explicitly because the queue reports caught exceptions then completes normally.

## Regression coverage

`app/test/core/crypto/guarded_crypto_engine_test.dart:306-326` exercises a deadline without engine health. Add a failing native loader followed by resume and two callers. Assert one load attempt per allowed generation, stable error messaging and no duplicate device registration.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
