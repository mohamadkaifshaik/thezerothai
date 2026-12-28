//! Messages: encrypt application plaintext, and process whatever the server delivers (application messages and
//! commits from other members).
//!
//! Both calls are pure over the blobs. A failed call returns no state, so the caller keeps its old blobs; a
//! successful `process` can be repeated from the same old blobs with an equivalent result, which is how a crash
//! between processing and persisting is recovered. The result is byte-identical for application messages; merging
//! a commit stamps wall-clock time into the state, so commit results are equivalent but not byte-identical.
//!
//! **Callers must serialize calls**: one call at a time per device blob and per group blob.

use std::collections::BTreeSet;
use std::fmt;

use openmls::framing::errors::{MessageDecryptionError, SecretTreeError};
use openmls::prelude::tls_codec::{Deserialize as _, Serialize as _};
use openmls::prelude::{
    Credential, LeafNodeIndex, MlsGroup, MlsGroupStateError, MlsMessageIn, ProcessMessageError,
    ProcessedMessageContent, ProtocolMessage, Sender, StagedCommit, ValidationError, WireFormat,
};
use openmls_rust_crypto::OpenMlsRustCrypto;
use zeroize::Zeroizing;

use crate::MAX_WIRE_LEN;
use crate::device::load_signer;
use crate::error::{ErrorCode, MlsError};
use crate::group::{device_unchanged, load_group};
use crate::padding;
use crate::state::{self, Partition, with_provider};

/// Largest plaintext `encrypt` accepts, before padding.
pub(crate) const MAX_PLAINTEXT_LEN: usize = 4096;

pub struct Encrypted {
    /// The group blob after sending: the sender ratchet moved on. Persist it before sending `ciphertext`.
    pub group_state: Vec<u8>,
    /// The `MlsMessage` (a private message) to send.
    pub ciphertext: Vec<u8>,
    /// The epoch the message was encrypted in.
    pub epoch: u64,
}

/// Encrypts `plaintext` (at most 4096 bytes) for the group. The plaintext is padded to a multiple of 256 bytes
/// first, so the ciphertext length reveals only which 256-byte block the plaintext length falls in.
///
/// Fails with `pending_commit` while a commit of this device waits for the server, and with `evicted` once this
/// device has been removed.
pub fn encrypt(
    device_state: &[u8],
    group_state: &[u8],
    plaintext: &[u8],
) -> Result<Encrypted, MlsError> {
    if plaintext.len() > MAX_PLAINTEXT_LEN {
        return Err(MlsError::bad_input(format!(
            "plaintext is {} bytes, at most {MAX_PLAINTEXT_LEN}",
            plaintext.len()
        )));
    }
    let padded = Zeroizing::new(padding::pad(plaintext));
    let ((ciphertext, epoch), device_out, group_out) = with_provider(
        device_state,
        Some(group_state),
        Partition::Group,
        |provider, header| {
            let mut group = load_group(provider, header)?;
            if !group.is_active() {
                return Err(evicted());
            }
            if group.pending_commit().is_some() {
                return Err(MlsError::new(
                    ErrorCode::PendingCommit,
                    "a commit is pending; confirm or discard it first",
                ));
            }
            let signer = load_signer(provider, header)?;
            let out = group
                .create_message(provider, &signer, &padded)
                .map_err(|_| MlsError::internal("encrypting the message failed"))?;
            let ciphertext = out
                .tls_serialize_detached()
                .map_err(|_| MlsError::internal("message serialization failed"))?;
            Ok((ciphertext, group.epoch().as_u64()))
        },
    )?;
    let device_out = Zeroizing::new(device_out);
    device_unchanged(device_state, &device_out)?;
    Ok(Encrypted {
        group_state: group_out.ok_or_else(|| MlsError::internal("group state missing"))?,
        ciphertext,
        epoch,
    })
}

pub enum Event {
    /// An application message from another member.
    Message {
        plaintext: Vec<u8>,
        sender_device_id: Vec<u8>,
    },
    /// Another member's commit, now merged.
    Commit {
        /// The epoch the group is in after the commit.
        epoch: u64,
        /// The device id of the member that made the commit, from its leaf as it was before the commit.
        committer_device_id: Vec<u8>,
        /// Device ids added by the commit, in commit order.
        added: Vec<Vec<u8>>,
        /// The signature public keys of the added devices, parallel to `added` (same order and length).
        added_signature_keys: Vec<Vec<u8>>,
        /// Device ids removed by the commit, in commit order.
        removed: Vec<Vec<u8>>,
        /// This device was removed. The returned group blob is then inactive: every later `encrypt`, `process` and
        /// `commit_change` on it fails with `evicted`, and the caller should delete it once the event is handled.
        self_removed: bool,
    },
}

