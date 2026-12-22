//! What a device does with a commit it cannot apply (audit R1): every bad commit is refused with a stable code that is
//! never `internal` (which callers retry), the caller's state stays usable, and the group's own next commit still
//! applies from it.

mod common;

use common::{Dev, device, kp};
use dzmls::{Event, MlsError};

fn gid(n: u8) -> Vec<u8> {
    vec![n; 32]
}

/// `creator` creates a group and adds `others` in one commit; everyone joins. Creator's state first, all at epoch 1.
fn group_of(creator: &Dev, others: &mut [&mut Dev], group_id: &[u8]) -> Vec<Vec<u8>> {
    let g = dzmls::create_group(&creator.state, group_id).unwrap();
    let kps: Vec<Vec<u8>> = others.iter_mut().map(|d| kp(d)).collect();
    let c = dzmls::commit_change(&creator.state, &g, &kps, &[]).unwrap();
    let welcome = c.welcome.unwrap();
    let mut states = vec![dzmls::confirm_commit(&creator.state, &c.group_state).unwrap()];
    for d in others.iter_mut() {
        let j = dzmls::join_from_welcome(&d.state, &welcome).unwrap();
        d.state = j.device_state;
        states.push(j.group_state);
    }
    states
}

fn code<T>(r: Result<T, MlsError>) -> &'static str {
    match r {
        Ok(_) => panic!("expected an error"),
        Err(e) => e.code.as_str(),
    }
}

/// `state` still processes `good`, the commit the group really made at its epoch.
fn still_applies(dev: &Dev, state: &[u8], good: &[u8], epoch: u64) {
    match dzmls::process(&dev.state, state, good).unwrap().event {
        Event::Commit { epoch: e, .. } => assert_eq!(e, epoch),
        Event::Message { .. } => panic!("expected a commit"),
    }
}

/// Offsets of the parts of an MLSMessage holding a PrivateMessage with a 32-byte group id: version (0), wire format (2),
/// group id length (4) and bytes (5), epoch (37), content type (45).
const EPOCH_AT: usize = 37;
const CONTENT_TYPE_AT: usize = 45;

#[test]
fn junk_commits_are_bad_input_and_the_real_commit_still_applies() {
    let alice = device(1);
    let mut bob = device(2);
    let s = group_of(&alice, &mut [&mut bob], &gid(7));
    let good = dzmls::self_update(&alice.state, &s[0]).unwrap().commit;

    let mut junk: Vec<Vec<u8>> = vec![
        vec![],
        b"not a commit".to_vec(),
        vec![0; 1024],
        vec![0xff; 65_536],
        vec![0; 65_537],
    ];
    junk.push(good[..good.len() - 1].to_vec());
    junk.push([good.as_slice(), &[0]].concat());
    for bad in &junk {
        assert_eq!(
            code(dzmls::process(&bob.state, &s[1], bad)),
            "bad_input",
            "{} bytes",
            bad.len()
        );
    }
    still_applies(&bob, &s[1], &good, 2);
}

/// The shape a server can check is right (header, group, epoch, content type) and the encrypted part is not: one flipped
/// byte anywhere after the header.
#[test]
fn a_well_framed_commit_with_a_damaged_body_is_refused_and_changes_nothing() {
    let alice = device(1);
    let mut bob = device(2);
    let s = group_of(&alice, &mut [&mut bob], &gid(7));
    let good = dzmls::self_update(&alice.state, &s[0]).unwrap().commit;
    assert_eq!(good[CONTENT_TYPE_AT], 3, "the test's idea of the header");
    assert_eq!(dzmls::wire_epoch(&good).unwrap(), 1);

    for at in [
        good.len() - 1,
        good.len() / 2,
        good.len() - 40,
        CONTENT_TYPE_AT + 4,
    ] {
        let mut bad = good.clone();
        bad[at] ^= 1;
        let got = code(dzmls::process(&bob.state, &s[1], &bad));
        assert_ne!(
            got, "internal",
            "byte {at}: a bad commit must not look like a temporary failure"
        );
        assert_eq!(got, "bad_input", "byte {at}");
    }
    still_applies(&bob, &s[1], &good, 2);
}

