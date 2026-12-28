# crypto

Rust workspace for Dzeroth's end-to-end encryption core.

- `dzmls/`: the MLS (RFC 9420) engine. It wraps the official `openmls` crate behind pure functions over opaque,
  versioned state blobs (`DZS1`). It has one cipher suite, `MLS_128_MLKEM768X25519_AES128GCM_SHA256_Ed25519`, a hybrid of
  a classical and a post-quantum key exchange (see "The hybrid cipher suite"). Nothing
  else in the repo calls it directly: the app reaches it only through the web binding and the Android binding below,
  and the server never runs it (see "Where this fits in Dzeroth").
- `dzmls_web/`: the wasm-bindgen binding (one exported function per `dzmls` function), run by `app/web/mls_worker.js`.
- `../app/rust/` (`dzmls_flutter`): the flutter_rust_bridge binding for Android, its own Cargo workspace. See "Android".

## Where this fits in Dzeroth (architecture and use case)

Read this section first if you are an AI agent (or a new engineer) who has to change anything that touches
encryption. The rest of this file is the reference for each part; this section says what the parts are for and how a
direct message actually moves through them.

### The use case

Dzeroth (see the root `README.md`) is a text-first social app: a Go backend, a Flutter client (web, Android, iOS
deferred), protobuf contracts and Google Cloud. This crypto workspace exists for **one feature: end-to-end encrypted
messages**. Direct messages (DMs) are behind the server flag `e2ee_dm`; encrypted group chats build on them, behind
`groups`; photos, voice messages, files, videos, the message history for a new device and the message backup build on
both, each behind a flag of its own (all default off). With `e2ee_dm`, a 1:1 conversation becomes one MLS (RFC 9420) group whose members are the *encryption
devices* of both people. The server stores and routes ciphertext but can never read a message. Everything else in the app (posts, timeline, communities, lists, search) is not
encrypted by this code.

The threat model is "the server is the adversary": a device trusts only what it pinned in its own vault, and the
server is trusted for availability and ordering, not for content or membership. Several limits that follow from that
are listed under "Message pipeline" (stated limits R7, R17, L4, M6, M11 and others). Read them before you "fix" one.

### The hybrid cipher suite

The suite is `MLS_128_MLKEM768X25519_AES128GCM_SHA256_Ed25519` (0x0010, `draft-ietf-mls-pq-ciphersuites`). Keys are agreed
with X25519 **and** ML-KEM-768, so an attacker has to break both. The rest is what it was: AES-128-GCM, SHA-256, Ed25519.

- **What it protects:** the content of messages, against someone who records traffic or server data now and gets a quantum
  computer later.
- **What it does not protect:** who sent a message. Signatures (Ed25519) are classical, so someone who has a quantum
  computer *at the time* could forge one. Nor does it hide who talks to whom.
- **What to say in the product:** "protected against future quantum computers". Never "quantum-proof", "quantum-safe" or
  "fully post-quantum".
- **No negotiation, no fallback.** One constant (`CIPHERSUITE` in `dzmls/src/lib.rs`). A key package or Welcome in another
  suite is `bad_input`, and stored group state in another suite is `corrupt_state`, so neither a server nor a peer can talk a
  device down, and a chat from before the change cannot go on unprotected.
- **Client level 2.** A build with this suite reports `x-dz-client` level 2 (`kClientLevel`, `app/lib/core/app_build.dart`); one with
  the classical suite reports 1. The server cannot see which suite a build uses, so this is how it can tell them apart. Once the
  level 2 builds are out, the owner raises `CLIENT_FLOOR_WEB` and `CLIENT_FLOOR_ANDROID` to 2, which takes messaging away from
  older ones. iOS reports 0. Raise the level again with any later suite change.
- **Still a draft.** Before launch, check that the draft was approved with this number and key derivation unchanged and that
  the pinned OpenMLS matches it. If either changes later, every chat has to restart its encryption.
- **Bigger keys.** A key package is about 2.7 KB (it was 286 bytes) and a private one takes about 10 KiB of device state. The
  largest one-to-one chat, ten devices: a commit that adds nine is 24 KB, a key update 17 KB, a Welcome 25 KB, the group
  state at most 317 KiB. The limits are 65,536 bytes for a commit and for a Welcome (`MaxCommitBytes`, `MaxWelcomeBytes`,
  `MAX_WIRE_LEN`, `_requirePendingLimits` in the vault) and 1 MiB for one sealed value.
  `dzmls/tests/post_quantum.rs` holds these; all measurements are in
  [the before and after note](../docs/audits/messages-quantum-resistant-baseline-2026-12-28.md).
- **Group chats are capped at 20 people and 20 devices in total** (`MaxGroupMembers` and `MaxGroupDevices` in the backend,
  `kMaxGroupMembers` and `kMaxGroupDevices` in the app; `groups_large` adds nothing). A Welcome carries the whole tree, about
  2.6 KB per device. The largest, to a group whose members have all updated their keys, is 52 KB at 20 devices and 65.3 KB at
  25, of the 65.5 KB a device can process. `a_full_group_fits_the_wire_limits` holds it on the real engine. The app welcomes one
  device of each person first and then others while there is room, refuses what does not fit (`GroupCryptoFailure.groupFull`)
  before it claims a key package, and never sends a commit or Welcome over 64 KiB. The server refuses a device past the cap
  too (LIMIT_REACHED, `group_devices`). Larger groups need a design of their own: state stored compactly, and the tree
  sent apart from the Welcome.

### The parts and who owns what

```
 Flutter app (app/)                                    Go backend (backend/)                 Rust (crypto/, app/rust/)
 ------------------                                    --------------------                  -------------------------
 screens -> EncryptedMessaging (port)                  internal/keys      key directory      dzmls: MLS engine, pure
   features/messages/domain/e2ee/  (the pipeline)        RegisterKeyDevice, UploadKeyPackages,   functions over opaque
        |   engine calls       |  RPCs (Connect)          ClaimKeyPackages, GetKeyDevices ...    state blobs (DZS1)
        v                      v                       internal/messaging  conversations
   core/crypto: CryptoEngine ------------------------>    SendMessage (mls_init, ciphertext),   dzmls_web  -> wasm, run in
     web:     mls_worker.js + dzmls_web (wasm)            CommitConversation, ListWelcomes,      app/web/mls_worker.js
     Android: flutter_rust_bridge -> dzmls_flutter        ListConversationCommits,             dzmls_flutter (app/rust)
     iOS:     not built (UnsupportedError)                ListEpochMessages ...                  -> Android via FFI
   core/vault: encrypted local DB (the vault)          internal/moderation  report evidence
   features/keys: DeviceKeysService (device + packages)  checked against report_commitment
```

| Part | Where | Role | What it must never do |
|---|---|---|---|
| MLS engine | `crypto/dzmls` | Stateless pure functions: take blobs, return new blobs. One cipher suite. | Keep memory between calls; run on the server. |
| Bindings | `crypto/dzmls_web`, `app/rust` | One function per engine function, no logic. | Add logic, or share a workspace or lockfile with `crypto/` (they are separate). |
| `CryptoEngine` | `app/lib/core/crypto/` | The only Dart interface to the engine; `GuardedCryptoEngine` adds a deadline per call and replaces a dead web worker once per resume. | Be bypassed; log state, keys, plaintext or wire bytes. |
| Vault | `app/lib/core/vault/` | Encrypted durable local store: device identity, group states, decrypted history, outbox. Not a cache. | Open in memory; be wiped by anything but `VaultSession`. |
| Key service | `app/lib/features/keys/`, `backend/internal/keys` | Publishes this device and its key packages; lets a permitted sender look up and claim a peer's. | Parse a key package (the server stores opaque bytes). |
| Message pipeline | `app/lib/features/messages/domain/e2ee/` | Starts groups, joins from welcomes, applies commits, encrypts and decrypts, sends, keeps membership current. Screens reach it only through `EncryptedMessaging`. | Hold two conversation locks at once; reverse the lock order. |
| Messaging service | `backend/internal/messaging` | Stores ciphertext, commits and welcomes; enforces ordering by `(generation, epoch)`, participation and device ownership. | Parse MLS bytes or message content. |
| Moderation | `backend/internal/moderation` | Accepts a report of an encrypted message with the content the *reporter* discloses, and checks it against the sender's `report_commitment`. | Read message content any other way. |

Contracts live in `proto/dzeroth/keys/v1/keys.proto` and `proto/dzeroth/messaging/v1/messaging.proto`; their header
comments are the authoritative behaviour spec (errors, limits, flags, retention). Generated code is never edited.