pub struct Processed {
    /// The group blob after processing. Persist it, then act on `event`.
    pub group_state: Vec<u8>,
    pub event: Event,
}

/// Processes one message from the server: decrypts an application message, or verifies and merges another
/// member's commit. `wire` is an `MlsMessage` as [`encrypt`] or `commit_change` produced it, at most 65536 bytes.
///
/// Error codes: `wrong_epoch` when the message's epoch is not the group's (older or newer); `evicted` when this
/// device is no longer a member; `duplicate` when the message's generation was already consumed (a replay);
/// `own_leaf` when the message names this device's own leaf as its sender (see below); `bad_input` for a message
/// more than 50 generations behind the newest one seen from its sender (its key is gone, so it was never read and
/// cannot be read), and for anything oversized, unparsable, for another group, failing decryption or validation, or
/// of a kind this engine does not take (Welcome, standalone proposal), and for a commit that adds a device id already
/// in the group (or twice) or changes a member's device id. On any error no state is returned.
///
/// `own_leaf` covers this device's own application message or commit echoed back, with or without a pending commit in
/// the state; no state is returned. It is returned only at the group's current epoch: an own commit processed after
/// `confirm_commit` (the group has moved to the next epoch) is `wrong_epoch`. **Not authenticated.** OpenMLS decides
/// this from the sender data alone, before the content is decrypted or the signature checked, and every member holds
/// the sender-data secret: any member can forge it and the server can replay this device's real ciphertext. Callers
/// decide what to believe (addendum R7).
///
/// A commit from another member for the epoch this device has a pending commit on means that commit lost:
/// processing it merges the winner and drops the pending commit.
pub fn process(
    device_state: &[u8],
    group_state: &[u8],
    wire: &[u8],
) -> Result<Processed, MlsError> {
    let message = parse_protocol_message(wire)?;
    if message.wire_format() != WireFormat::PrivateMessage {
        return Err(MlsError::bad_input("message is not a private message"));
    }
    let wire_epoch = message.epoch().as_u64();
    let (event, device_out, group_out) = with_provider(
        device_state,
        Some(group_state),
        Partition::Group,
        |provider, header| {
            let group_id = header
                .group_id()
                .ok_or_else(|| MlsError::internal("no group id"))?;
            if message.group_id().as_slice() != group_id.as_slice() {
                return Err(MlsError::bad_input("message is for another group"));
            }
            let mut group = load_group(provider, header)?;
            if !group.is_active() {
                return Err(evicted());
            }
            let epoch = group.epoch().as_u64();
            if wire_epoch > epoch {
                return Err(MlsError::new(
                    ErrorCode::WrongEpoch,
                    "message is from a later epoch",
                ));
            }
            if epoch - wire_epoch > crate::group::MAX_PAST_EPOCHS as u64 {
                return Err(MlsError::new(
                    ErrorCode::WrongEpoch,
                    "message is from an earlier epoch",
                ));
            }
            let processed = group
                .process_message(provider, message)
                .map_err(|e| map_process_error(e, wire_epoch < epoch))?;
            let sender_device_id = processed.credential().serialized_content().to_vec();
            let sender = processed.sender().clone();
            match processed.into_content() {
                ProcessedMessageContent::ApplicationMessage(m) => {
                    let padded = Zeroizing::new(m.into_bytes());
                    Ok(Event::Message {
                        plaintext: padding::unpad(&padded)?,
                        sender_device_id,
                    })
                }
                ProcessedMessageContent::StagedCommitMessage(staged) => {
                    let Sender::Member(committer) = sender else {
                        return Err(MlsError::bad_input("commit is not from a member"));
                    };
                    merge_commit(provider, &mut group, *staged, committer)
                }
                ProcessedMessageContent::OwnPrivateMessage => Err(MlsError::new(
                    ErrorCode::OwnLeaf,
                    "message names this device's own leaf as its sender",
                )),
                _ => Err(MlsError::bad_input("standalone proposals are not accepted")),
            }
        },
    )?;
    let device_out = Zeroizing::new(device_out);
    device_unchanged(device_state, &device_out)?;
    Ok(Processed {
        group_state: group_out.ok_or_else(|| MlsError::internal("group state missing"))?,
        event,
    })
}

