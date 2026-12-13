//! Device approvals: one of a user's devices signs that a newly registered device of the same user may join their
//! encrypted chats (the new-device hold, audit P1-14). The key directory verifies the signature against the approving
//! device's registered public key, so a stolen sign-in alone (without an existing device's private key) cannot
//! release a held device.
//!
//! The signed bytes are fixed by this module, never chosen by the caller: [`APPROVAL_LABEL`], a zero byte, then the
//! approving device id, the approved device id (each prefixed by its one-byte length) and the approved device's
//! 32-byte public key. The label keeps these signatures apart from MLS's own, whose signed content starts with a
//! length-prefixed "MLS 1.0 " label.

use openmls_traits::signatures::Signer as _;

use crate::device::load_signer;
use crate::error::MlsError;
use crate::state::{self, Partition, with_provider};

/// The domain label in front of every approval.
pub const APPROVAL_LABEL: &[u8] = b"dzeroth/device-approval/v1";

/// An Ed25519 signature is 64 bytes.
pub const APPROVAL_SIGNATURE_BYTES: usize = 64;

/// The bytes an approval signs. `approver_device_id` and `approved_device_id` are 16 to 64 bytes;
/// `approved_signature_key` is 32 bytes.
pub fn device_approval_message(
    approver_device_id: &[u8],
    approved_device_id: &[u8],
    approved_signature_key: &[u8],
) -> Result<Vec<u8>, MlsError> {
    for (what, id) in [
        ("approver", approver_device_id),
        ("approved", approved_device_id),
    ] {
        if !state::ID_LEN.contains(&id.len()) {
            return Err(MlsError::bad_input(format!(
                "{what} device id must be 16 to 64 bytes, got {}",
                id.len()
            )));
        }
    }
    if approved_signature_key.len() != state::SIGNATURE_PUBLIC_KEY_LEN {
        return Err(MlsError::bad_input(format!(
            "approved signature key is {} bytes, expected {}",
            approved_signature_key.len(),
            state::SIGNATURE_PUBLIC_KEY_LEN
        )));
    }
    if approver_device_id == approved_device_id {
        return Err(MlsError::bad_input("a device cannot approve itself"));
    }
    let mut out = Vec::with_capacity(APPROVAL_LABEL.len() + 3 + 64 + 64 + 32);
    out.extend_from_slice(APPROVAL_LABEL);
    out.push(0);
    for id in [approver_device_id, approved_device_id] {
        out.push(id.len() as u8);
        out.extend_from_slice(id);
    }
    out.extend_from_slice(approved_signature_key);
    Ok(out)
}

/// Signs, with this device's signature key, that `approved_device_id` (with `approved_signature_key`, as the key
/// directory lists it) may join. Reads the device state and changes nothing. Returns the 64-byte signature.
pub fn approve_device(
    device_state: &[u8],
    approved_device_id: &[u8],
    approved_signature_key: &[u8],
) -> Result<Vec<u8>, MlsError> {
    let (signature, _, _) =
        with_provider(device_state, None, Partition::Device, |provider, header| {
            let message = device_approval_message(
                header.device_id(),
                approved_device_id,
                approved_signature_key,
            )?;
            let signer = load_signer(provider, header)?;
            signer
                .sign(&message)
                .map_err(|_| MlsError::internal("signing the approval failed"))
        })?;
    if signature.len() != APPROVAL_SIGNATURE_BYTES {
        return Err(MlsError::internal(format!(
            "approval signature is {} bytes",
            signature.len()
        )));
    }
    Ok(signature)
}
