//! The functions and types flutter_rust_bridge exposes to Dart: one function per `dzmls` function, nothing else.
//!
//! Every function is a plain (synchronous) Rust function; the bridge runs each call on its worker thread pool and
//! completes a Dart `Future`, so nothing runs on the UI isolate. A failure is returned as [`MlsError`] (the code is
//! `dzmls::ErrorCode::as_str()`), which Dart receives as a thrown exception. Messages carry codes and sizes only.
//! Nothing here logs.
//!
//! Callers must serialize calls: see `dzmls`.

use flutter_rust_bridge::frb;
use zeroize::Zeroizing;

/// A failed call: `code` is one of the stable `dzmls` error codes.
pub struct MlsError {
    pub code: String,
    pub message: String,
}

impl From<dzmls::MlsError> for MlsError {
    fn from(e: dzmls::MlsError) -> Self {
        MlsError {
            code: e.code.as_str().to_owned(),
            message: e.message,
        }
    }
}

pub struct DeviceCreated {
    pub device_state: Vec<u8>,
    pub signature_public_key: Vec<u8>,
}

pub struct KeyPackages {
    pub device_state: Vec<u8>,
    pub key_packages: Vec<Vec<u8>>,
}

/// A key package whose private part the device holds, by the SHA-256 of its bytes.
pub struct HeldKeyPackage {
    pub hash: Vec<u8>,
    pub last_resort: bool,
}

pub struct HeldKeyPackages {
    pub device_state: Vec<u8>,
    pub key_packages: Vec<HeldKeyPackage>,
}

pub struct Commit {
    pub group_state: Vec<u8>,
    pub commit: Vec<u8>,
    pub welcome: Option<Vec<u8>>,
    pub epoch: u64,
}

impl From<dzmls::Commit> for Commit {
    fn from(c: dzmls::Commit) -> Self {
        Commit {
            group_state: c.group_state,
            commit: c.commit,
            welcome: c.welcome,
            epoch: c.epoch,
        }
    }
}

pub struct Joined {
    pub device_state: Vec<u8>,
    pub group_state: Vec<u8>,
    pub group_id: Vec<u8>,
    pub epoch: u64,
}

pub struct Encrypted {
    pub group_state: Vec<u8>,
    pub ciphertext: Vec<u8>,
    pub epoch: u64,
}

/// An application message from another member.
pub struct MessageEvent {
    pub plaintext: Vec<u8>,
    pub sender_device_id: Vec<u8>,
}

/// Another member's commit, now merged.
pub struct CommitEvent {
    pub epoch: u64,
    pub committer_device_id: Vec<u8>,
    pub added: Vec<Vec<u8>>,
    /// Parallel to `added`, same order.
    pub added_signature_keys: Vec<Vec<u8>>,
    pub removed: Vec<Vec<u8>>,
    pub self_removed: bool,
}

/// Exactly one of `message` and `commit` is set. (A plain struct rather than an enum with data, which the bridge
/// would generate as a freezed class.)
pub struct Processed {
    pub group_state: Vec<u8>,
    pub message: Option<MessageEvent>,
    pub commit: Option<CommitEvent>,
}

pub struct Member {
    pub device_id: Vec<u8>,
    pub signature_public_key: Vec<u8>,
}

pub struct GroupInfo {
    pub group_id: Vec<u8>,
    pub epoch: u64,
    pub members: Vec<Member>,
    pub has_pending_commit: bool,
}

pub struct Party {
    pub user_id: Vec<u8>,
    pub device_keys: Vec<Vec<u8>>,
}

/// Runs once when Dart initialises the library. Replaces the default panic hook, which would print the panic
/// message to stderr, with a silent one: a panic still unwinds and the bridge still reports it to Dart as an error.
#[frb(init)]
pub fn init_app() {
    std::panic::set_hook(Box::new(|_| {}));
}