/// The epoch in a message's header (an application message or a commit), read without any state. Accepts exactly
/// what [`process`] accepts: a private message. A public message is `bad_input`.
pub fn wire_epoch(wire: &[u8]) -> Result<u64, MlsError> {
    let message = parse_protocol_message(wire)?;
    if message.wire_format() != WireFormat::PrivateMessage {
        return Err(MlsError::bad_input("message is not a private message"));
    }
    let epoch = message.epoch().as_u64();
    if epoch > crate::MAX_SAFE_EPOCH {
        return Err(MlsError::bad_input("epoch out of range"));
    }
    Ok(epoch)
}

/// Size cap, then MLS decoding. Only protocol messages (private or public) pass; Welcomes, group infos and key
/// packages are `bad_input`.
fn parse_protocol_message(wire: &[u8]) -> Result<ProtocolMessage, MlsError> {
    if wire.len() > MAX_WIRE_LEN {
        return Err(MlsError::bad_input(format!(
            "message is {} bytes, at most {MAX_WIRE_LEN}",
            wire.len()
        )));
    }
    MlsMessageIn::tls_deserialize_exact(wire)
        .map_err(|_| MlsError::bad_input("message is not an MLS message"))?
        .try_into_protocol_message()
        .map_err(|_| MlsError::bad_input("message is not a protocol message"))
}

/// Reports and merges a verified commit, after checking the identities it brings in (see
/// [`check_commit_identities`]) before anything is merged. A commit that reinitializes the group is refused: dzmls
/// never makes one, and merging it would suspend the group, which then reads as `evicted` with nobody removed.
fn merge_commit(
    provider: &OpenMlsRustCrypto,
    group: &mut MlsGroup,
    staged: StagedCommit,
    committer: LeafNodeIndex,
) -> Result<Event, MlsError> {
    if staged.reinit_proposal().is_some() {
        return Err(MlsError::bad_input("commit reinitializes the group"));
    }
    check_commit_identities(group, &staged, committer)?;
    let committer_device_id = group
        .member(committer)
        .map(|c| c.serialized_content().to_vec())
        .ok_or_else(|| MlsError::bad_input("commit is from a leaf that is not a member"))?;
    let added: Vec<Vec<u8>> = staged
        .add_proposals()
        .map(|q| {
            q.add_proposal()
                .key_package()
                .leaf_node()
                .credential()
                .serialized_content()
                .to_vec()
        })
        .collect();
    let added_signature_keys: Vec<Vec<u8>> = staged
        .add_proposals()
        .map(|q| {
            q.add_proposal()
                .key_package()
                .leaf_node()
                .signature_key()
                .as_slice()
                .to_vec()
        })
        .collect();
    let removed = staged
        .remove_proposals()
        .map(|q| {
            group
                .member(q.remove_proposal().removed())
                .map(|c| c.serialized_content().to_vec())
                .ok_or_else(|| MlsError::internal("removed member not in the group"))
        })
        .collect::<Result<Vec<_>, _>>()?;
    let epoch = staged.epoch().as_u64();
    let self_removed = staged.self_removed();
    group
        .merge_staged_commit(provider, staged)
        .map_err(|_| MlsError::internal("merging the commit failed"))?;
    Ok(Event::Commit {
        epoch,
        committer_device_id,
        added,
        added_signature_keys,
        removed,
        self_removed,
    })
}

/// A device id names exactly one leaf. OpenMLS keeps signature and encryption keys unique but never compares
/// credential identities, so dzmls refuses a commit that
/// - brings in a credential whose identity is not 16 to 64 bytes;
/// - adds an identity that is already a member (even one the same commit removes, as `commit_change` refuses to
///   build) or adds one identity twice;
/// - changes the identity of an existing leaf, through the committer's update path or an Update proposal.
fn check_commit_identities(
    group: &MlsGroup,
    staged: &StagedCommit,
    committer: LeafNodeIndex,
) -> Result<(), MlsError> {
    for credential in staged.credentials_to_verify() {
        let len = credential.serialized_content().len();
        if !state::ID_LEN.contains(&len) {
            return Err(MlsError::bad_input(format!(
                "commit brings in a member identity of {len} bytes"
            )));
        }
    }
    let mut added = BTreeSet::new();
    for add in staged.add_proposals() {
        let id = add
            .add_proposal()
            .key_package()
            .leaf_node()
            .credential()
            .serialized_content()
            .to_vec();
        if group
            .members()
            .any(|m| m.credential.serialized_content() == id.as_slice())
        {
            return Err(MlsError::bad_input(
                "commit adds a device that is already a member",
            ));
        }
        if !added.insert(id) {
            return Err(MlsError::bad_input("commit adds a device twice"));
        }
    }
    if let Some(leaf) = staged.update_path_leaf_node() {
        keeps_identity(group, committer, leaf.credential())?;
    }
    for update in staged.update_proposals() {
        let Sender::Member(index) = update.sender() else {
            return Err(MlsError::bad_input("update proposal is not from a member"));
        };
        keeps_identity(
            group,
            *index,
            update.update_proposal().leaf_node().credential(),
        )?;
    }
    Ok(())
}

