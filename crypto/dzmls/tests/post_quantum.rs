//! The hybrid suite (X25519 + ML-KEM-768): that it is the one on the wire, and that a one-to-one chat and a group chat of
//! the largest size still fit the limits the server, the vault and the app hold these bytes to.

mod common;

use common::{Dev, device, kp};
use dzmls::Event;

/// `keys.MaxKeyPackageBytes` in the backend.
const MAX_KEY_PACKAGE: usize = 4096;
/// `messaging.MaxCommitBytes` and `MaxWelcomeBytes` in the backend, and the engine's own `MAX_WIRE_LEN`.
const MAX_WIRE: usize = 65536;
/// `MaxCommitBytes` before the hybrid suite.
const OLD_MAX_COMMIT: usize = 16384;
/// `kKeyPruneFrom` and `kKeyPackagePoolTarget` in the app.
const KEY_PRUNE_FROM: usize = 256 * 1024;
const POOL_TARGET: u32 = 20;
/// `kDeviceStateSoftLimit` in the app: below it a device still generates a whole batch.
const DEVICE_STATE_SOFT_LIMIT: usize = 720 * 1024;
/// `kDeviceStateHardLimit` in the app: past it a device generates nothing, not even a last-resort package.
const DEVICE_STATE_HARD_LIMIT: usize = 960 * 1024;
/// `MaxGroupDevices` in the backend, `kMaxGroupDevices` in the app.
const MAX_GROUP_DEVICES: u8 = 20;
/// Half of the 1 MiB one sealed vault value may hold.
const MAX_GROUP_STATE: usize = 512 * 1024;

#[test]
fn key_packages_use_the_hybrid_suite() {
    let kp = kp(&mut device(1));
    // version mls10, suite 0x0010, then the init key's length: 1216 bytes as an MLS varint.
    assert_eq!(kp[..6], [0x00, 0x01, 0x00, 0x10, 0x44, 0xC0]);
    assert!(kp.len() <= MAX_KEY_PACKAGE, "{} bytes", kp.len());
}

#[test]
fn welcomes_use_the_hybrid_suite() {
    let alice = device(1);
    let mut bob = device(2);
    let g = dzmls::create_group(&alice.state, &[0xAB; 32]).unwrap();
    let c = dzmls::commit_change(&alice.state, &g, &[kp(&mut bob)], &[]).unwrap();
    // version mls10, wire format mls_welcome, suite 0x0010.
    assert_eq!(
        c.welcome.unwrap()[..6],
        [0x00, 0x01, 0x00, 0x03, 0x00, 0x10]
    );
}

/// A device in the group, with its group state.
struct InGroup {
    dev: Dev,
    group: Vec<u8>,
}

/// Device `from` updates its own keys; everyone else applies the commit. Returns the commit's size.
fn self_update(all: &mut [InGroup], from: usize) -> usize {
    let c = dzmls::self_update(&all[from].dev.state, &all[from].group).unwrap();
    all[from].group = dzmls::confirm_commit(&all[from].dev.state, &c.group_state).unwrap();
    // Each device on its own thread: this is most of the time these tests take.
    std::thread::scope(|scope| {
        for (i, d) in all.iter_mut().enumerate() {
            if i != from {
                scope.spawn(|| {
                    d.group = dzmls::process(&d.dev.state, &d.group, &c.commit)
                        .unwrap()
                        .group_state;
                });
            }
        }
    });
    c.commit.len()
}

#[test]
fn a_ten_device_chat_fits_the_wire_limits() {
    let creator = device(1);
    let mut others: Vec<Dev> = (2..=10).map(device).collect();
    let kps: Vec<Vec<u8>> = others.iter_mut().map(kp).collect();
    let g = dzmls::create_group(&creator.state, &[0xAB; 32]).unwrap();
    let add = dzmls::commit_change(&creator.state, &g, &kps, &[]).unwrap();
    // This is why MaxCommitBytes was raised.
    assert!(add.commit.len() > OLD_MAX_COMMIT, "{}", add.commit.len());
    assert!(add.commit.len() <= MAX_WIRE, "{}", add.commit.len());
    let welcome = add.welcome.unwrap();
    assert!(welcome.len() <= MAX_WIRE, "{}", welcome.len());

    let group = dzmls::confirm_commit(&creator.state, &add.group_state).unwrap();
    let mut all = vec![InGroup {
        dev: creator,
        group,
    }];
    for mut dev in others {
        let j = dzmls::join_from_welcome(&dev.state, &welcome).unwrap();
        dev.state = j.device_state;
        all.push(InGroup {
            dev,
            group: j.group_state,
        });
    }

    // The creator's update goes out while the other nine leaves are still unmerged: its largest case.
    for from in [0, 3, 6, 9] {
        let len = self_update(&mut all, from);
        assert!(len <= MAX_WIRE, "update by {from}: {len} bytes");
    }
    for (i, d) in all.iter().enumerate() {
        assert!(
            d.group.len() <= MAX_GROUP_STATE,
            "{i}: {} bytes",
            d.group.len()
        );
    }

    let gone = all[9].dev.id.clone();
    let c = dzmls::commit_change(&all[0].dev.state, &all[0].group, &[], &[gone]).unwrap();
    assert!(c.commit.len() <= MAX_WIRE, "removal: {}", c.commit.len());
    let sender = dzmls::confirm_commit(&all[0].dev.state, &c.group_state).unwrap();
    let sent = dzmls::encrypt(&all[0].dev.state, &sender, b"still talking").unwrap();
    for d in &all[1..9] {
        let g = dzmls::process(&d.dev.state, &d.group, &c.commit)
            .unwrap()
            .group_state;
        let p = dzmls::process(&d.dev.state, &g, &sent.ciphertext).unwrap();
        assert!(
            matches!(p.event, Event::Message { plaintext, .. } if plaintext == b"still talking")
        );
    }
}