#[test]
fn a_commit_of_another_epoch_is_wrong_epoch() {
    let alice = device(1);
    let mut bob = device(2);
    let s = group_of(&alice, &mut [&mut bob], &gid(7));
    let first = dzmls::self_update(&alice.state, &s[0]).unwrap();
    let a2 = dzmls::confirm_commit(&alice.state, &first.group_state).unwrap();
    let second = dzmls::self_update(&alice.state, &a2).unwrap().commit;

    // The next one before this one: later. A header rewritten to claim that epoch: the same.
    assert_eq!(
        code(dzmls::process(&bob.state, &s[1], &second)),
        "wrong_epoch"
    );
    let mut claims_later = first.commit.clone();
    claims_later[EPOCH_AT + 7] = 9;
    assert_eq!(
        code(dzmls::process(&bob.state, &s[1], &claims_later)),
        "wrong_epoch"
    );
    // And a header rewritten to claim the current epoch does not make the later commit apply: the epoch is authenticated.
    let mut claims_now = second.clone();
    claims_now[EPOCH_AT + 7] = 1;
    assert_eq!(
        code(dzmls::process(&bob.state, &s[1], &claims_now)),
        "bad_input"
    );
    still_applies(&bob, &s[1], &first.commit, 2);
}

#[test]
fn a_commit_of_another_group_is_bad_input() {
    let alice = device(1);
    let mut bob = device(2);
    let s = group_of(&alice, &mut [&mut bob], &gid(7));
    let other = group_of(&alice, &mut [&mut bob], &gid(8));
    let foreign = dzmls::self_update(&alice.state, &other[0]).unwrap().commit;
    assert_eq!(
        code(dzmls::process(&bob.state, &s[1], &foreign)),
        "bad_input"
    );
    // The other group's commit under this group's id: the group id is authenticated too.
    let mut renamed = foreign.clone();
    renamed[5..EPOCH_AT].copy_from_slice(&gid(7));
    assert_eq!(
        code(dzmls::process(&bob.state, &s[1], &renamed)),
        "bad_input"
    );
}

/// An application message stored as a commit: this engine opens it as a message, never as a commit, so a caller that
/// expects a commit can tell.
#[test]
fn an_application_message_is_never_reported_as_a_commit() {
    let alice = device(1);
    let mut bob = device(2);
    let s = group_of(&alice, &mut [&mut bob], &gid(7));
    let mut wire = dzmls::encrypt(&alice.state, &s[0], b"hello")
        .unwrap()
        .ciphertext;
    assert!(matches!(
        dzmls::process(&bob.state, &s[1], &wire).unwrap().event,
        Event::Message { .. }
    ));
    // With its header rewritten to say "commit", it is refused.
    wire[CONTENT_TYPE_AT] = 3;
    assert_eq!(code(dzmls::process(&bob.state, &s[1], &wire)), "bad_input");
}

/// A commit by someone whose device the group never had, and one by a device that was removed: neither moves the group.
#[test]
fn a_commit_from_outside_the_group_is_refused() {
    let alice = device(1);
    let mut bob = device(2);
    let mut carol = device(3);
    let s = group_of(&alice, &mut [&mut bob, &mut carol], &gid(7));
    let removal =
        dzmls::commit_change(&alice.state, &s[0], &[], std::slice::from_ref(&carol.id)).unwrap();
    let b2 = dzmls::process(&bob.state, &s[1], &removal.commit)
        .unwrap()
        .group_state;
    // Carol, removed, still builds on the old epoch.
    let late = dzmls::self_update(&carol.state, &s[2]).unwrap().commit;
    assert_ne!(code(dzmls::process(&bob.state, &b2, &late)), "internal");
    assert_eq!(dzmls::describe(&b2).unwrap().epoch, 2);

    // An outsider's own group under the same id.
    let mallory = device(4);
    let mut friend = device(5);
    let m = group_of(&mallory, &mut [&mut friend], &gid(7));
    let forged = dzmls::self_update(&mallory.state, &m[0]).unwrap().commit;
    assert_eq!(
        code(dzmls::process(&bob.state, &s[1], &forged)),
        "bad_input"
    );
}