/// The new leaf at `index` carries the identity the leaf there has now.
fn keeps_identity(
    group: &MlsGroup,
    index: LeafNodeIndex,
    credential: &Credential,
) -> Result<(), MlsError> {
    let current = group
        .member(index)
        .ok_or_else(|| MlsError::bad_input("commit updates a leaf that is not a member"))?;
    if current.serialized_content() == credential.serialized_content() {
        Ok(())
    } else {
        Err(MlsError::bad_input("commit changes a member's device id"))
    }
}

fn evicted() -> MlsError {
    MlsError::new(ErrorCode::Evicted, "this device is no longer a member")
}

/// Maps OpenMLS processing failures to stable codes. The epoch and eviction checks in [`process`] run first, so the
/// epoch and eviction arms here are backstops.
fn map_process_error<E>(e: ProcessMessageError<E>, past_epoch: bool) -> MlsError {
    match e {
        ProcessMessageError::LibraryError(_) | ProcessMessageError::StorageError(_) => {
            MlsError::internal("processing the message failed")
        }
        ProcessMessageError::GroupStateError(MlsGroupStateError::UseAfterEviction) => evicted(),
        ProcessMessageError::ValidationError(v) => match v {
            ValidationError::WrongEpoch | ValidationError::NoPastEpochData => {
                MlsError::new(ErrorCode::WrongEpoch, "message is for another epoch")
            }
            ValidationError::UnableToDecrypt(MessageDecryptionError::SecretTreeError(
                SecretTreeError::SecretReuseError,
            )) => MlsError::new(
                ErrorCode::Duplicate,
                "message generation was already consumed",
            ),
            // OpenMLS reports missing past-epoch message secrets for PrivateMessages (e.g. a
            // message from before this device joined) as SecretTreeError::TooDistantInThePast.
            // AEAD decryption and malformed-content errors in a retained past epoch fall through
            // to BadInput instead of being misclassified as WrongEpoch.
            ValidationError::UnableToDecrypt(MessageDecryptionError::SecretTreeError(
                SecretTreeError::TooDistantInThePast,
            )) if past_epoch => MlsError::new(
                ErrorCode::WrongEpoch,
                "message is from an unavailable past epoch",
            ),
            ValidationError::UnableToDecrypt(MessageDecryptionError::LibraryError(_))
            | ValidationError::LibraryError(_) => {
                MlsError::internal("processing the message failed")
            }
            _ => MlsError::bad_input("message failed validation"),
        },
        _ => MlsError::bad_input("message cannot be processed"),
    }
}

// Debug prints sizes and flags only, so a stray `{:?}` can never print plaintext, ids or state.
impl fmt::Debug for Encrypted {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("Encrypted")
            .field("group_state_len", &self.group_state.len())
            .field("ciphertext_len", &self.ciphertext.len())
            .field("epoch", &self.epoch)
            .finish()
    }
}

impl fmt::Debug for Event {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Event::Message {
                plaintext,
                sender_device_id,
            } => f
                .debug_struct("Message")
                .field("plaintext_len", &plaintext.len())
                .field("sender_device_id_len", &sender_device_id.len())
                .finish(),
            Event::Commit {
                epoch,
                committer_device_id,
                added,
                added_signature_keys,
                removed,
                self_removed,
            } => f
                .debug_struct("Commit")
                .field("epoch", epoch)
                .field("committer_device_id_len", &committer_device_id.len())
                .field("added_count", &added.len())
                .field("added_signature_keys_count", &added_signature_keys.len())
                .field("removed_count", &removed.len())
                .field("self_removed", self_removed)
                .finish(),
        }
    }
}