/// The group cap: every way to reach [`MAX_GROUP_DEVICES`] fits. The largest welcome is the one to a group whose members
/// have all updated their keys, since each update fills in keys of the tree that a fresh group leaves out.
#[test]
fn a_full_group_fits_the_wire_limits() {
    let creator = device(1);
    let mut others: Vec<Dev> = (2..=MAX_GROUP_DEVICES).map(device).collect();
    let kps: Vec<Vec<u8>> = others.iter_mut().map(kp).collect();
    let g = dzmls::create_group(&creator.state, &[0xAB; 32]).unwrap();
    let fits = |what: &str, bytes: &[u8]| {
        assert!(bytes.len() <= MAX_WIRE, "{what}: {} bytes", bytes.len());
    };

    // All at once: a new group, and a reset.
    let whole = dzmls::commit_change(&creator.state, &g, &kps, &[]).unwrap();
    fits("the commit of a whole group", &whole.commit);
    fits("the welcome of a whole group", &whole.welcome.unwrap());

    // All but one, who comes last.
    let last = others.pop().unwrap();
    let (last_kp, kps) = kps.split_last().unwrap();
    let add = dzmls::commit_change(&creator.state, &g, kps, &[]).unwrap();
    let welcome = add.welcome.unwrap();
    let group = dzmls::confirm_commit(&creator.state, &add.group_state).unwrap();
    let mut all = vec![InGroup {
        dev: creator,
        group,
    }];
    for mut dev in others {
        let j = dzmls::join_from_welcome(&dev.state, &welcome).unwrap();
        dev.state = j.device_state;
        all.push(InGroup {
            dev,
            group: j.group_state,
        });
    }
    for from in 0..all.len() {
        let len = self_update(&mut all, from);
        assert!(len <= MAX_WIRE, "update by {from}: {len} bytes");
    }

    let add = dzmls::commit_change(
        &all[0].dev.state,
        &all[0].group,
        std::slice::from_ref(last_kp),
        &[],
    )
    .unwrap();
    fits("the commit of the last device", &add.commit);
    let welcome = add.welcome.unwrap();
    fits("the welcome of the last device", &welcome);
    let sender = dzmls::confirm_commit(&all[0].dev.state, &add.group_state).unwrap();
    let joined = dzmls::join_from_welcome(&last.state, &welcome).unwrap();
    assert_eq!(
        dzmls::describe(&joined.group_state).unwrap().members.len(),
        usize::from(MAX_GROUP_DEVICES)
    );
    // Sealed as one value, with room for a commit of its own.
    assert!(
        add.group_state.len() < dzmls::MAX_SEAL_PLAINTEXT * 3 / 4,
        "{} bytes",
        add.group_state.len()
    );

    let sent = dzmls::encrypt(&all[0].dev.state, &sender, b"all twenty").unwrap();
    let read = |device: &[u8], group: &[u8]| {
        let p = dzmls::process(device, group, &sent.ciphertext).unwrap();
        assert!(matches!(p.event, Event::Message { plaintext, .. } if plaintext == b"all twenty"));
    };
    read(&joined.device_state, &joined.group_state);
    for d in &all[1..] {
        let g = dzmls::process(&d.dev.state, &d.group, &add.commit)
            .unwrap()
            .group_state;
        read(&d.dev.state, &g);
    }
}

#[test]
fn a_full_pool_stays_below_the_prune_point() {
    let d = device(1);
    let k = dzmls::generate_key_packages(&d.state, POOL_TARGET, true).unwrap();
    assert!(
        k.device_state.len() < KEY_PRUNE_FROM,
        "{} bytes",
        k.device_state.len()
    );
    // A batch added just under the soft limit must not jump past the hard one, where the device would get no
    // last-resort package either; and the hard limit must fit the seal, or it could not save its state.
    let batch = k.device_state.len() - d.state.len();
    assert!(
        DEVICE_STATE_SOFT_LIMIT + batch < DEVICE_STATE_HARD_LIMIT,
        "{batch} bytes"
    );
    const { assert!(DEVICE_STATE_HARD_LIMIT < dzmls::MAX_SEAL_PLAINTEXT) };
}
