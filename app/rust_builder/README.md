Android-only FFI plugin that builds and bundles the app's two native libraries. Hand-maintained.

During an Android build, `android/build.gradle` runs `cargo ndk` in `../rust` (the `dzmls_flutter` crate, toolchain
from `../rust/rust-toolchain.toml`, `--locked`) and adds `libdzmls_flutter.so` for each ABI as jniLibs. It installs
nothing. Prerequisites and details: `crypto/README.md`, section "Android".

It does the same for the speech engine in `../rust_asr`, which becomes `libdz_asr.so` through a task of its own
(`cargoNdkBuildSpeech`). While `../rust_asr/vendor/tinyasr` is not there, it says so and builds the app without it
([why](../rust_asr/README.md#the-engine)).

`flutter_rust_bridge_codegen generate` does not touch this folder. `flutter_rust_bridge_codegen integrate` would
overwrite it with its Cargokit glue: do not re-run it.