impl fmt::Debug for Processed {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("Processed")
            .field("group_state_len", &self.group_state.len())
            .field("event", &self.event)
            .finish()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use openmls::prelude::{
        BasicCredential, CredentialWithKey, Extensions, GroupId, KeyPackage, LeafNodeParameters,
        MlsGroupCreateConfig, OpenMlsProvider as _, PURE_PLAINTEXT_WIRE_FORMAT_POLICY,
        ProtocolVersion, ReInitProposal,
    };
    use openmls_basic_credential::SignatureKeyPair;

    use crate::device::capabilities;
    use crate::{
        CIPHERSUITE, commit_change, confirm_commit, create_device, create_group,
        generate_key_packages, join_from_welcome,
    };

    struct Dev {
        state: Vec<u8>,
    }

    fn device(n: u8) -> Dev {
        Dev {
            state: create_device(&[n; 16]).unwrap().device_state,
        }
    }

    fn kp(dev: &mut Dev) -> Vec<u8> {
        let k = generate_key_packages(&dev.state, 1, false).unwrap();
        dev.state = k.device_state;
        k.key_packages.into_iter().next().unwrap()
    }

    /// A key package whose credential identity is `identity_len` bytes, which `commit_change` would refuse.
    fn hostile_key_package(identity_len: usize) -> KeyPackage {
        key_package_for(vec![9; identity_len])
    }

    /// A key package with a fresh signature key and the given credential identity.
    fn key_package_for(identity: Vec<u8>) -> KeyPackage {
        let provider = OpenMlsRustCrypto::default();
        let signer = SignatureKeyPair::new(CIPHERSUITE.signature_algorithm()).unwrap();
        let credential = CredentialWithKey {
            credential: BasicCredential::new(identity).into(),
            signature_key: signer.to_public_vec().into(),
        };
        KeyPackage::builder()
            .leaf_node_capabilities(capabilities())
            .build(CIPHERSUITE, &provider, &signer, credential)
            .unwrap()
            .key_package()
            .clone()
    }

    /// `dev` commits an add of `kp` with raw OpenMLS (bypassing `commit_change`'s checks) and merges it. Returns
    /// the commit message and `dev`'s new group state.
    fn raw_add(dev: &Dev, group_state: &[u8], kp: KeyPackage) -> (Vec<u8>, Vec<u8>) {
        raw_add_all(dev, group_state, vec![kp])
    }

    /// [`raw_add`] for several key packages in one commit.
    fn raw_add_all(dev: &Dev, group_state: &[u8], kps: Vec<KeyPackage>) -> (Vec<u8>, Vec<u8>) {
        let (commit, _, g) = with_provider(
            &dev.state,
            Some(group_state),
            Partition::Group,
            |provider, header| {
                let mut group = load_group(provider, header)?;
                let signer = load_signer(provider, header)?;
                let bundle = group
                    .commit_builder()
                    .propose_adds(kps)
                    .load_psks(provider.storage())
                    .unwrap()
                    .build(provider.rand(), provider.crypto(), &signer, |_| true)
                    .unwrap()
                    .stage_commit(provider)
                    .unwrap();
                group.merge_pending_commit(provider).unwrap();
                Ok(bundle.commit().tls_serialize_detached().unwrap())
            },
        )
        .unwrap();
        (commit, g.unwrap())
    }

    /// Runs `f` on `dev`'s loaded group with raw OpenMLS and returns its value and the new group blob.
    fn raw<T>(
        dev: &Dev,
        group_state: &[u8],
        f: impl FnOnce(&OpenMlsRustCrypto, &SignatureKeyPair, &mut MlsGroup) -> T,
    ) -> (T, Vec<u8>) {
        let (value, _, g) = with_provider(
            &dev.state,
            Some(group_state),
            Partition::Group,
            |provider, header| {
                let mut group = load_group(provider, header)?;
                let signer = load_signer(provider, header)?;
                Ok(f(provider, &signer, &mut group))
            },
        )
        .unwrap();
        (value, g.unwrap())
    }

    /// Leaf parameters that keep `signer`'s key but claim `identity` as the credential.
    fn claim(signer: &SignatureKeyPair, identity: &[u8]) -> LeafNodeParameters {
        LeafNodeParameters::builder()
            .with_credential_with_key(CredentialWithKey {
                credential: BasicCredential::new(identity.to_vec()).into(),
                signature_key: signer.to_public_vec().into(),
            })
            .build()
    }