pub fn create_device(device_id: Vec<u8>) -> Result<DeviceCreated, MlsError> {
    let d = dzmls::create_device(&device_id)?;
    Ok(DeviceCreated {
        device_state: d.device_state,
        signature_public_key: d.signature_public_key,
    })
}

pub fn generate_key_packages(
    device_state: Vec<u8>,
    count: u32,
    last_resort: bool,
) -> Result<KeyPackages, MlsError> {
    let device_state = Zeroizing::new(device_state);
    let k = dzmls::generate_key_packages(&device_state, count, last_resort)?;
    Ok(KeyPackages {
        device_state: k.device_state,
        key_packages: k.key_packages,
    })
}

/// Deletes the packages named in `delete` (32-byte hashes, may be empty) and lists the ones left.
pub fn prune_key_packages(
    device_state: Vec<u8>,
    delete: Vec<Vec<u8>>,
) -> Result<HeldKeyPackages, MlsError> {
    let device_state = Zeroizing::new(device_state);
    let h = dzmls::prune_key_packages(&device_state, &delete)?;
    Ok(HeldKeyPackages {
        device_state: h.device_state,
        key_packages: h
            .key_packages
            .into_iter()
            .map(|p| HeldKeyPackage {
                hash: p.hash,
                last_resort: p.last_resort,
            })
            .collect(),
    })
}

/// What a key package says about its device, after full validation.
pub struct KeyPackageInfo {
    pub device_id: Vec<u8>,
    pub signature_public_key: Vec<u8>,
}

/// Any failure is `bad_input`.
pub fn inspect_key_package(key_package: Vec<u8>) -> Result<KeyPackageInfo, MlsError> {
    let i = dzmls::inspect_key_package(&key_package)?;
    Ok(KeyPackageInfo {
        device_id: i.device_id,
        signature_public_key: i.signature_public_key,
    })
}

pub fn create_group(device_state: Vec<u8>, group_id: Vec<u8>) -> Result<Vec<u8>, MlsError> {
    let device_state = Zeroizing::new(device_state);
    Ok(dzmls::create_group(&device_state, &group_id)?)
}

pub fn commit_change(
    device_state: Vec<u8>,
    group_state: Vec<u8>,
    add_key_packages: Vec<Vec<u8>>,
    remove_device_ids: Vec<Vec<u8>>,
) -> Result<Commit, MlsError> {
    let device_state = Zeroizing::new(device_state);
    let group_state = Zeroizing::new(group_state);
    Ok(dzmls::commit_change(
        &device_state,
        &group_state,
        &add_key_packages,
        &remove_device_ids,
    )?
    .into())
}

pub fn self_update(device_state: Vec<u8>, group_state: Vec<u8>) -> Result<Commit, MlsError> {
    let device_state = Zeroizing::new(device_state);
    let group_state = Zeroizing::new(group_state);
    Ok(dzmls::self_update(&device_state, &group_state)?.into())
}

pub fn confirm_commit(device_state: Vec<u8>, group_state: Vec<u8>) -> Result<Vec<u8>, MlsError> {
    let device_state = Zeroizing::new(device_state);
    let group_state = Zeroizing::new(group_state);
    Ok(dzmls::confirm_commit(&device_state, &group_state)?)
}

pub fn discard_commit(device_state: Vec<u8>, group_state: Vec<u8>) -> Result<Vec<u8>, MlsError> {
    let device_state = Zeroizing::new(device_state);
    let group_state = Zeroizing::new(group_state);
    Ok(dzmls::discard_commit(&device_state, &group_state)?)
}

pub fn join_from_welcome(device_state: Vec<u8>, welcome: Vec<u8>) -> Result<Joined, MlsError> {
    let device_state = Zeroizing::new(device_state);
    let j = dzmls::join_from_welcome(&device_state, &welcome)?;
    Ok(Joined {
        device_state: j.device_state,
        group_state: j.group_state,
        group_id: j.group_id,
        epoch: j.epoch,
    })
}

