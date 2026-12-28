# Quantum-resistant messages: before and after the hybrid suite (2026-12-28)

The first part was measured on unchanged code at `63eefe5`, before OpenMLS 0.10.0 and the hybrid suite (X25519 + ML-KEM-768). Later
phases compare against these numbers. OpenMLS is 0.9.2 and the suite is
`MLS_128_DHKEMX25519_AES128GCM_SHA256_Ed25519` (0x0001).

## Checks

Linux x86_64 cloud container, 4 cores. Rust 1.100.0, wasm-bindgen CLI 0.2.130, cargo-deny 0.21.0, wasm-opt 120,
cargo-ndk 4.1.2, NDK 28.2.13676358, Chrome and ChromeDriver 159.

| Check | Result |
|---|---|
| `make crypto-test` | Pass: 137 tests, the `vectors-v1.json` replay included; clippy in both workspaces; cargo deny in both |
| `make crypto-web` | Pass |
| wasm binding test in headless Chrome | Pass: 5 tests |
| `cargo ndk` clippy for `arm64-v8a`, `armeabi-v7a`, `x86_64` | Pass |

Not run here: the Flutter browser tests, the APK build, `make ci`, `make test-int`.

## Web binding size

`dzmls_web_bg.wasm` after `wasm-opt -Oz`: **1,123,201 bytes raw, 447,990 bytes gzip**. The budget for the hybrid suite is
200 KB more gzip.

## Sizes and times by group size

`cargo run --release --example group_sizes` in `crypto/`, run alone on the machine (compiled, not on a phone). A group over
51 devices is made in steps of 50, so its commit and "add all" columns are the last step only.

| Devices | Commit KiB | Welcome KiB | Group state KiB | Add all ms | Join ms | Send ms | Read ms | Update ms | Update KiB |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 2 | 0.5 | 0.7 | 8.6 | 5.0 | 6.6 | 0.2 | 2.2 | 0.7 | 0.5 |
| 4 | 1.0 | 1.3 | 10.4 | 13.3 | 10.9 | 0.2 | 2.2 | 0.8 | 0.7 |
| 10 | 2.7 | 3.1 | 16.4 | 39.4 | 23.5 | 0.2 | 2.2 | 1.2 | 1.2 |
| 32 | 8.9 | 9.6 | 36.8 | 135.8 | 70.6 | 0.4 | 2.4 | 2.3 | 3.0 |
| 64 | 3.8 | 13.3 | 90.2 | 57.6 | 138.0 | 0.8 | 2.6 | 3.0 | 5.6 |
| 100 | 14.0 | 23.9 | 125.4 | 215.3 | 215.9 | 1.1 | 2.9 | 6.1 | 8.5 |
| 128 | 7.8 | 26.5 | 194.5 | 120.2 | 275.0 | 1.8 | 3.0 | 7.3 | 10.8 |
| 160 | 2.7 | 30.2 | 293.4 | 43.2 | 344.4 | 2.8 | 3.3 | 8.0 | 13.4 |
| 256 | 1.6 | 47.1 | 502.4 | 28.4 | 546.4 | 4.8 | 3.8 | 14.4 | 21.1 |
| 320 | 5.5 | 60.2 | 634.7 | 91.7 | 716.4 | 5.6 | 4.3 | 15.8 | 26.2 |

The sizes from 32 devices up match [the larger-groups measurements](messages-larger-groups-2026-12-22.md). The committed
example starts at 32; 2, 4 and 10 (a one-to-one chat has at most 10) were run with a temporary copy.

# With the hybrid suite (2026-12-28)

The same machine and checks after OpenMLS 0.10.0 and `MLS_128_MLKEM768X25519_AES128GCM_SHA256_Ed25519` (0x0010).

## Sizes for one-to-one chats

Measured with 36-byte device ids, a little longer than the app's 32. Limits are the ones before this change.