    /// `dev` commits a self-update whose leaf claims `identity`, with raw OpenMLS, and merges it. Returns the
    /// commit message.
    fn raw_self_update(dev: &Dev, group_state: &[u8], identity: &[u8]) -> Vec<u8> {
        raw(dev, group_state, |provider, signer, group| {
            let bundle = group
                .commit_builder()
                .force_self_update(true)
                .leaf_node_parameters(claim(signer, identity))
                .load_psks(provider.storage())
                .unwrap()
                .build(provider.rand(), provider.crypto(), signer, |_| true)
                .unwrap()
                .stage_commit(provider)
                .unwrap();
            group.merge_pending_commit(provider).unwrap();
            bundle.commit().tls_serialize_detached().unwrap()
        })
        .0
    }

    /// `dev` processes a standalone proposal with raw OpenMLS and stores it, as a client that accepts proposals
    /// would. Returns `dev`'s new group state.
    fn raw_store_proposal(dev: &Dev, group_state: &[u8], wire: &[u8]) -> Vec<u8> {
        raw(dev, group_state, |provider, _, group| {
            let message = MlsMessageIn::tls_deserialize_exact(wire)
                .unwrap()
                .try_into_protocol_message()
                .unwrap();
            match group
                .process_message(provider, message)
                .unwrap()
                .into_content()
            {
                ProcessedMessageContent::ProposalMessage(p) => {
                    group
                        .store_pending_proposal(provider.storage(), *p)
                        .unwrap();
                }
                _ => panic!("expected a proposal"),
            }
        })
        .1
    }

    /// alice creates a group, adds bob, then carol. Returns the three devices and their group states at epoch 2.
    fn trio() -> ([Dev; 3], [Vec<u8>; 3]) {
        let alice = device(1);
        let mut bob = device(2);
        let mut carol = device(3);
        let g = create_group(&alice.state, &[0xAB; 32]).unwrap();
        let c = commit_change(&alice.state, &g, &[kp(&mut bob)], &[]).unwrap();
        let a1 = confirm_commit(&alice.state, &c.group_state).unwrap();
        let j = join_from_welcome(&bob.state, &c.welcome.unwrap()).unwrap();
        bob.state = j.device_state;
        let c = commit_change(&alice.state, &a1, &[kp(&mut carol)], &[]).unwrap();
        let a2 = confirm_commit(&alice.state, &c.group_state).unwrap();
        let b2 = process(&bob.state, &j.group_state, &c.commit)
            .unwrap()
            .group_state;
        let j = join_from_welcome(&carol.state, &c.welcome.unwrap()).unwrap();
        carol.state = j.device_state;
        ([alice, bob, carol], [a2, b2, j.group_state])
    }

    #[test]
    fn a_commit_adding_a_present_or_repeated_identity_is_bad_input() {
        let ([alice, bob, _], [a2, b2, _]) = trio();
        // An existing member's device id under a fresh key: OpenMLS accepts it (keys differ), dzmls must not.
        let (commit, _) = raw_add(&alice, &a2, key_package_for(vec![3; 16]));
        let r = process(&bob.state, &b2, &commit);
        assert_eq!(r.unwrap_err().code, ErrorCode::BadInput);
        // The same new identity twice in one commit.
        let (commit, _) = raw_add_all(
            &alice,
            &a2,
            vec![key_package_for(vec![4; 16]), key_package_for(vec![4; 16])],
        );
        let r = process(&bob.state, &b2, &commit);
        assert_eq!(r.unwrap_err().code, ErrorCode::BadInput);
        // Control: one new identity through the same raw path is accepted.
        let (commit, _) = raw_add(&alice, &a2, key_package_for(vec![4; 16]));
        assert!(process(&bob.state, &b2, &commit).is_ok());
    }

    #[test]
    fn an_update_path_changing_the_committer_identity_is_bad_input() {
        let ([alice, bob, _], [a2, b2, _]) = trio();
        let commit = raw_self_update(&alice, &a2, &[5; 16]);
        let r = process(&bob.state, &b2, &commit);
        assert_eq!(r.unwrap_err().code, ErrorCode::BadInput);
        // Taking over another member's identity is refused too.
        let commit = raw_self_update(&alice, &a2, &[3; 16]);
        let r = process(&bob.state, &b2, &commit);
        assert_eq!(r.unwrap_err().code, ErrorCode::BadInput);
        // Control: a self-update that keeps the identity is accepted.
        let commit = raw_self_update(&alice, &a2, &[1; 16]);
        assert!(process(&bob.state, &b2, &commit).is_ok());
    }

