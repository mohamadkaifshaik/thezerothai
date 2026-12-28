//! dzmls: the Dzeroth MLS (RFC 9420) core, a thin wrapper over the official `openmls` crate.
//!
//! Every function is pure over opaque state blobs: it takes the device blob (and, for group calls, the group
//! blob) and returns the new blobs, which the caller persists encrypted at rest. Nothing is kept in memory
//! between calls.
//!
//! **Callers must serialize calls.** Two concurrent calls on the same blob both succeed and one result is lost.
//! Every call that takes or returns a device state runs one at a time per device, and every call on a group state
//! one at a time per group.

use openmls::prelude::Ciphersuite;

mod approval;
mod code;
mod device;
mod error;
mod group;
mod message;
mod padding;
mod seal;
mod state;

pub use approval::{
    APPROVAL_LABEL, APPROVAL_SIGNATURE_BYTES, approve_device, device_approval_message,
};
pub use code::{Party, security_code};
pub use device::{
    DeviceCreated, HeldKeyPackage, HeldKeyPackages, KeyPackages, create_device,
    generate_key_packages, prune_key_packages,
};
pub use error::{ErrorCode, MlsError};
pub use group::{
    Commit, GroupInfo, Joined, KeyPackageInfo, Member, commit_change, confirm_commit, create_group,
    describe, discard_commit, inspect_key_package, join_from_welcome, self_update,
};
pub use message::{Encrypted, Event, Processed, encrypt, process, wire_epoch};
pub use seal::{MAX_SEAL_PLAINTEXT, SEAL_KEY_BYTES, SEAL_NONCE_BYTES, open, random_bytes, seal};

/// The one cipher suite this engine speaks: a hybrid key exchange (X25519 + ML-KEM-768), so a message recorded today
/// stays secret unless both are broken. Signatures (Ed25519) are classical. There is no negotiation and no fallback:
/// a key package, a Welcome or stored group state in any other suite is refused.
pub(crate) const CIPHERSUITE: Ciphersuite =
    Ciphersuite::MLS_128_MLKEM768X25519_AES128GCM_SHA256_Ed25519;

/// Lifetime of every key package and of a group creator's leaf: five years (365-day years), in seconds.
///
/// OpenMLS checks a leaf's lifetime against the wall clock whenever a Welcome is joined (every leaf that never
/// updated, i.e. still carries its key package lifetime) and whenever a commit adds a key package. Add-only commits
/// carry no update path, so a leaf keeps its key package lifetime until its device commits with one ([`self_update`]
/// does; calling it periodically is a later plan). OpenMLS sets `not_before` one hour before the moment of creation,
/// so device clocks more than an hour behind the creator's refuse the package (`not valid yet`) when joining or
/// adding. OpenMLS 0.10.0 never enforces a maximum lifetime range (`Lifetime::has_acceptable_range` has no caller), so five years is accepted everywhere.
pub(crate) const LIFETIME_SECONDS: u64 = 157_680_000;

/// Largest wire input (key package, Welcome, message) accepted before parsing.
pub(crate) const MAX_WIRE_LEN: usize = 65536;

/// Largest MLS epoch representable without precision loss across JS/WASM (`2^53 - 1`, `Number.MAX_SAFE_INTEGER`).
pub const MAX_SAFE_EPOCH: u64 = (1u64 << 53) - 1;
