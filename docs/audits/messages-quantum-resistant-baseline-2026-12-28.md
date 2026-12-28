# Quantum-resistant messages: baseline before the change (2026-12-28)

Measured on unchanged code at `63eefe5`, before OpenMLS 0.10.0 and the hybrid suite (X25519 + ML-KEM-768). Later
phases compare against these numbers. OpenMLS is 0.9.2 and the suite is
`MLS_128_DHKEMX25519_AES128GCM_SHA256_Ed25519` (0x0001).

## Checks

Linux x86_64 cloud container, 4 cores. Rust 1.100.0, wasm-bindgen CLI 0.2.130, cargo-deny 0.21.0, wasm-opt 108,
cargo-ndk 4.1.2, NDK 28.2.13676358, Chrome and ChromeDriver 159.

| Check | Result |
|---|---|
| `make crypto-test` | Pass: 137 tests, the `vectors-v1.json` replay included; clippy in both workspaces; cargo deny in both |
| `make crypto-web` | Pass |
| wasm binding test in headless Chrome | Pass: 5 tests |
| `cargo ndk` clippy for `arm64-v8a`, `armeabi-v7a`, `x86_64` | Pass |

Not run here: the Flutter browser tests, the APK build, `make ci`, `make test-int`.

## Web binding size

`dzmls_web_bg.wasm` after `wasm-opt -Oz`: **1,128,240 bytes raw, 447,612 bytes gzip**. The budget for the hybrid suite is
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