    #[test]
    fn an_update_proposal_changing_a_member_identity_is_bad_input() {
        // dzmls never stores standalone proposals, so a received commit cannot reference one today. Store one with
        // raw OpenMLS to show the check still holds if that ever changes.
        for (identity, accepted) in [([6u8; 16], false), ([3u8; 16], true)] {
            let ([alice, bob, carol], [a2, b2, c2]) = trio();
            let (proposal, _) = raw(&carol, &c2, |provider, signer, group| {
                group
                    .propose_self_update(provider, signer, claim(signer, &identity))
                    .unwrap()
                    .0
                    .tls_serialize_detached()
                    .unwrap()
            });
            let a2 = raw_store_proposal(&alice, &a2, &proposal);
            let b2 = raw_store_proposal(&bob, &b2, &proposal);
            let (commit, _) = raw(&alice, &a2, |provider, signer, group| {
                let bundle = group
                    .commit_builder()
                    .load_psks(provider.storage())
                    .unwrap()
                    .build(provider.rand(), provider.crypto(), signer, |_| true)
                    .unwrap()
                    .stage_commit(provider)
                    .unwrap();
                group.merge_pending_commit(provider).unwrap();
                bundle.commit().tls_serialize_detached().unwrap()
            });
            let r = process(&bob.state, &b2, &commit);
            if accepted {
                assert!(r.is_ok());
            } else {
                assert_eq!(r.unwrap_err().code, ErrorCode::BadInput);
            }
        }
    }

    #[test]
    fn a_reinit_commit_is_bad_input_and_the_group_keeps_working() {
        // Merging one would suspend the group: this device would read as evicted though nobody removed it.
        let ([alice, bob, _], [a2, b2, _]) = trio();
        let reinit = ReInitProposal::new(
            GroupId::from_slice(&[0xCD; 32]),
            ProtocolVersion::Mls10,
            CIPHERSUITE,
            Extensions::empty(),
        );
        let ((proposal, commit), _) = raw(&alice, &a2, |provider, signer, group| {
            let (proposal, _) = group.propose_reinit(provider, reinit, signer).unwrap();
            let (commit, _, _) = group.commit_to_pending_proposals(provider, signer).unwrap();
            (
                proposal.tls_serialize_detached().unwrap(),
                commit.tls_serialize_detached().unwrap(),
            )
        });
        // The commit names the proposal by reference, so bob must hold it for the commit to get as far as this check.
        let b2 = raw_store_proposal(&bob, &b2, &proposal);
        let r = process(&bob.state, &b2, &commit);
        assert_eq!(r.unwrap_err().code, ErrorCode::BadInput);
        let sent = encrypt(&alice.state, &a2, b"still here").unwrap();
        assert!(process(&bob.state, &b2, &sent.ciphertext).is_ok());
    }

    #[test]
    fn a_welcome_with_a_repeated_identity_is_bad_input() {
        let ([alice, _, _], [a2, _, _]) = trio();
        let mut dave = device(4);
        // alice slips a second leaf with bob's device id into the group, then welcomes dave.
        let (_, a3) = raw_add(&alice, &a2, key_package_for(vec![2; 16]));
        let c = commit_change(&alice.state, &a3, &[kp(&mut dave)], &[]).unwrap();
        let r = join_from_welcome(&dave.state, &c.welcome.unwrap());
        assert_eq!(r.unwrap_err().code, ErrorCode::BadInput);
    }

    #[test]
    fn commit_or_welcome_bringing_in_a_bad_identity_is_bad_input() {
        let alice = device(1);
        let mut bob = device(2);
        let mut carol = device(3);
        let g = create_group(&alice.state, &[0xAB; 32]).unwrap();
        let c = commit_change(&alice.state, &g, &[kp(&mut bob)], &[]).unwrap();
        let a1 = confirm_commit(&alice.state, &c.group_state).unwrap();
        let j = join_from_welcome(&bob.state, &c.welcome.unwrap()).unwrap();
        bob.state = j.device_state;

        for len in [15, 65] {
            let (commit, _) = raw_add(&alice, &a1, hostile_key_package(len));
            let r = process(&bob.state, &j.group_state, &commit);
            assert_eq!(r.unwrap_err().code, ErrorCode::BadInput, "len {len}");
        }
        // The same raw path with a valid identity is accepted, so the refusal above is the identity check.
        let (commit, _) = raw_add(&alice, &a1, hostile_key_package(16));
        assert!(process(&bob.state, &j.group_state, &commit).is_ok());

        // A group that already holds a bad identity cannot be joined.
        let (_, a2) = raw_add(&alice, &a1, hostile_key_package(15));
        let c = commit_change(&alice.state, &a2, &[kp(&mut carol)], &[]).unwrap();
        let r = join_from_welcome(&carol.state, &c.welcome.unwrap());
        assert_eq!(r.unwrap_err().code, ErrorCode::BadInput);
    }