### Life of an encrypted DM

1. **A device exists.** Once the flag is on and the vault is open, `DeviceKeysService.ensureReady()` creates a device
   (`create_device`: a device id plus an Ed25519 signature key), calls `RegisterKeyDevice`, and uploads batches of
   one-time key packages plus one last-resort package (`generate_key_packages`, `UploadKeyPackages`). At most 5 devices
   per user; a device not seen for 30 days is inactive, so the app re-registers about daily. With the flag `device_hold`,
   a new device of someone who already has one gets no new messages for 24 hours, or until another of their devices
   approves it (`approve_device`, `ApproveKeyDevice`).
2. **Alice starts a conversation with Bob.** She looks up Bob's devices (`GetKeyDevices`) and claims one key package per
   device (`ClaimKeyPackages`). The server answers `CANNOT_MESSAGE` for a block, an unknown or inactive user or a
   messaging refusal, with one identical error. Her client checks that each claimed package's credential and
   signature key match the directory entry and skips a device that does not match.
3. **The group is created.** `create_group` (epoch 0) then `commit_change` adds Bob's devices (and her own other
   devices) and yields a commit plus a Welcome per new device. The first encrypted `SendMessage` carries `mls_init`
   (that commit, the welcomes and the device ids they address) together with the first ciphertext, so the conversation
   starts at generation 1, epoch 1. It goes from plaintext to MLS once and never back (`ENCRYPTION_REQUIRED` on any
   later plaintext send). Until the server accepts it the group is provisional on Alice's device.
4. **The server decides the order.** A commit is stored only when built on the conversation's current
   `(generation, epoch)`; the first accepted one wins and moves it to `epoch + 1`, anything else is `STALE_EPOCH`. The
   client then confirms or discards its pending commit (`confirm_commit` / `discard_commit`), calls
   `ListConversationCommits`, applies what it missed and tries again.
5. **Bob joins.** His device fetches `ListWelcomes` (on sync and resume), takes the newest welcome for the conversation and calls
   `join_from_welcome`, then `AckWelcomes`. The group state goes into his vault, never anywhere else.
6. **Messages.** The sender stores the plain row in the vault outbox, encrypts with `encrypt` once every gate holds
   (group ready, no own commit pending, synced since start, epoch current, ...), and sends ciphertext, a 32-byte
   `report_commitment` and an idempotency key. The receiver reads `ListMessages` / `ListEpochMessages`, calls
   `process`, checks the commitment against the decrypted `MessageContent`, and stores the plaintext in its vault.
   Before applying the commit that ends an epoch it must have every message of that epoch (MLS deletes that epoch's keys).
7. **Membership changes.** Adding a device, removing a device (the user's own `RemoveKeyDevice`, which a removal
   queue then commits per conversation) and `self_update` are commits like step 3. A reset starts a new generation
   when a device cannot catch up; every device then shows "Encryption was reset".
8. **Reports.** To report an encrypted message the reporter sends the decrypted `MessageContent` with the report; the
   server compares its SHA-256 (with a domain prefix) with the sender's commitment, in constant time. This is the only
   place the server ever sees content, and only what the reporter chooses to disclose. The 32-byte report key is
   never stored.
9. **Retention.** The server blanks ciphertext and commitments 30 days after send (`ciphertext_removed`), and may
   delete commits and welcomes after 30 days. A device that misses them shows "Couldn't decrypt this message" for those
   messages or resets. The vault is the only durable copy of decrypted history and cannot be rebuilt from the server.

### What the server knows and does not know

It knows who talks to whom, when, how often, message sizes, the `(generation, epoch)` of every message and commit,
which devices a welcome addresses, and the report commitment. It does not know message content, key material or
group secrets. Push notifications are generic ("New message"); previews of an encrypted message have an empty
snippet. See the proto header for the full list.

### Rules an agent must keep (each is enforced or is a review item)

- **Serialize engine calls** per device state and per group state (see below, "Callers must serialize calls").
- **Lock order:** the conversation lock first, then `VaultSession.runWrite`; engine results never leave the
  `runWrite` body they were computed in.
- **Secrets never leave the vault and the engine:** no log, report, URL, route, cache row or `toString` may carry
  plaintext, ids, keys or wire bytes. `app/test/guards/vault_guard_test.dart` and `pipeline_guard_test.dart` scan the
  source for this; do not weaken a guard to make a change pass.
- **Only `VaultSession` wipes** a vault or deletes a key. A key loss is acted on only after two launches at least an hour apart.
- **Never regenerate a committed `testdata/mls/vectors-v*.json`**; state on users' devices must keep loading after any
  OpenMLS bump. `vectors-v1.json` is the classical suite and must keep being refused.
- **Dependency and flag changes are ask-first:** OpenMLS bumps, `deny.toml` ignores and the `e2ee_dm` /
  `e2ee_required` flags are the owner's decisions. Turning `e2ee_dm` off does not stop an already-encrypted
  conversation; the rollback lever is the server's global-off.
- **Two lockfiles:** `crypto/Cargo.lock` and `app/rust/Cargo.lock` are separate and both are checked by `cargo deny`;
  a dependency fix (a yanked crate, an advisory) must be applied to both.

### Where to look for what

| You want to change or understand | Start at |
|---|---|
| An MLS operation or error code | `crypto/dzmls/src/`, then the three bindings in lockstep (`dzmls_web`, `app/rust/src/api.rs`, `app/lib/core/crypto/crypto_engine.dart`) |
| Web or Android engine loading, deadlines | `app/lib/core/crypto/` (`web_crypto_engine.dart`, `native_crypto_engine.dart`, `guarded_crypto_engine.dart`), `app/web/mls_worker.js` |
| Local encrypted storage, schema, wipe rules | `app/lib/core/vault/`, "Local storage (the vault)" below |
| Device registration, key package upkeep | `app/lib/features/keys/domain/`, `backend/internal/keys`, `keys.proto` |
| Starting, joining, sending, receiving | `app/lib/features/messages/domain/e2ee/`, folders `group_starter/`, `conversation/` (`conversation_welcomes.dart`), `sender/` and `receiver/` |
| Device removal, membership upkeep | the same place, folder `membership/` (`removal_queue_runner*.dart`, `membership_upkeep*.dart`, `membership_rules.dart`) |
| Group chats: messages, repair, reset | `app/lib/features/messages/groups/domain/`, `backend/internal/messaging/groups_*.go`, [the group encryption runbook](../docs/runbooks/group-encryption.md) |
| Search in encrypted chats | `app/lib/features/messages/domain/e2ee/search/`, table `vault_search` |
| History for a new device, backup | `app/lib/features/messages/domain/history/`, `backend/internal/messaging/archives.go`, [history](../docs/audits/message-history-transfer.md) and [backup](../docs/audits/message-backup.md) notes |
| Message text in an Android notification | `app/lib/features/messages/domain/e2ee/push_preview.dart`, `app/lib/app/background_push.dart` |
| Server ordering, welcomes, retention | `backend/internal/messaging` (`mls.go`, `service_mls.go`, `repo_mls.go`), `messaging.proto` |
| Encrypted-message reports | `moderation.proto`, `backend/internal/moderation`, `mls.go` (`ReportCommitmentPrefix`) |
| App start-up, resume, sign-out wiring | `app/lib/app/bootstrap.dart`, `e2ee_wiring.dart`, `session_wiring.dart` |

### Not done yet

iOS has no binding (`createCryptoEngine()` throws `UnsupportedError`), so `scripts/promotion/checks/check-ios-crypto.sh`
stops an iOS release build while prod may require encryption. Encryption covers 1:1 direct messages and, behind the
server flag `groups`, group chats of up to 20 people and 20 devices (see "The hybrid cipher suite"; the 64 people of
[the earlier measurements](../docs/audits/messages-larger-groups-2026-12-22.md) were with the classical suite). The history
transfer (`history_transfer`) and the backup (`encrypted_backup`) need an outside security review before they are on for
people. Firefox and Safari are not run. See the "Not yet proven" and stated-limit lists below.

Operations (`dzmls`; the binding and the worker op use the camelCase name):

| Operation | What it does |
|---|---|
| `create_device`, `generate_key_packages` | A device and its signature key; one-time and last-resort key packages. |
| `prune_key_packages` | Lists the key packages whose private part the device holds, by the SHA-256 of their bytes, and deletes the ones named. |
| `create_group` | A group with this device as its only member, at epoch 0. |
| `commit_change` | A pending commit that adds and/or removes devices. |
| `self_update` | A pending commit that replaces this device's own leaf keys (new encryption key, same device id and signature key), nothing else. |
| `confirm_commit`, `discard_commit` | The server accepted (merge, epoch + 1) or refused (drop) the pending commit. |
| `join_from_welcome` | Joins from a Welcome. |
| `encrypt`, `process`, `wire_epoch` | Application messages and other members' commits. |
| `describe`, `security_code` | Read a group blob; the 60-digit code two users compare. |
| `approve_device` | Not MLS: signs, with this device's signature key, that another device of the same user may join (label `dzeroth/device-approval/v1`). |
| `seal`, `open`, `random_bytes` | Not MLS: AES-256-GCM for local storage, `nonce (12) \|\| ciphertext \|\| tag (16)` under a 32-byte key, aad not stored, plaintext at most 1 MiB; 1 to 64 bytes from the provider's CSPRNG. Input and authentication failures (key length, sizes, a value that does not open) are `bad_input`; a failure of the random source or of the cipher is `internal`. An RNG failure at the OS level (seeding) panics inside the provider, as for every other operation. |

```
cd crypto
cargo test -p dzmls --locked
cargo fmt --check && cargo clippy --workspace --all-targets --locked -- -D warnings
```

`inspect_key_package` reads a key package's device id and signature public key after the same validation
`commit_change` applies. A commit event carries the committer's device id and the added devices' signature keys.
`process` returns `own_leaf` (no state) when the wire message names this device's own leaf as its sender (its own
message or commit, with or without a pending commit); `duplicate` is only a consumed generation. **The own-leaf result
is unauthenticated:** OpenMLS decides it from the sender data alone, before decryption or signature checks, and every
member holds the sender-data secret, so any member can forge it and the server can replay this device's real
ciphertext. Callers decide what to believe. An own commit received after `confirm_commit` is one epoch behind and is
`wrong_epoch`, since the epoch is checked first. `self_update` renews the leaf's encryption key and path secrets only;
it is not compromise recovery (the signature key is unchanged).

