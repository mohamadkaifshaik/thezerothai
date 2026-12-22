//! Deleting the private parts of key packages nobody can use any more.

use dzmls::{
    commit_change, confirm_commit, create_device, create_group, describe, generate_key_packages,
    join_from_welcome, prune_key_packages,
};

fn hashes(state: &[u8]) -> Vec<Vec<u8>> {
    prune_key_packages(state, &[])
        .unwrap()
        .key_packages
        .into_iter()
        .map(|p| p.hash)
        .collect()
}

/// The hash of `package`, found as the one its device holds and `before` did not.
fn new_one(before: &[Vec<u8>], state: &[u8]) -> Vec<u8> {
    let mut new: Vec<_> = hashes(state)
        .into_iter()
        .filter(|h| !before.contains(h))
        .collect();
    assert_eq!(new.len(), 1);
    new.remove(0)
}

#[test]
fn listing_changes_nothing_and_tells_the_last_resort_package() {
    let d = create_device(&[7; 16]).unwrap();
    let none = prune_key_packages(&d.device_state, &[]).unwrap();
    assert!(none.key_packages.is_empty());
    assert_eq!(none.device_state, d.device_state);

    let k = generate_key_packages(&d.device_state, 3, true).unwrap();
    let held = prune_key_packages(&k.device_state, &[]).unwrap();
    assert_eq!(held.device_state, k.device_state);
    assert_eq!(held.key_packages.len(), 4);
    assert_eq!(
        held.key_packages.iter().filter(|p| p.last_resort).count(),
        1
    );
    assert!(held.key_packages.iter().all(|p| p.hash.len() == 32));
}

#[test]
fn deleting_every_package_leaves_the_empty_device() {
    let d = create_device(&[7; 16]).unwrap();
    let k = generate_key_packages(&d.device_state, 20, true).unwrap();
    let left = prune_key_packages(&k.device_state, &hashes(&k.device_state)).unwrap();
    assert!(left.key_packages.is_empty());
    assert_eq!(left.device_state, d.device_state);
    // The device still works.
    assert_eq!(
        generate_key_packages(&left.device_state, 1, false)
            .unwrap()
            .key_packages
            .len(),
        1
    );
}

#[test]
fn a_late_welcome_opens_with_a_kept_package_and_not_with_a_deleted_one() {
    let alice = create_device(&[1; 16]).unwrap().device_state;
    for last_resort in [false, true] {
        let bob = create_device(&[2; 16]).unwrap().device_state;
        let others = generate_key_packages(&bob, 5, true).unwrap().device_state;
        let before = hashes(&others);
        let mine = generate_key_packages(&others, u32::from(!last_resort), last_resort).unwrap();
        let used = new_one(&before, &mine.device_state);

        let group = create_group(&alice, &[9; 16]).unwrap();
        let c = commit_change(&alice, &group, &[mine.key_packages[0].clone()], &[]).unwrap();
        confirm_commit(&alice, &c.group_state).unwrap();
        let welcome = c.welcome.unwrap();

        // All the others go: the welcome made meanwhile still opens.
        let kept = prune_key_packages(&mine.device_state, &before).unwrap();
        assert_eq!(kept.key_packages.len(), 1);
        let joined = join_from_welcome(&kept.device_state, &welcome).unwrap();
        assert_eq!(describe(&joined.group_state).unwrap().members.len(), 2);

        let gone = prune_key_packages(&mine.device_state, &[used]).unwrap();
        assert!(join_from_welcome(&gone.device_state, &welcome).is_err());
    }
}

#[test]
fn unknown_and_repeated_hashes_are_harmless_and_bad_lengths_are_refused() {
    let d = create_device(&[7; 16]).unwrap();
    let k = generate_key_packages(&d.device_state, 2, false).unwrap();
    let one = hashes(&k.device_state).remove(0);
    let left =
        prune_key_packages(&k.device_state, &[one.clone(), one.clone(), vec![0; 32]]).unwrap();
    assert_eq!(left.key_packages.len(), 1);
    let again = prune_key_packages(&left.device_state, &[one]).unwrap();
    assert_eq!(again.device_state, left.device_state);
    for bad in [vec![], vec![0; 16], vec![0; 33]] {
        assert_eq!(
            prune_key_packages(&k.device_state, &[bad])
                .unwrap_err()
                .code
                .as_str(),
            "bad_input"
        );
    }
}

#[test]
fn a_package_used_to_join_is_not_held_any_more_but_the_last_resort_one_is() {
    let alice = create_device(&[1; 16]).unwrap().device_state;
    for (last_resort, left) in [(false, 0), (true, 1)] {
        let bob = create_device(&[2; 16]).unwrap().device_state;
        let k = generate_key_packages(&bob, u32::from(!last_resort), last_resort).unwrap();
        let group = create_group(&alice, &[9; 16]).unwrap();
        let c = commit_change(&alice, &group, &k.key_packages, &[]).unwrap();
        let joined = join_from_welcome(&k.device_state, &c.welcome.unwrap()).unwrap();
        assert_eq!(hashes(&joined.device_state).len(), left);
    }
}

#[test]
fn debug_prints_sizes_only() {
    let d = create_device(&[7; 16]).unwrap();
    let held = prune_key_packages(&d.device_state, &[]).unwrap();
    assert_eq!(
        format!("{held:?}"),
        format!(
            "HeldKeyPackages {{ device_state_len: {}, key_package_count: 0 }}",
            d.device_state.len()
        )
    );
}