    #[test]
    fn debug_prints_sizes_only() {
        let e = Encrypted {
            group_state: vec![0xAB; 3],
            ciphertext: vec![0xAB; 4],
            epoch: 7,
        };
        let p = Processed {
            group_state: vec![0xAB; 3],
            event: Event::Message {
                plaintext: b"secret".to_vec(),
                sender_device_id: vec![0xAB; 16],
            },
        };
        let c = Event::Commit {
            epoch: 2,
            committer_device_id: vec![0xAB; 16],
            added: vec![vec![0xAB; 16]],
            added_signature_keys: vec![vec![0xAB; 32]],
            removed: vec![],
            self_removed: false,
        };
        let printed = format!("{e:?} {p:?} {c:?}");
        assert!(!printed.contains("171"), "bytes leaked: {printed}");
        assert!(!printed.contains("secret"), "plaintext leaked: {printed}");
        assert!(!printed.contains('['), "a byte list leaked: {printed}");
        assert!(printed.contains("plaintext_len: 6"));
    }

    #[test]
    fn wire_epoch_refuses_a_public_message() {
        // The crate only creates private messages, so build a plaintext-policy group with raw OpenMLS and take
        // its self-update commit, which is then a public message.
        let provider = OpenMlsRustCrypto::default();
        let signer = SignatureKeyPair::new(CIPHERSUITE.signature_algorithm()).unwrap();
        let credential = CredentialWithKey {
            credential: BasicCredential::new(vec![7; 16]).into(),
            signature_key: signer.to_public_vec().into(),
        };
        let config = MlsGroupCreateConfig::builder()
            .ciphersuite(CIPHERSUITE)
            .wire_format_policy(PURE_PLAINTEXT_WIRE_FORMAT_POLICY)
            .build();
        let mut group = MlsGroup::new_with_group_id(
            &provider,
            &signer,
            &config,
            GroupId::from_slice(&[9; 32]),
            credential,
        )
        .unwrap();
        let bundle = group
            .self_update(&provider, &signer, Default::default())
            .unwrap();
        let wire = bundle.commit().tls_serialize_detached().unwrap();

        // It parses as a protocol message, so only the wire format check can refuse it.
        assert_eq!(
            parse_protocol_message(&wire).unwrap().wire_format(),
            WireFormat::PublicMessage
        );
        assert_eq!(wire_epoch(&wire).unwrap_err().code, ErrorCode::BadInput);
        let alice = device(1);
        let g = crate::create_group(&alice.state, &[0xAB; 32]).unwrap();
        assert_eq!(
            process(&alice.state, &g, &wire).unwrap_err().code,
            ErrorCode::BadInput
        );
    }

    #[test]
    fn tampered_past_epoch_message_is_bad_input_not_wrong_epoch() {
        let ([alice, bob, _], [a2, b2, _]) = trio();
        let msg = encrypt(&alice.state, &a2, b"from epoch two").unwrap();
        let commit = raw_self_update(&alice, &msg.group_state, &[1; 16]);
        let b3 = process(&bob.state, &b2, &commit).unwrap().group_state;

        // Corrupt the AEAD tag/ciphertext of the retained past-epoch message.
        let mut tampered = msg.ciphertext.clone();
        let last = tampered.len() - 1;
        tampered[last] ^= 0x01;
        assert_eq!(
            process(&bob.state, &b3, &tampered).unwrap_err().code,
            ErrorCode::BadInput
        );

        // Control: the untampered past-epoch message still decrypts cleanly.
        let ok = process(&bob.state, &b3, &msg.ciphertext).unwrap();
        match ok.event {
            Event::Message { plaintext, .. } => assert_eq!(plaintext, b"from epoch two"),
            Event::Commit { .. } => panic!("expected application message"),
        }
    }

    #[test]
    fn max_safe_epoch_matches_js_safe_integer_limit() {
        assert_eq!(crate::MAX_SAFE_EPOCH, 9_007_199_254_740_991);
    }
}