**Callers must serialize calls.** The engine keeps no memory between calls. If two calls run on the same blob at
once, both succeed and one result is lost. Run calls that take or return a device state one at a time per device,
and calls on a group state one at a time per group.

The toolchain is pinned to Rust `1.100.0` in `rust-toolchain.toml`. On Windows, use the GNU host
(`rustup set default-host x86_64-pc-windows-gnu`) unless the MSVC build tools are installed.

## Build and check

From the repo root:

```
make crypto-test   # advisory review dates, rustfmt check, clippy here and in app/rust (-D warnings), host tests incl. the vectors replay, cargo deny (if installed)
make crypto-web    # wasm build + wasm-bindgen into app/web/mls/ (gitignored)
```

Pinned versions (bump each with the file named beside it, and re-run the checks):

| Tool | Version | Where it is pinned |
|---|---|---|
| Rust | 1.100.0 (stable, with `rustfmt` and `clippy`) | `rust-toolchain.toml` |
| Rust target for the web build | `wasm32-unknown-unknown` | `rustup target add wasm32-unknown-unknown` |
| wasm-bindgen CLI | 0.2.130, exactly the version of the `wasm-bindgen` crate | `=0.2.130` in `dzmls_web/Cargo.toml`, `WASM_BINDGEN_VERSION` in `../scripts/crypto/build-web.sh` (the script refuses another CLI) |
| wasm-opt (Binaryen) | 120, or none on a developer machine (a larger file and a warning; CI fails) | `WASM_OPT_VERSION` in `../scripts/crypto/build-web.sh` (the script refuses another version) and in `../.github/actions/setup-rust`. 108 (Ubuntu 24.04) writes a file that does not start ("the mls module failed to load"), and the wasm binding test does not notice, because it does not use that file |
| cargo-deny | 0.21.0 is what the checks were run with (`cargo install --locked cargo-deny`) | not enforced; the policy is `deny.toml` |
| OpenMLS | `openmls =0.10.0` and its siblings (see below) | `=` versions in `dzmls/Cargo.toml`, `Cargo.lock` committed |

`cargo deny check` (policy in `deny.toml`) fails on a known advisory, a licence outside the allow-list, a yanked crate or
any source but crates.io. A finding is fixed by a dependency change or goes to the owner; an ignore entry is added only on
the owner's decision, with a reason and a review date.

**Accepted findings.** `deny.toml` ignores one advisory, with the owner's decision and a review date. Once the date
has passed, `scripts/crypto/check-advisory-policy.py` fails (it runs in `make crypto-test` and in the weekly
`rust-policy.yml`).

- RUSTSEC-2026-0173 (`proc-macro-error2` is unmaintained; a build-time macro crate reached through `hpke-rs`, no fixed
  version). It is not in any shipped binary. Accepted 2026-11-18, review by 2027-02-16.

RUSTSEC-2026-0387 (`crypto-bigint`) and RUSTSEC-2026-0620 (`curve25519-dalek`) were on this list until OpenMLS 0.10.0, which
brought the fixed versions (0.7.12 and 5.1.0).

Do not extend the review date or add an entry without asking the owner again.

RUSTSEC-2026-0330 and RUSTSEC-2026-0331 (`libcrux-kem` 0.0.9) are fixed in the 0.0.12 the lockfiles hold now. The crate is
not in the build graph of the web or Android target; `check-advisory-policy.py` still fails if 0.0.9 ever enters one.

CI runs `make crypto-test`, cargo-deny included, when the Rust code changes, and `cargo deny` again every week for both
lockfiles. Its `osv-scanner` step reads only `backend/go.mod` and `app/pubspec.lock`. Adding
a scan of `Cargo.lock` to CI needs the owner's decision in `osv-scanner.toml`.

### Updating OpenMLS

1. Read the OpenMLS release notes and RustSec/GitHub advisories for the new version, and update the audit notes below.
2. Change the `=` pins in `dzmls/Cargo.toml` (`openmls`, `openmls_rust_crypto`, `openmls_basic_credential`, `openmls_traits` move
   together, and `aes-gcm` and `aes` follow the versions they lock)
   and run `cargo update -p openmls` (or the sibling crates) so `Cargo.lock` follows.
3. Run `make crypto-test` and `make crypto-web`, then the browser tests below. `cargo test -p dzmls` replays
   `testdata/mls/vectors-v*.json` (all but v1): state written by the old version must still load and every expected event
   must come out.
4. **Never regenerate a committed vectors file.** If the replay fails, the new version cannot read state that devices already
   hold: stop and ask. A deliberate format change adds the next `vectors-vN.json` (see "Test vectors").
5. Check the post-quantum suites in the release notes: their numbers and key derivation can still change with the draft, and
   0.9.x and 0.10.0 cannot read each other's groups for that reason.
6. Commit `Cargo.toml`, `Cargo.lock` and the README together; dependency bumps are ask-first in this repo.

## Browser tests

Both need Chrome and a ChromeDriver of the same major version (download it from Chrome for Testing). Set
`CHROMEDRIVER` to its path for the wasm test; start it yourself on a port for the Flutter test.

```
# The wasm binding, in headless Chrome (uses CHROMEDRIVER)
cd crypto && CHROMEDRIVER=/path/to/chromedriver cargo test -p dzmls_web --target wasm32-unknown-unknown

# The Dart WebCryptoEngine over the worker, in real Chrome. First: make crypto-web (builds app/web/mls/).
/path/to/chromedriver --port=4455 &        # stop it afterwards
cd app && flutter drive --driver=test_driver/integration_test.dart   --target=integration_test/crypto_engine_test.dart -d web-server --browser-name=chrome --driver-port=4455 --headless
# the same against a wasm (dart2wasm) build:
cd app && flutter drive --driver=test_driver/integration_test.dart   --target=integration_test/crypto_engine_test.dart -d web-server --browser-name=chrome --driver-port=4455 --headless --wasm
```

The vault and device-keys integration tests run the same way, one target at a time (`vault_database_test`,
`vault_cipher_test`, `vault_owner_test`, `vault_session_test`, `device_keys_test`; `crypto_engine_test` above is the
sixth), for example:

```
cd app && flutter drive --driver=test_driver/integration_test.dart --target=integration_test/vault_database_test.dart -d web-server --browser-name=chrome --driver-port=4455 --headless
```

and again with `--wasm`. CI runs those five files as JS and wasm in the job "crypto web vault", next to "crypto web
integration" (the engine, drift and video tests); both run when the crypto, vault or storage code changes, and both are
counted by `make ci`, so a red one blocks merging. Firefox and Safari are not run.

