//! Device approvals for the new-device hold: fixed signed bytes, Ed25519 under the device's own key.

use dzmls::{
    APPROVAL_LABEL, APPROVAL_SIGNATURE_BYTES, ErrorCode, approve_device, create_device,
    device_approval_message,
};
use openmls::prelude::{OpenMlsCrypto as _, OpenMlsProvider as _, SignatureScheme};
use openmls_rust_crypto::OpenMlsRustCrypto;

const APPROVER: &[u8] = b"device-approver-0001";
const APPROVED: &[u8] = b"device-approved-0002";

fn hex(b: &[u8]) -> String {
    b.iter().map(|x| format!("{x:02x}")).collect()
}

#[test]
fn the_signed_bytes_are_fixed() {
    // The same vector is pinned in backend/internal/keys (approval_test.go): change both together.
    let m = device_approval_message(APPROVER, APPROVED, &[0xab; 32]).unwrap();
    assert_eq!(APPROVAL_LABEL, b"dzeroth/device-approval/v1");
    assert_eq!(
        hex(&m),
        format!(
            "{}00{:02x}{}{:02x}{}{}",
            hex(APPROVAL_LABEL),
            APPROVER.len(),
            hex(APPROVER),
            APPROVED.len(),
            hex(APPROVED),
            "ab".repeat(32)
        )
    );
}

#[test]
fn bad_inputs_are_refused() {
    let short = b"short";
    assert_eq!(
        device_approval_message(short, APPROVED, &[1; 32])
            .unwrap_err()
            .code,
        ErrorCode::BadInput
    );
    assert_eq!(
        device_approval_message(APPROVER, short, &[1; 32])
            .unwrap_err()
            .code,
        ErrorCode::BadInput
    );
    assert_eq!(
        device_approval_message(APPROVER, APPROVED, &[1; 31])
            .unwrap_err()
            .code,
        ErrorCode::BadInput
    );
    assert_eq!(
        device_approval_message(APPROVER, APPROVER, &[1; 32])
            .unwrap_err()
            .code,
        ErrorCode::BadInput
    );
}

#[test]
fn an_approval_verifies_under_the_approver_key_only() {
    let approver = create_device(APPROVER).unwrap();
    let other = create_device(APPROVED).unwrap();
    let sig = approve_device(
        &approver.device_state,
        APPROVED,
        &other.signature_public_key,
    )
    .unwrap();
    assert_eq!(sig.len(), APPROVAL_SIGNATURE_BYTES);

    let crypto = OpenMlsRustCrypto::default();
    let msg = device_approval_message(APPROVER, APPROVED, &other.signature_public_key).unwrap();
    let verify = |data: &[u8], pk: &[u8]| {
        crypto
            .crypto()
            .verify_signature(SignatureScheme::ED25519, data, pk, &sig)
            .is_ok()
    };
    assert!(verify(&msg, &approver.signature_public_key));
    // Not under the approved device's key, and not for any other key.
    assert!(!verify(&msg, &other.signature_public_key));
    let swapped = device_approval_message(APPROVER, APPROVED, &[9; 32]).unwrap();
    assert!(!verify(&swapped, &approver.signature_public_key));
}

#[test]
fn a_device_cannot_approve_itself() {
    let d = create_device(APPROVER).unwrap();
    let e = approve_device(&d.device_state, APPROVER, &d.signature_public_key).unwrap_err();
    assert_eq!(e.code, ErrorCode::BadInput);
}
