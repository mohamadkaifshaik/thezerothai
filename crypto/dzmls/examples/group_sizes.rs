//! What a group costs by its size: `cargo run --release --example group_sizes`.
//!
//! One line per number of devices: the bytes on the wire and in the vault, and the time of each step on this machine.
//! A dash means the Welcome is over the 64 KiB limit. The plan for larger groups (docs/audits/messages-larger-groups-2026-12-22.md) quotes a run.

use std::time::Instant;

struct Dev {
    state: Vec<u8>,
    kp: Vec<u8>,
}

fn device(n: usize) -> Dev {
    let mut id = [0u8; 16];
    id[..8].copy_from_slice(&(n as u64 + 1).to_be_bytes());
    let d = dzmls::create_device(&id).unwrap();
    let k = dzmls::generate_key_packages(&d.device_state, 1, false).unwrap();
    Dev {
        state: k.device_state,
        kp: k.key_packages.into_iter().next().unwrap(),
    }
}

fn timed<T>(f: impl FnOnce() -> T) -> (T, f64) {
    let t = Instant::now();
    let r = f();
    (r, t.elapsed().as_secs_f64() * 1000.0)
}

fn main() {
    println!(
        "devices | commit KiB | welcome KiB | group state KiB | add all ms | join ms | send ms | read ms | update ms | update KiB"
    );
    for total in [2usize, 4, 10, 32, 64, 100, 128, 160, 256, 320] {
        let devs: Vec<Dev> = (0..total).map(device).collect();
        let (owner, rest) = devs.split_first().unwrap();
        let mut group = dzmls::create_group(&owner.state, b"size-of-a-group-").unwrap();
        // The engine takes at most 100 at once, so a larger group is made in steps; the last one is measured.
        let mut last = (0.0, 0usize, 0usize, Vec::new());
        for part in rest.chunks(50) {
            let kps: Vec<Vec<u8>> = part.iter().map(|d| d.kp.clone()).collect();
            let (c, ms) = timed(|| dzmls::commit_change(&owner.state, &group, &kps, &[]).unwrap());
            let welcome = c.welcome.unwrap();
            last = (ms, c.commit.len(), welcome.len(), welcome);
            group = dzmls::confirm_commit(&owner.state, &c.group_state).unwrap();
        }
        let newest = devs.last().unwrap();
        // The engine refuses a Welcome over 64 KiB, so nobody can join a group this large in one step: no join or read.
        let (joined, join) = timed(|| dzmls::join_from_welcome(&newest.state, &last.3));
        assert_eq!(joined.is_ok(), last.3.len() <= 65536);
        let (sent, send) = timed(|| dzmls::encrypt(&owner.state, &group, &[7u8; 512]).unwrap());
        let (join, read) = match &joined {
            Ok(j) => {
                let (_, read) = timed(|| {
                    dzmls::process(&j.device_state, &j.group_state, &sent.ciphertext).unwrap()
                });
                (format!("{join:.1}"), format!("{read:.1}"))
            }
            Err(_) => ("-".into(), "-".into()),
        };
        let (up, update) = timed(|| dzmls::self_update(&owner.state, &sent.group_state).unwrap());
        let k = |n: usize| n as f64 / 1024.0;
        println!(
            "{total:7} | {:10.1} | {:11.1} | {:15.1} | {:10.1} | {join:>7} | {send:7.1} | {read:>7} | {update:9.1} | {:10.1}",
            k(last.1),
            k(last.2),
            k(group.len()),
            last.0,
            k(up.commit.len()),
        );
    }
}