| Item | Classical | Hybrid | Limit | Fits |
|---|---:|---:|---:|---|
| Key package | 286 B | 2,676 B | 4,096 B | Yes |
| Commit adding 1 / 3 / 6 / 9 devices | 0.5 KB / – / – / 2.7 KB | 2,875 / 8,233 / 16,270 / 24,311 B | 16,384 B | **Not from 7 added devices** |
| Largest key update in a 10-device chat | 1.2 KB | 17,022 B | 16,384 B | **No** |
| Removing one of 10 devices, after everyone updated | – | 11,172 B | 16,384 B | Yes |
| Welcome for a 10-device chat | 3.1 KB | 25,011 B | 65,536 B | Yes |
| One private key package in the device state | 1.9 KB | 10,303 B | – | – |
| Device state with 50 + 1 key packages | about 100 KB | 516 KiB | pruned from 256 KiB | **Too close to the 768 KiB stop** |
| Device state with 20 + 1 key packages | – | 212 KiB | pruned from 256 KiB | Yes |
| Group state, 10 devices, everyone updated three times | – | 265 KiB | 1 MiB | Yes |
| The same while an own commit is pending | – | 317 KiB | 1 MiB | Yes |

The two rows over 16,384 bytes are why the commit limit is now 65,536 bytes on the server and in the vault. The device state
rows are why the key package pool went from 50 to 20: with 50, a batch added just under the 768 KiB stop would also have
passed the 1 MiB one sealed value may hold. The stop itself is now 720 KiB, so one batch cannot jump past the 960 KiB hard
limit.

## Web binding size

**1,139,642 bytes raw, 470,121 bytes gzip**: 22,131 bytes more gzip than the baseline, of a 200 KB budget.

## By group size

A dash means the Welcome is over the engine's 64 KiB limit, so nobody can join. The classical numbers are in the table above.

| Devices | Commit KiB | Welcome KiB | Group state KiB | Add all ms | Join ms | Send ms | Read ms | Update ms | Update KiB |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 2 | 2.8 | 4.1 | 25.0 | 5.3 | 7.1 | 0.3 | 2.3 | 1.5 | 3.9 |
| 4 | 8.0 | 9.1 | 35.1 | 14.7 | 11.8 | 0.4 | 2.3 | 2.0 | 7.3 |
| 10 | 23.5 | 24.2 | 65.4 | 43.5 | 24.8 | 0.6 | 2.6 | 2.9 | 16.6 |
| 32 | 80.7 | 79.6 | 176.0 | 147.4 | - | 1.2 | - | 6.2 | 42.9 |
| 64 | 33.9 | 101.2 | 569.2 | 67.4 | - | 4.7 | - | 12.2 | 80.7 |
| 100 | 127.4 | 191.8 | 751.6 | 242.9 | - | 5.7 | - | 17.6 | 123.1 |
| 128 | 70.3 | 203.3 | 1,348.0 | 145.5 | - | 11.8 | - | 25.8 | 155.1 |
| 160 | 23.5 | 224.9 | 2,189.8 | 67.2 | - | 21.6 | - | 37.0 | 192.9 |
| 256 | 13.2 | 348.6 | 4,016.6 | 71.3 | - | 38.1 | - | 61.8 | 302.7 |
| 320 | 49.5 | 450.8 | 5,022.7 | 159.4 | - | 48.0 | - | 81.6 | 377.1 |

A send in a 10-device chat where everyone has updated takes about 2.1 ms here (0.6 ms when nobody has).

**Group chats of 32 devices or more do not work with this suite and today's limits**, so a group is capped at 20 devices.
Measured around the cap (32-byte device ids; "last" is the device that joins after every member updated its keys):

| Devices | Commit, all at once | Welcome, all at once | Welcome, last | Largest key update | Group state, adding the last |
|---:|---:|---:|---:|---:|---:|
| 18 | 45,675 B | 45,725 B | 46,720 B | 26,437 B | 456 KiB |
| **20** | 51,025 B | 50,911 B | **52,036 B** | 28,779 B | 507 KiB |
| 22 | 56,375 B | 56,097 B | 57,348 B | 31,121 B | 553 KiB |
| 24 | 61,725 B | 61,283 B | 62,664 B | 33,463 B | 604 KiB |
| 25 | 64,400 B | 63,876 B | 65,312 B | 34,634 B | 618 KiB |

The limit is 65,536 B. 25 devices fit by 224 bytes, which leaves nothing for longer ids or another extension.