pub fn encrypt(
    device_state: Vec<u8>,
    group_state: Vec<u8>,
    plaintext: Vec<u8>,
) -> Result<Encrypted, MlsError> {
    let device_state = Zeroizing::new(device_state);
    let group_state = Zeroizing::new(group_state);
    let plaintext = Zeroizing::new(plaintext);
    let e = dzmls::encrypt(&device_state, &group_state, &plaintext)?;
    Ok(Encrypted {
        group_state: e.group_state,
        ciphertext: e.ciphertext,
        epoch: e.epoch,
    })
}

pub fn process(
    device_state: Vec<u8>,
    group_state: Vec<u8>,
    wire: Vec<u8>,
) -> Result<Processed, MlsError> {
    let device_state = Zeroizing::new(device_state);
    let group_state = Zeroizing::new(group_state);
    let p = dzmls::process(&device_state, &group_state, &wire)?;
    let (message, commit) = match p.event {
        dzmls::Event::Message {
            plaintext,
            sender_device_id,
        } => (
            Some(MessageEvent {
                plaintext,
                sender_device_id,
            }),
            None,
        ),
        dzmls::Event::Commit {
            epoch,
            committer_device_id,
            added,
            added_signature_keys,
            removed,
            self_removed,
        } => (
            None,
            Some(CommitEvent {
                epoch,
                committer_device_id,
                added,
                added_signature_keys,
                removed,
                self_removed,
            }),
        ),
    };
    Ok(Processed {
        group_state: p.group_state,
        message,
        commit,
    })
}

pub fn describe(group_state: Vec<u8>) -> Result<GroupInfo, MlsError> {
    let group_state = Zeroizing::new(group_state);
    let g = dzmls::describe(&group_state)?;
    Ok(GroupInfo {
        group_id: g.group_id,
        epoch: g.epoch,
        members: g
            .members
            .into_iter()
            .map(|m| Member {
                device_id: m.device_id,
                signature_public_key: m.signature_public_key,
            })
            .collect(),
        has_pending_commit: g.has_pending_commit,
    })
}

pub fn wire_epoch(wire: Vec<u8>) -> Result<u64, MlsError> {
    Ok(dzmls::wire_epoch(&wire)?)
}

pub fn security_code(a: Party, b: Party) -> Result<String, MlsError> {
    let party = |p: Party| dzmls::Party {
        user_id: p.user_id,
        device_keys: p.device_keys,
    };
    Ok(dzmls::security_code(&party(a), &party(b))?)
}

/// This device's 64-byte Ed25519 approval of another device of the same user (the new-device hold).
pub fn approve_device(
    device_state: Vec<u8>,
    approved_device_id: Vec<u8>,
    approved_signature_key: Vec<u8>,
) -> Result<Vec<u8>, MlsError> {
    let device_state = Zeroizing::new(device_state);
    Ok(dzmls::approve_device(
        &device_state,
        &approved_device_id,
        &approved_signature_key,
    )?)
}

/// AES-256-GCM for local storage: `nonce (12) || ciphertext || tag (16)` under a 32-byte key.
pub fn seal(key: Vec<u8>, aad: Vec<u8>, plaintext: Vec<u8>) -> Result<Vec<u8>, MlsError> {
    let key = Zeroizing::new(key);
    let plaintext = Zeroizing::new(plaintext);
    Ok(dzmls::seal(&key, &aad, &plaintext)?)
}

/// The inverse of [`seal`]; a wrong key, wrong aad or altered bytes fail with `bad_input`.
pub fn open(key: Vec<u8>, aad: Vec<u8>, sealed: Vec<u8>) -> Result<Vec<u8>, MlsError> {
    let key = Zeroizing::new(key);
    Ok(dzmls::open(&key, &aad, &sealed)?)
}

/// `length` (1 to 64) random bytes.
pub fn random_bytes(length: u32) -> Result<Vec<u8>, MlsError> {
    Ok(dzmls::random_bytes(length)?)
}