`flutter test integration_test -d chrome` is not supported on Flutter 3.50 ("Web devices are not supported for
integration tests yet"), hence `flutter drive`. The driver (run from `app/`) serves `../testdata/mls/vectors-v2.json`, the
one committed copy, on 127.0.0.1:8089 for the run, so the file is not an app asset and release builds do not ship it.

## Android

On Android, `createCryptoEngine()` returns `NativeCryptoEngine` (`app/lib/core/crypto/native_crypto_engine.dart`), which
calls `dzmls` through flutter_rust_bridge 2.13.0. Every other non-web platform, iOS included, still throws
`UnsupportedError` (iOS is deferred).

| Path | What it is |
|---|---|
| `app/rust/` | The `dzmls_flutter` crate: one function per `dzmls` function (`src/api.rs`), no logic. Its own workspace and `Cargo.lock` (seeded from `crypto/Cargo.lock`, so the shared crates are the same versions), `rust-toolchain.toml` pinned to 1.100.0, release profile `opt-level = "z"`, `lto`, `codegen-units = 1`, `strip`, **`panic = "unwind"`**. |
| `app/rust_builder/` | A hand-maintained, Android-only FFI plugin: `pubspec.yaml` declares only `android` (so iOS, macOS, Linux, Windows and web builds neither build nor bundle Rust), and `android/build.gradle` builds the library with `cargo ndk`. Do not re-run `flutter_rust_bridge_codegen integrate`: it would put the Cargokit glue back (`test/guards/rust_build_guard_test.dart` fails if it does). |
| `app/lib/core/crypto/frb_generated/`, `app/rust/src/frb_generated.rs` | Generated; never edit. Excluded from analysis. |
| `app/flutter_rust_bridge.yaml` | The codegen config. |

Regenerate after changing `app/rust/src/api.rs` (from `app/`, with `~/.cargo/bin` on PATH):

```
flutter_rust_bridge_codegen generate --no-web --no-build-runner --no-dart-fix --no-dart-format --no-auto-upgrade-dependency
dart format lib/core/crypto/frb_generated && (cd rust && cargo fmt)
```

Check the crate (from `app/rust`; the Android clippy needs `ANDROID_NDK_HOME` and `cargo-ndk`):

```
cargo fmt --check && cargo clippy --all-targets --locked -- -D warnings
cargo ndk -t arm64-v8a -t armeabi-v7a -t x86_64 clippy --locked -- -D warnings
cargo deny --config ../../crypto/deny.toml check
```

### How the Android build runs Rust

`app/rust_builder/android/build.gradle` registers `cargoNdkBuild<BuildType>` (debug, profile, release). Every task of
that module that merges or copies native libraries (`merge<BuildType>NativeLibs`, `merge<BuildType>JniLibFolders`,
`copy<BuildType>JniLibs…`) depends on it. It runs, in `app/rust`:

```
cargo ndk --platform <app minSdk, 24> -t <abi>... -o app/build/dzmls_flutter/rustJniLibs/<buildType> build --locked [--release]
```

- **Toolchain:** `cargo` is rustup's proxy run in `app/rust`, so the toolchain is the one `app/rust/rust-toolchain.toml`
  pins (1.100.0). `RUSTUP_AUTO_INSTALL=0` stops rustup from downloading it.
- **Profiles:** debug uses cargo's dev profile; profile and release use `--release`.
- **ABIs:** the ones Flutter passes as `-Ptarget-platform`, which is all three (`arm64-v8a`, `armeabi-v7a`, `x86_64`)
  for an app bundle and the device's ABI for `flutter run`. A plain Gradle build without the property builds all three.
- **Output:** a build directory (`app/build/…`, ignored) added as that build type's `jniLibs`, cleared before every
  run. Cargo's own cache is `app/rust/target` (ignored).
- **NDK and minSdk:** taken from the app module (`flutter.ndkVersion`, `flutter.minSdkVersion`), with
  `ANDROID_NDK_HOME` set to `<sdk>/ndk/<version>`.
- **16 KB pages:** cargo-ndk 4.1.2 passes `-Wl,-z,max-page-size=16384` itself only for NDK ≤ 27; NDK r28's linker
  uses 16 KB pages by default (the 64-bit libraries' LOAD segments are 0x4000-aligned).
- **Always runs:** the task runs on every build and relies on cargo's incremental build. Cargo already tracks every
  input exactly (both crates, `Cargo.lock`, toolchain, flags); a no-op takes about a second per ABI.
- **Finding the tools:** `cargo`, `cargo-ndk` and `rustc` are looked up on `PATH`, then in `$CARGO_HOME/bin`
  (default `~/.cargo/bin`, `%USERPROFILE%\.cargo\bin` on Windows). A Gradle daemon started without Rust on its PATH
  still finds them.
- **Installs nothing:** a missing NDK, `cargo`/`rustc`, `cargo-ndk`, toolchain or Rust target fails the build with a
  message naming the command to run. Nothing is installed during the build.

**What a developer machine or CI runner needs before any Android build (`flutter build apk|appbundle`, `flutter run`):**

- rustup with toolchain 1.100.0 and the three Android targets:
  `rustup toolchain install 1.100.0 --profile minimal --component rustfmt,clippy --target aarch64-linux-android,armv7-linux-androideabi,x86_64-linux-android`
- cargo-ndk: `cargo install --locked --version 4.1.2 cargo-ndk`.
- The Android NDK `28.2.13676358` (Flutter's `flutter.ndkVersion`), installed beforehand:
  `sdkmanager "ndk;28.2.13676358"`.
- At build time, network access to crates.io only (the crates in `app/rust/Cargo.lock`, `--locked`), besides what the
  Android Gradle build itself already fetches. No precompiled binaries. MSVC is not needed: on Windows the GNU host
  toolchain works.

### Panics, logging, loading

- A Rust panic unwinds (`panic = "unwind"` in `app/rust/Cargo.toml`; `crypto/Cargo.toml`'s `panic = "abort"` does not
  apply to another workspace). flutter_rust_bridge runs each call inside `catch_unwind` on its worker pool and
  completes the Dart future with a `PanicException`; `NativeCryptoEngine` turns that, and any other non-`MlsError`
  failure, into `MlsException(internal)` with a fixed message, so panic text never reaches the caller.
- `init_app` (run once at load) replaces the default panic hook with a silent one, so a panic prints nothing.
  flutter_rust_bridge's logging features (`log`, `user-utils` with `android_logger`) are off.
- If `libdzmls_flutter.so` cannot be loaded, every call fails with `MlsException(internal)`.

### Device test

The same `integration_test/crypto_engine_test.dart` runs on a phone. A device's `127.0.0.1` is the device itself, so map
the driver's port to the host first; the vectors are never bundled into the app.

```
adb -s <serial> reverse tcp:8089 tcp:8089
cd app && flutter drive --driver=test_driver/integration_test.dart --target=integration_test/crypto_engine_test.dart -d <serial>
adb -s <serial> reverse --remove tcp:8089
```

The test retries the vectors download for up to 30 seconds, because the app starts its tests before the driver opens
the port. If 8089 is taken on the host, pick another port `n` for all three: `adb reverse tcp:n tcp:n`, the
environment variable `MLS_VECTORS_PORT=n` for the driver and `--dart-define=MLS_VECTORS_PORT=n` for the app.

`bash scripts/ci/android-crypto-tests.sh <serial>` runs this file and the other encryption tests that need a real device (the Keystore
channel, the vault cipher, database and session, the device keys). `nightly.yml` runs it on an emulator, on a debug build.

Sizes of `libdzmls_flutter.so` in the release app bundle, stripped (2026-11-18 with the classical suite, 2026-12-28 with the
hybrid one, from CI's release bundle):

| ABI | Classical | Compressed | Hybrid |
|---|---|---|---|
| `arm64-v8a` | 1,705,816 B | 937,690 B | 1,890,512 B |
| `armeabi-v7a` | 1,297,384 B | 859,334 B | 1,371,720 B |
| `x86_64` | 2,039,488 B | 979,880 B | 2,235,544 B |

When the library was first added, the release `.aab` grew by 3,637,650 B (96,259,678 → 99,897,328). That is the three libraries, plus a second copy of
the `armeabi-v7a` one that the bundle keeps as debug-symbol metadata. The Dart code (`libapp.so`) is unchanged. A
device downloads only its own ABI. Two release builds from the same sources produced byte-identical libraries.

## Local storage (the vault)

The vault (`app/lib/core/vault/`) is an encrypted, durable local database holding one user's encryption state on one
device: the MLS device identity, group state, decrypted message history and the outbox. It is **not a cache**. It is
never trimmed and cannot be rebuilt from the server, so losing it loses history.

**Where the storage key lives.**
- Android: a random 32-byte data key, wrapped by a non-exportable AES-256-GCM key in the Android Keystore (StrongBox
  where the device has it, otherwise the TEE). Rows are sealed with the Rust core's `seal` / `open`. The data key
  crosses the Dart↔Rust bridge on every seal and open; those transient copies (the bridge's buffers on both sides)
  are not zeroized. Only the long-lived Dart copy (zeroed by `destroy`) and the AES key schedule inside the Rust
  core are.
- Web: a non-extractable WebCrypto AES-256-GCM `CryptoKey` kept in IndexedDB. Sealing is done by `crypto.subtle`; the
  key bytes never reach Dart or JavaScript.

**Sealing.** Every sensitive column is sealed with AES-256-GCM under a fresh random 96-bit nonce, with the table,
column and row key as associated data, so a value moved to another row or column does not open. Random nonces bound
one key to about 2^32 seals; a device writes far fewer rows than that over the life of a key.

**Rules a change must not break:**
- Only `VaultSession` wipes a vault or deletes a key. Nothing else calls the wipe or key-delete functions.
- Code outside `core/vault` reaches the vault through `VaultSession`, `SecureVault` (with its record types in
  `vault_records.dart`, which is public), `VaultStatus` and `KeyedMutex` only, with three exceptions:
  - At start-up `app/lib/app/bootstrap.dart` wires the production cipher, markers, opener and owner into the session
    (`openVaultCipher`, `deleteVaultKeyForAlias`, `DriftVaultMarkers`, `vaultMarkersPersistent`, `openVault`,
    `wipeVaultFileForAlias`, `createVaultOwner`).
  - `app/lib/app/background_push.dart` opens the vault **read only** (`openVaultReadOnly`, with a key that exists already)
    in the isolate that shows an Android notification, when the user asked for message text there.
  - `app/lib/features/notifications/data/message_preview_setting.dart` uses `vaultKeyAlias` only, to name the account
    without its uid.

  The guard allowlists the files that may be imported from outside `core/vault` (the five above for everyone; the wiring
  files only for these three), never a platform implementation file, and exempts only the two destructive tear-offs in
  `bootstrap.dart`.
- The vault never opens in memory, and on the web never on the per-tab ("unsafe") IndexedDB storage.
- A lost key (`keyLost`) is acted on only after it is seen on two separate launches at least one hour apart
  (`kVaultKeyLossConfirmAfter`). `unavailable` and `storageChanged` never wipe; every `unavailable` outcome of
  opening the vault, and every `storageChanged` launch, clears the streak.
- An explicit sign-out or account deletion wipes. A DIFFERENT user signing in on the device wipes the previous
  user's vault. A key loss confirmed as above wipes, and so does the explicit reset in Settings, Encrypted messages
  (`resetByUser`, called only by `reset_encryption_screen.dart`). A session that ends any other way (revoked token, auth
  stream error, start-up without a restored user) keeps the vault.

**Schema (now v6).** The vault has thirteen tables (`vaultTables`) and two version numbers. `kVaultSqlVersion` (6) is
SQLite's `user_version`. `kVaultSchemaVersion` (3) is stamped into `vault_meta` and names the **oldest** schema whose app
may still open the file: an app refuses a file stamped above its own (`unavailable`, nothing changed).

| Version | What it adds |
|---|---|
| 2 | the tables of conversations, members, sent digests and group states, described below |
| 3 | columns on `vault_messages`: hidden for me, last edit time, expiry, delivery state, delivered and seen times, a control kind; an index on the expiry |
| 4 | six more columns and four indexes on it: which message an edit or a delete is about, its sender device, whether it is waiting and until when, the slot of an edit (1 to 5), and the sealed content as first received |
| 5 | `vault_media`, the encrypted files of the messages in parts of at most 1 MiB (as the server has them; the key is in the sealed message), and `vault_media_sends`, the files on their way out. Triggers delete a file with the text of its message |
| 6 | `vault_search`: the text of some hundred messages of one conversation, sealed as one block, so a search opens a few blocks. Triggers delete a block when one of its messages changes or goes; the next search builds it again |

A version 3 app ignores what versions 4 to 6 add, so the stamp stays at 3 and the app can be rolled back. That app sets
`user_version` back to its own, so **the later steps run again after every rollback and each part of them must be safe to
repeat** (`_addColumn` checks `PRAGMA table_info`; the tables, indexes and triggers use `IF NOT EXISTS`). What a version 3
app leaves behind (an edit it did not link, the text of an edit whose message expired) is put right by `ControlRepair` at
every open.

The v2 tables hold the
conversations, their members, the sent-message log and the group state (`vault_group_states`); `vault_groups` is the v1
table and stays, with its rows, copied and never read again (a sealed table is never renamed or re-keyed). The outbox
gains a stable `local_id`. The migration has two parts. First, drift's `onUpgrade` (`from < 2`) adds the tables and
columns, each step guarded so a file where it stopped halfway completes. Second, `_migrateSealedV1` runs when the vault
is claimed, only while the stamp in `vault_meta` is below 2: it copies each v1 group into `vault_group_states`
(re-sealed), fills `mine` on old messages and `local_id` and the expected message id on outbox rows, in one transaction
that ends by writing the stamp. It never deletes a row. A failure rolls the whole step back and the next open starts it
again; a step that runs past the 30 s open timeout never half-applies: it is one transaction, so it either commits
whole or rolls back and restarts at the next open. A row that cannot be opened is left as it is and skipped; a cipher that cannot run fails the open.

**Close keeps the key.** `SecureVault.close()` closes its cipher (zeroes the Android data key, drops the web handle)
and deletes nothing. A closed vault is reopened with a new cipher. Only `wipe()` and `destroy()` delete the stored key.

**The open rule.** A user with no vault on this device and the flag `e2ee_dm` off or unknown causes no vault open, no
key generation, no key-directory call and no MLS call. The device's markers are still READ at sign-in (that is how
the session knows there is no vault), and another user's vault left on the device is still wiped at sign-in (a
different user signing in is an allowed cause). The vault opens when the flag is `on` or a known-vault marker
exists; it is created (`create: true`) only when the flag is `on`. At sign-in the flag is unknown until the first
answer, so a user with a marker opens with `create: false` (the cipher generates no key; the opener makes no schema,
stamp or sentinel), and a vault that already exists opens whatever the flag says. A flag answer never wipes: a key
loss that an `on` answer's open could confirm stays `keyLost` pending, and a later sign-in or launch confirms it. An
`on` answer opens or creates the vault, and with a vault open calls `DeviceKeysService.ensureReady()` (the ready hooks
are not run again). A block left by a `create: false` open that answered unavailable (whatever the cause: nothing
here to open, a timeout, a cipher or storage failure, a newer schema stamp), or by the sign-in marker read, with no
wipe owed, is cleared by the `on` answer; a block from an owed wipe, a lost key or a held lock is not. On Android a
`create: false` open of a missing file leaves a zero-byte sqlite file behind (sqlite creates it before the opener can
refuse; nothing is written into it and the open answers `unavailable`). On the web a `create: false` open creates no
vault storage and no key (the empty key store itself may be created before the open refuses).

What `app/test/guards/vault_guard_test.dart` enforces, each rule with a self-test: who wipes (the `wipeVault*`,
`deleteVaultKey*`, `.wipe` and `.destroy` names appear outside `core/vault` only in bootstrap's exact wiring); who may
end or reset the session (`onSessionEnded` only from `app/lib/app/session_wiring.dart`, the session's
`noteAccountDeleted` only from `bootstrap.dart`, `resetByUser` only from `reset_encryption_screen.dart`); the
background reader's read-only open; the
import boundary above; no in-memory database names and no message cap in vault code; no log or report of
secret-named values (in the vault and keys code, `app/lib/core/crypto/` without `frb_generated/`, and
`app/lib/features/messages/domain/e2ee/`; the names include `commit`, `welcome`, `pending`, `init`, `digest`,
`payload`, `reportKey`) and only pinned `toString`s (the vault and keys list plus `MlsPair`; `KeyPackageInfo`,
`DecodedContent`, `PendingCommit`, `MemberRecord`, `ConversationSync`, `ConversationRecord`, `SystemLineContent` and
`RemovalQueue*` define none); no `setUint64`, `getUint64`, `setInt64` or `getInt64` under `app/lib/` outside the
generated code (a web `int` is a double); the app stamp (3) and the thirteen tables; no app code assigns the vault's
`debug*` test hooks; and the four flag-off inertness tests by name (the fourth is the pipeline's). The rules for
the message pipeline are listed under "Message pipeline" below. The accepted
web storages (and the refusal of `inMemory` and `unsafeIndexedDb`) are pinned by `app/test/core/vault/open/vault_open_test.dart`.

**Durability on the web.** No vault transaction is durable at the instant `transaction()` returns (on IndexedDB,
drift's worker persists the file asynchronously after the commit). The browser test
(`app/integration_test/vault_database_test.dart`) proves only that the committed bytes reach IndexedDB, with no hot
rollback journal, within a few milliseconds and without closing the database. It does NOT prove durability across a
browser crash, an OS crash or a power loss.

When `drift` changes in `app/pubspec.lock`, rebuild the web worker with `make drift-worker` (a guard test fails
otherwise). The 2.35.0 worker lost writes made in transactions; see `app/web/DRIFT_WEB_SETUP.md`.

**Not yet proven:** iOS (no binding); Firefox and Safari; Safari storage eviction; StrongBox on a device that has it;
the Android 13+ branch of the key-loss classification; durability across an OS crash or power loss on the web (the
browser's default IndexedDB durability applies to the database file).

## Message pipeline

The pipeline (`app/lib/features/messages/domain/e2ee/`, Plan 5a) joins conversations, applies commits, decrypts,
sends and keeps membership up to date. Screens reach it only through the port `EncryptedMessaging`
(`pipeline/encrypted_messaging.dart`). This section is about one-to-one conversations; group chats have their own
pipeline in `app/lib/features/messages/groups/domain/`, with the same engine, vault and rules. The server is treated as the adversary: a device trusts what it pinned in its own vault.

**Lock order.** One rule for every part:

1. The conversation lock first (`ConversationLocks`, one `KeyedMutex` keyed by conversation id).
2. Then `VaultSession.runWrite` inside it. Never the reverse.
3. Inside one `runWrite` body: read the device state fresh, make the engine call, and write the result in ONE
   `vault.transaction`.

Never hold two conversation locks at once; a pass over many conversations takes them one at a time. RPCs run under
the conversation lock and outside `runWrite`. `KeyedMutex` is not re-entrant (a release build deadlocks), so code that
holds a conversation's lock calls only the `...Locked` variants for it. Nothing that opens its own `runWrite` or
transaction (`DailyLedger`, `DeviceKeysService`) is called from inside a `runWrite` body. The welcome list call takes
no lock; each welcome takes its own conversation's lock. `EncryptedSender.enqueue` takes no conversation lock, so a new
message never waits behind a send in flight.

**Engine results stay in their body.** An engine result is never carried out of the `runWrite` body it was computed
in: the device state is shared by every conversation, and a join rewrites it. No guard can check this; every PR's
review checklist does.

**The stages of an outgoing row.**

1. `plain`: the text is saved in the vault's outbox (sealed, not yet MLS-encrypted) under the caller's local id. The
   content bytes and the report key are fixed once, here.
2. The row is encrypted only when every gate holds: the pipeline is usable, the group is ready and not provisional, no
   own commit is pending, the conversation synced since the start (commits applied to the server's pair and one live
   pull done), no member is unattributed, the epoch need not advance, a reply is allowed, and the request is accepted.
   Otherwise it waits, and the port says why.
3. `encrypted`: the group state after `encrypt`, the row (ciphertext, a new idempotency key, its expected message id)
   and the sent digest are saved in one transaction. Every ciphertext gets a key made for it; the key a plain row was
   stored with is never sent.
4. `confirmStored`, then the send. An unknown outcome resends the identical request once, then the row waits and is
   resent byte for byte at the next trigger. A refusal fails the row and keeps its bytes.
5. Sent: one transaction stores the message (with the server's id) and deletes the row.

A stage-`encrypted` row goes back to `plain` only after a `STALE_EPOCH` whose catch-up moved this device's pair. Rows
are sent in order; a failed head row holds the ones behind it. The first message of a provisional group carries an
`init` and belongs to the group starter.

**What is kept where.**

- Vault tables: group states per generation and the pending commit record (`vault_group_states`); the after-pair and
  join marks (`vault_conversations`); the sync record (`ConversationSync`); pinned members (`vault_members`); sent
  digests of the current epoch (`vault_sent`); outgoing rows (`vault_outbox`); decrypted messages.
- Sealed vault settings (no schema change): the daily counters (`messages.e2ee.daily`), former pins, first-join
  baselines, the device key history (one setting per conversation, whose key holds the conversation id in clear),
  welcome clock-skew retries, the known conversations with their peer refs (`messages.e2ee.known`), the removal queue,
  "registered once", "removed elsewhere" and an unconfirmed key-package batch.
- The plaintext cache database keeps the server's rows as they came (an encrypted message's row carries its
  `encrypted` marker, not its text) and one pipeline record: the set of conversation ids ever seen encrypted, whose
  conversation rows are shown with the marker set and an empty snippet. No code writes decrypted text into it; the
  guards below check the `pb.Message` paths that could.
- Memory only: device lists and fetch times, budgets, "synced since start", and the removal and warning clocks. After a
  restart a clock starts again, so a removal or a warning comes later, never earlier.
- Decrypted text lives only in the vault and in memory. It never reaches the cache, a log, a URL, a route or a
  `toString`.

**The web barrier (Task 7): a stated limit.** R7 asks that, on the web, the stage-`encrypted` write is confirmed
through a second, independent connection before the network call. drift cannot do this (checked with 2.35.4; the app now
locks 2.36.0). Its worker protocol has
no read-only mode. A second worker for a `sharedIndexedDb` vault could only open it as `unsafeIndexedDb`. An
`opfsShared` file is held by an exclusive access handle. So `confirmStored` is a same-connection check of the row's
stage, and persistence before send is not proven on the web. Android has a durable commit when the transaction
returns. A later route (a read-only open in the repo's own drift worker) is possible and needs the owner's approval.

**Stated limits of R7 (own messages).** The core's own-leaf result is not authenticated. A server, alone or with the
peer, can make a device take a message for a lost send of its own. The device then sends nothing in that conversation
until a commit advances the epoch; it makes at most one self-update of its own per conversation per day. After that it
cannot send there until any commit or the next day. Accepted: the server can already drop every message.

**Stated limits of R17 (device removal).** Until each conversation has committed the removal, a removed device may
still receive and send messages there. With more than about 400 conversations the removal queue takes more than a day
(500 commit calls per user per day, shared by all own devices). In a blocked conversation or an unaccepted request the
removed device stays a member. "Removed elsewhere" rests on the server's answer (two consecutive successful answers
that miss this device): a lying server can make a device stop. Nothing is deleted until the user chooses.

**Limits the security read accepted for the pilot.**

- L4: a message from an unattributed member is drawn on the peer's side while the unknown-device notice shows.
- L7: an own device is removed on one list answer.
- M6: the server's `cleared_at` and message states are not authenticated, so they can remove local copies.
- M11: a ghost device that the server keeps listing and refuses to remove stays a member.
- N7 (owner approved 2026-11-20): the boundary of M12 and the earlier plaintext rows carry times the server chose. So
  a backdated plaintext message in a conversation known as encrypted can be cached and drawn above the separator,
  labelled "not end-to-end encrypted".
- R4 (owner approved 2026-11-20): a vault that stays `unavailable` blocks every send on this device, plaintext
  included, for as long as it stays so. The only exit is then sign-out, which deletes the encrypted messages on this
  device. 5b names it after 24 hours.
- A recipient with no cached row and no stored ref of the same id kind is not caught by R1's check. The server's
  ENCRYPTION_REQUIRED is the only backstop.
- `opening` has no deadline on Android, because the Keystore cipher open is unbounded.

**Stated limits and records from Task 13 (#1103).**

- Every signed-in Android or web user now gets one unblock and one known-marker read per resume, throttled.
- Turning `e2ee_dm` off does not stop the pipeline on a device that already has a vault. The rollback lever is the
  server's global-off (runbook).
- A web vault in `keyLost` or `heldElsewhere` still gets one automatic retry per minute.
- A delete that lands between a resume's rebuild decision and the rebuild can be resent, but only after a restart. The
  window is milliseconds wide.
- A device clock moved back can make a later start's row look older than the delete. That row is then discarded but
  stays visible as failed.
- A device stuck in `failed(retryable: false)` receives nothing until it is set up again.

**Key packages under a hostile server (Task 14 audit M1, code M-3).** With `key_prune` off (or below
256 KiB, `kKeyPruneFrom`) nothing deletes the private part of a package that was claimed and never joined with. A server that keeps answering "too few packages" or "no last-resort package" makes a
device publish about 4 batches per IST day: about 84 packages, at most 108 (each `!hasLastResort` answer can add one
counted package even at the cap, about 24 a day). The daily cap is never reset by a clock moved back; a clock set
back a day keeps the forward day's count (fail closed, like `DailyLedger`).

The other way round, other accounts can use a device's one-time packages up without ever joining with them. An account may
claim one person's packages 5 times a day (`KEYS_CLAIMS_PER_TARGET_PER_DAY`), so four accounts can drain a full pool in a
day. The device tops it up again, but the private part of every claimed package stays in its state, about 10 KiB each, until
the prune deletes it after 45 days. Past the 720 KiB soft limit the device makes no more one-time packages. **That does not
recover the next day:** until the prune has made room (never, with `key_prune` off), new chats use the last-resort package,
which any number of senders share, so the first messages of those chats lose the protection of a key used once. From a full pool one
account gets there in about 10 days, four in about 3. The daily cap slows this down; it does not close it. The full fix is
to store the private packages compactly (as JSON they take almost four times their size), which is for a later change.

**Pruning (flag `key_prune`).** A device whose state is 256 KiB or more asks `ListMyKeyPackages` once a week (daily past
the 720 KiB soft limit) which of its packages the directory still holds. The private part of one that has not been listed
for 45 days, by the server's clock **and** by the device's own, is deleted, the last-resort one included once it was
replaced. The wait counts from when the package was first missed, not from its age: an old package can be claimed today,
and its Welcome waits on the server for 30 days. A server that lies about the list can make a device delete packages it
still hands out, 45 days later; a Welcome made with one then does not open, which is what the server could cause anyway
by dropping it. One private package takes about 10 KiB, so a full pool of 20 is about 212 KiB.

**Other accepted limits.**

- Task 11 follow-up: removed device ids are remembered 30 days on the client and 90 days on the server. A device that
  comes back under a new id is stopped only by the session cut. While the removal queue cannot be read, each pass
  makes one extra `ListMyKeyDevices` call.
- Task 11 L5: the 30-day limits are measured with the device clock.
- Task 9 L4: the `GetKeyDevices` answer is trusted to list every registered device (the K5 limit; closing it needs a
  contract field).
- Task 8 gate 11: "sent" and a readable empty device list are the server's word, and the report commitment is shared
  (Task 8 audit L10).
- Pre-flag L-a: the init-discard margin lives in memory only. After a restart, a discard of a row an earlier run sent
  is held until one margin after the new run began (pre-flag fix 2), not one margin after that call's start.

**What the guards check** (`app/test/guards/vault_guard_test.dart` and `app/test/guards/pipeline_guard_test.dart`;
every rule has a planted-violation self-test, except the meta-test that checks the flag-off inertness tests still
exist. Each rule covers a directory (the pipeline's, or all hand-written `lib/`), so a new file is checked without a
list change. These are text scans of the source, so they cover the spellings below, not every way Dart can write
them):

- No print, log or report names a secret: the names also include `text`, `sharedPostId`, `conversationId`,
  `messageId`, `deviceId`, `peerUserId`, `signatureKey` and `keyPackage`, in the vault, keys, crypto and pipeline
  code, the encrypted presentation, message search and `lib/app/e2ee_wiring.dart`. Sinks: the error reporters
  (`_report...`, `report...Error`, the injected `onUnexpectedError`), `dart:developer`'s `log`, any logger
  (`package:logging`, `package:logger`, `Logger.root`, a local `Logger`), `FlutterError.reportError` and
  Crashlytics.
- Errors and reports carry fixed names only: the error callback receives only `E2eePipelineError`, also when it is
  called on a receiver; the step names forwarded into it, and the callback's one alias, are pinned. Each report
  helper's argument is checked against the helper's declared parameter in that position: a step literal for a
  `String`, the caught error's name for an `Object`, the stack's name for a `StackTrace`.
- Error constructors in the pipeline (`...Error(` / `...Exception(`, bare ones included) take only fixed arguments:
  a string literal with no `$` and no `+`, an expression ending in `.length`, a number, `null`, `true`, `false`, or a
  value of an enum declared in `lib/` (another type's static field is refused). A `throw`, `completeError`,
  `addError` or `Future.error` must start with a constructor call whose arguments follow the same rule (or be
  `rethrow`); the stack passed after it must be a stack name. Allowed by name, each with a reason in the guard: the
  coordinator's step name, two codec texts that interpolate constants, the reset refusal's typed cause, the commit
  limit's name, the reset's rethrow of its own typed refusal, and the receive walk's field-less pending signal.
- Every `toString` in the vault layer and the pipeline is pinned, with or without a return type (`E2eePipelineError`,
  `ConversationCryptoState`, `ReceiveOutcome`, `BudgetPaused`, ...). The pipeline's content types, every type of the
  port file and every `ThreadEntry` subtype define none, hand-written or generated by freezed. Every freezed class
  under `lib/features/messages` opts out of the generated `toString` (`@unfreezed` included); `MessageSearchState`
  (which printed the typed search query) is pinned. `SearchQuery.toString` prints the kind and the issue only. No
  record typedef in the pipeline has a field named like content, an id or a key (a record prints every field).
- R14: no pipeline file imports `messaging_store.dart`, `message_outbox.dart`, `core/storage/`, drift, `dart:io`,
  `dart:html`, `dart:js*`, `package:web`, `universal_html`, `shared_preferences`, `path_provider`, secure storage,
  hive, sqflite, sqlite3, `package:http`, dio, `api_client.dart` or a generated Connect client. Pipeline code uses
  only the allowed `MessagingRepository` members, on any receiver, chained or aliased (`=`, a `=>` getter, `!`,
  `as`, `??`); the two names it shares with the vault are allowed only in their vault shapes (`vault.outbox(`,
  `tx.deleteConversation(`). So `sendMessage`, `refreshThread`, `pollThread` and `cachedThread` cannot be reached
  under the names the guard reads.
- No `Uuid` in the pipeline. In all of hand-written `lib/`, only the commit runner, membership rules, membership
  upkeep and the removal queue runner (and their part files), plus the two engine forwarders, pass
  `removeDeviceIds:`. The removal entry points (`change`, `changeLocked`) are pinned, and so is every public pipeline
  function that reaches them (directly or through a private function of its library). No file outside the pipeline
  imports a door library, and no file anywhere exports one.
- No `BlocObserver` in the app. No `pb.Message` is built except the id-only one that opens an encrypted search hit;
  outside the pinned data layer, no file importing `messaging.pb` writes `text` or a snippet into a message, rebuilds
  one or decodes one. Under `lib/features/messages`, whatever a file imports, a `snippet` or `lastMessage` write is
  pinned by file (the data layer's encrypted marker and cache merge).

## Key package and leaf lifetime

Every key package (one-time and last-resort) and a group creator's leaf carry a lifetime of five years
(`LIFETIME_SECONDS` = 157,680,000 s in `dzmls/src/lib.rs`). OpenMLS sets `not_before` one hour before creation and
`not_after` five years after it. OpenMLS checks the lifetime against the device clock when a key package is added to a
group, and when a device joins from a Welcome, for every leaf that still carries its key package lifetime. Add-only
commits do not refresh leaves, so a leaf keeps its key package lifetime until it commits with an update path (a
removal does, and so does `self_update`). OpenMLS 0.10.0 enforces no maximum range (`Lifetime::has_acceptable_range`
has no caller).

`self_update` builds a commit with only an update path (OpenMLS `commit_builder()` with `force_self_update(true)`,
no proposals, the device's existing signer). The device's new leaf is commit-sourced (`LeafNodeSource::Commit`), so
it carries no lifetime and no longer expires; the update path also renews the device's path secrets. The device id and the signature key stay the same, so this
is not recovery after a compromise: the remedy for a compromised device is removing it. Like `commit_change`, the
commit is pending until `confirm_commit` or `discard_commit`.

Consequences:

- A key package, including the last-resort one, cannot be used after five years; republish before then.
- A device whose clock is more than one hour behind the clock of the device that made a key package (or created the
  group) refuses it as "not valid yet", so joins and adds fail between devices whose clocks are that far apart.
- A conversation whose members never commit with an update path stops accepting joins five years after its oldest
  leaf was made. `self_update` prevents that: a device renews its leaf when it is 30 days old, when a 1:1 conversation
  is opened (`MembershipUpkeep.selfUpdateIfDue`) and when a group is opened or sent to (`GroupCrypto.selfUpdateIfDue`).
  There is no timer, so a conversation nobody opens is not renewed.

## Test vectors (frozen)

`../testdata/mls/vectors-v2.json` records one scripted run in the hybrid suite (device states, group states, wire messages,
expected events, two security codes). Web and Android replay it to prove every platform reads the same bytes, and
`cargo test -p dzmls` replays every `testdata/mls/vectors-v*.json` except v1.

`vectors-v1.json` is the same script in the classical suite the engine no longer speaks. `the_classical_vectors_are_refused`
uses it as the proof that there is no downgrade: its Welcomes are `bad_input` and its group states `corrupt_state`.

**A vectors file is frozen once committed.** The key packages of `vectors-v2.json` expire on 2031-12-27 06:53:42 UTC (their
`not_after`; the creator's leaf was made in the same run). After that date its join and add steps no longer validate
and the replay fails; that is expected, and the fix is a new vectors file, not a regenerated one. State blobs live on users'
devices across OpenMLS upgrades, so this file is the guard that a newer build still reads state written by an older one. A
format or library change adds the next file beside it, here v3:
`cargo run -p dzmls --features vectors --bin dzmls_vectors -- ../testdata/mls/vectors-v3.json`. The keys are random, so every
generator run writes a different file.

## OpenMLS version and audit (settled 2026-11-18, versions updated 2026-12-28)

**Pinned here:** `openmls =0.10.0`, `openmls_rust_crypto =0.7.0`, `openmls_basic_credential =0.7.0`, `openmls_traits =0.7.0`.
`Cargo.lock` is committed. It resolves `openmls_memory_storage 0.7.0`, `hpke-rs 0.8.3`, `hpke-rs-rust-crypto 0.8.1` and
`tls_codec 0.5.0`.

What changed for this crate from 0.9.2: a leaf's capabilities must list the basic credential, and a commit that
reinitializes the group now suspends it, so `process` refuses one (`bad_input`).

### The SRLabs audit

- Source: the OpenMLS blog post "OpenMLS security audit" (2026-05-27,
  https://blog.openmls.tech/posts/2026-05-27-independent-audit/). It links the full report at
  https://blog.openmls.tech/SRL-OpenMLS_security_assurance_assessment.pdf. The report is "OpenMLS Security
  Assurance Assessment", v1.2, 11 March 2026, by SRLabs, funded by the Sovereign Tech Agency. We downloaded and read
  it.
- **What was audited:** the report names a commit, not release versions. It covers the `openmls`, `traits` and
  `basic_credential` crates of github.com/openmls/openmls "up to commit a3402f2 from 22nd of October 2025" (section
  4). That is before `openmls` 0.8.0 (2026-02-04) and 0.9.0 (2026-08-25).
- **What was out of scope:** the report says "The crypto and storage providers ... were not in scope". So
  **`openmls_rust_crypto` was not audited**, and neither was `openmls_memory_storage`, the storage our state blobs
  are built from. They only appear in a differential fuzzer, with no effort made on coverage.
- **Findings:** 8 in total: 1 high, 3 medium, 2 low and 2 informational. All are mitigated except S1-3 (desync
  between group state and storage provider, Low, "Acknowledged") and S0-1 (unbounded allocations, Info, "Risk
  Accepted").
- **Versions with the fixes:** the blog post says verbatim: "All issues were remediated for OpenMLS versions 8.1
  and 7.3 with the exception of one 'Low' rated issue the fix for which is still in the works." It does not spell
  out the crate versions. The S3-7 high finding (MAC compare accepts truncated tags) appears to be advisory
  GHSA-8x3w-qj7j-gqhf, patched in 0.7.2. The advisory describes the same missing length check but does not name the
  audit. We checked the `openmls 0.10.0` source we build against: `equal_ct` in
  `src/ciphersuite/mod.rs` refuses unequal lengths before comparing.
- **Is 0.10.0 in the audited line?** No release was audited as such. 0.10.0 comes from the same repository after
  the audited commit, and after the fix releases. Nothing we found says 0.10.0 is outside that line or drops the
  fixes.

- **The post-quantum suites were not audited.** They came after the audited commit, and crypto providers were never in the
  audit's scope. The key exchange comes from RustCrypto's `ml-kem` 0.3.8 and `x-wing` 0.1.1, whose authors state they have
  never been independently audited. (The formally verified libcrux is another provider, which this app does not use; only its
  SHA-3 crate is in the build, through `hpke-rs`.) A cryptography review of `dzmls`, the pipeline and these crates is a
  launch gate.

### How the audit notes apply to this crate

- **S1-3 (non-atomic state against storage):** the engine is unaffected. Each call loads the blobs into a fresh
  in-memory storage. It returns new blobs only when the whole operation succeeds. On an error the caller keeps its
  previous blobs.
- **S0-1 (unbounded allocations):** the engine refuses wire input (key packages, Welcomes, messages) over 65536 bytes,
  plaintext over 4096 bytes and batches over 100 key packages or removals before anything reaches OpenMLS.

### Security advisories checked

These are the advisories from github.com/openmls/openmls/security/advisories and the RustSec database. All of them
are fixed in the versions pinned here.

| Advisory | Severity | Affected | Fixed in |
|---|---|---|---|
| GHSA-94v4-rg25-x625: removed leaves reappear after an external commit truncates the tree | medium | 0.9.0–0.9.1 (and < 0.8.3) | 0.9.2 / 0.8.3 |
| GHSA-p276-g3f3-wwgh: rejected private messages advance the sender ratchet | low | 0.9.0–0.9.1 (and < 0.8.3) | 0.9.2 / 0.8.3 |
| GHSA-gc79-23g3-8g52: unbounded recursion decoding nested extensions | high | 0.9.0 (and < 0.8.2) | 0.9.1 / 0.8.2 |
| GHSA-w62v-gv48-63rh: quadratic duplicate detection in extension decoding | medium | < 0.9.0 | 0.9.0 |
| GHSA-rrmv-c79f-cf5r: out-of-bounds panic in manual `DeserializeBytes` | medium | < 0.9.0 | 0.9.0 |
| GHSA-8x3w-qj7j-gqhf: improper tag validation (appears to be audit S3-7) | high | < 0.7.2 | 0.7.2 |
| GHSA-qr9h-x63w-vqfm: improper persistence of the secret tree | medium | 0.7.0 | 0.7.1 |
| RUSTSEC-2026-0069/0070/0071 (`hpke-rs`) | — | < 0.6.0 | 0.6.0 (we lock 0.8.3) |
| RUSTSEC-2026-0072 (`hpke-rs-rust-crypto`, all-zero X25519 secret) | — | ≤ 0.5.0 | 0.6.0 (we lock 0.8.1) |

Only the `openmls*` and `hpke-rs*` crates were looked up in RustSec by hand. The whole locked tree can be checked with
`cargo deny check` (RustSec) and `osv-scanner scan --config=osv-scanner.toml -L crypto/Cargo.lock` (run from the repo root);
see "Build and check" for the open findings.

We moved from 0.9.2 to 0.10.0 for its current post-quantum suites: 0.9.2 has them under provisional numbers and an older key
derivation, and the two versions cannot read each other's post-quantum groups.

## Licences

`deny.toml` allows MIT, Apache-2.0, BSD-2-Clause, BSD-3-Clause, ISC, Unicode-3.0, Zlib, Unlicense and MPL-2.0. Everything
else fails the check. These crates are covered by the MPL-2.0 entry; all other locked crates are under the
other, permissive licences (most dual MIT or Apache-2.0):

- `hpke-rs` 0.8.3
- `hpke-rs-crypto` 0.8.1
- `hpke-rs-rust-crypto` 0.8.1
- `hpke-rs-libcrux` 0.8.3 (an optional provider: in `Cargo.lock`, not in the build)

MPL-2.0 is file-level copyleft: changes to those crates' own files must be published under MPL-2.0, and linking them
into a larger work does not extend the licence to it. We use them unmodified from crates.io. **The owner's counsel should
confirm that MPL-2.0 is acceptable for the app, including its distribution in the web, Android and iOS builds.** Our own
crates (`dzmls`, `dzmls_web`) are `publish = false` and carry no licence field; `deny.toml` skips private crates.
