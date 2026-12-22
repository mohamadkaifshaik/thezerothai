//! Hand-written, single-threaded wasm-bindgen binding over `dzmls`: one exported free function per `dzmls`
//! function, nothing else. No state lives here; the worker (`app/web/mls_worker.js`) holds none either.
//!
//! Bytes cross as `Uint8Array`. Results are plain JS objects whose field names are the Rust struct fields in
//! camelCase; `u64` epochs are JS numbers (exact below 2^53). A failure is thrown as a plain object
//! `{ code, message }`, where `code` is `ErrorCode::as_str()`. Messages carry codes and sizes only.
//!
//! Callers must serialize calls: see `dzmls`.

use dzmls::{Event, MlsError, Party};
use js_sys::{Array, Object, Reflect, Uint8Array};
use wasm_bindgen::prelude::*;
use zeroize::{Zeroize, Zeroizing};

fn bytes(b: &[u8]) -> JsValue {
    Uint8Array::from(b).into()
}

/// Copies secret bytes into a JS `Uint8Array` and immediately wipes the WASM linear-memory copy.
fn secret_bytes(mut b: Vec<u8>) -> JsValue {
    let out: JsValue = Uint8Array::from(b.as_slice()).into();
    b.zeroize();
    out
}

fn bytes_list(items: &[Vec<u8>]) -> JsValue {
    items.iter().map(|b| bytes(b)).collect::<Array>().into()
}

fn num(n: u64) -> Result<JsValue, JsValue> {
    if n > dzmls::MAX_SAFE_EPOCH {
        return Err(bad_input("epoch out of range"));
    }
    Ok(JsValue::from_f64(n as f64))
}

fn object(fields: &[(&str, JsValue)]) -> JsValue {
    let o = Object::new();
    for (k, v) in fields {
        // Setting a data property on a fresh plain object cannot fail.
        let _ = Reflect::set(&o, &JsValue::from_str(k), v);
    }
    o.into()
}

fn js_error(code: &str, message: &str) -> JsValue {
    object(&[
        ("code", JsValue::from_str(code)),
        ("message", JsValue::from_str(message)),
    ])
}

fn fail(e: MlsError) -> JsValue {
    js_error(e.code.as_str(), &e.message)
}

fn bad_input(message: &str) -> JsValue {
    js_error("bad_input", message)
}

fn field(v: &JsValue, name: &str) -> Result<JsValue, JsValue> {
    Reflect::get(v, &JsValue::from_str(name)).map_err(|_| bad_input("argument is not an object"))
}

fn to_bytes(v: &JsValue) -> Result<Vec<u8>, JsValue> {
    v.dyn_ref::<Uint8Array>()
        .map(Uint8Array::to_vec)
        .ok_or_else(|| bad_input("expected a Uint8Array"))
}

fn to_bytes_list(v: &JsValue) -> Result<Vec<Vec<u8>>, JsValue> {
    let array = v
        .dyn_ref::<Array>()
        .ok_or_else(|| bad_input("expected an array of Uint8Array"))?;
    array.iter().map(|item| to_bytes(&item)).collect()
}

fn party(v: &JsValue) -> Result<Party, JsValue> {
    Ok(Party {
        user_id: to_bytes(&field(v, "userId")?)?,
        device_keys: to_bytes_list(&field(v, "deviceKeys")?)?,
    })
}

fn members(list: &[dzmls::Member]) -> JsValue {
    list.iter()
        .map(|m| {
            object(&[
                ("deviceId", bytes(&m.device_id)),
                ("signaturePublicKey", bytes(&m.signature_public_key)),
            ])
        })
        .collect::<Array>()
        .into()
}

/// `{ deviceState, signaturePublicKey }`
#[wasm_bindgen(js_name = createDevice)]
pub fn create_device(device_id: &[u8]) -> Result<JsValue, JsValue> {
    let d = dzmls::create_device(device_id).map_err(fail)?;
    Ok(object(&[
        ("deviceState", secret_bytes(d.device_state)),
        ("signaturePublicKey", bytes(&d.signature_public_key)),
    ]))
}

/// `{ deviceState, keyPackages: Uint8Array[] }`
#[wasm_bindgen(js_name = generateKeyPackages)]
pub fn generate_key_packages(
    device_state: Vec<u8>,
    count: u32,
    last_resort: bool,
) -> Result<JsValue, JsValue> {
    let device_state = Zeroizing::new(device_state);
    let k = dzmls::generate_key_packages(&device_state, count, last_resort).map_err(fail)?;
    Ok(object(&[
        ("deviceState", secret_bytes(k.device_state)),
        ("keyPackages", bytes_list(&k.key_packages)),
    ]))
}

/// `{ deviceState, keyPackages: { hash, lastResort }[] }`: the device without the packages named in `delete` (an array
/// of 32-byte hashes, may be empty) and the ones left.
#[wasm_bindgen(js_name = pruneKeyPackages)]
pub fn prune_key_packages(device_state: Vec<u8>, delete: &JsValue) -> Result<JsValue, JsValue> {
    let device_state = Zeroizing::new(device_state);
    let h = dzmls::prune_key_packages(&device_state, &to_bytes_list(delete)?).map_err(fail)?;
    let held: Array = h
        .key_packages
        .iter()
        .map(|p| {
            object(&[
                ("hash", bytes(&p.hash)),
                ("lastResort", JsValue::from_bool(p.last_resort)),
            ])
        })
        .collect();
    Ok(object(&[
        ("deviceState", secret_bytes(h.device_state)),
        ("keyPackages", held.into()),
    ]))
}

/// `{ deviceId, signaturePublicKey }` of a key package, after full validation. Any failure throws `bad_input`.
#[wasm_bindgen(js_name = inspectKeyPackage)]
pub fn inspect_key_package(key_package: &[u8]) -> Result<JsValue, JsValue> {
    let i = dzmls::inspect_key_package(key_package).map_err(fail)?;
    Ok(object(&[
        ("deviceId", bytes(&i.device_id)),
        ("signaturePublicKey", bytes(&i.signature_public_key)),
    ]))
}

/// `{ groupState }`
#[wasm_bindgen(js_name = createGroup)]
pub fn create_group(device_state: Vec<u8>, group_id: &[u8]) -> Result<JsValue, JsValue> {
    let device_state = Zeroizing::new(device_state);
    let g = dzmls::create_group(&device_state, group_id).map_err(fail)?;
    Ok(object(&[("groupState", secret_bytes(g))]))
}

/// `{ groupState, commit, welcome: Uint8Array | null, epoch }`
#[wasm_bindgen(js_name = commitChange)]
pub fn commit_change(
    device_state: Vec<u8>,
    group_state: Vec<u8>,
    add_key_packages: &JsValue,
    remove_device_ids: &JsValue,
) -> Result<JsValue, JsValue> {
    let device_state = Zeroizing::new(device_state);
    let group_state = Zeroizing::new(group_state);
    let adds = to_bytes_list(add_key_packages)?;
    let removes = to_bytes_list(remove_device_ids)?;
    let c = dzmls::commit_change(&device_state, &group_state, &adds, &removes).map_err(fail)?;
    commit_object(c)
}

/// `{ groupState, commit, welcome: null, epoch }`, the same shape as `commitChange`.
#[wasm_bindgen(js_name = selfUpdate)]
pub fn self_update(device_state: Vec<u8>, group_state: Vec<u8>) -> Result<JsValue, JsValue> {
    let device_state = Zeroizing::new(device_state);
    let group_state = Zeroizing::new(group_state);
    let c = dzmls::self_update(&device_state, &group_state).map_err(fail)?;
    commit_object(c)
}

fn commit_object(c: dzmls::Commit) -> Result<JsValue, JsValue> {
    let mut group_state = Zeroizing::new(c.group_state);
    let epoch = num(c.epoch)?;
    Ok(object(&[
        (
            "groupState",
            secret_bytes(std::mem::take(&mut *group_state)),
        ),
        ("commit", bytes(&c.commit)),
        ("welcome", c.welcome.as_deref().map_or(JsValue::NULL, bytes)),
        ("epoch", epoch),
    ]))
}

/// `{ groupState }`
#[wasm_bindgen(js_name = confirmCommit)]
pub fn confirm_commit(device_state: Vec<u8>, group_state: Vec<u8>) -> Result<JsValue, JsValue> {
    let device_state = Zeroizing::new(device_state);
    let group_state = Zeroizing::new(group_state);
    let g = dzmls::confirm_commit(&device_state, &group_state).map_err(fail)?;
    Ok(object(&[("groupState", secret_bytes(g))]))
}

/// `{ groupState }`
#[wasm_bindgen(js_name = discardCommit)]
pub fn discard_commit(device_state: Vec<u8>, group_state: Vec<u8>) -> Result<JsValue, JsValue> {
    let device_state = Zeroizing::new(device_state);
    let group_state = Zeroizing::new(group_state);
    let g = dzmls::discard_commit(&device_state, &group_state).map_err(fail)?;
    Ok(object(&[("groupState", secret_bytes(g))]))
}

/// `{ deviceState, groupState, groupId, epoch }`
#[wasm_bindgen(js_name = joinFromWelcome)]
pub fn join_from_welcome(device_state: Vec<u8>, welcome: &[u8]) -> Result<JsValue, JsValue> {
    let device_state = Zeroizing::new(device_state);
    let j = dzmls::join_from_welcome(&device_state, welcome).map_err(fail)?;
    let mut out_device = Zeroizing::new(j.device_state);
    let mut out_group = Zeroizing::new(j.group_state);
    let epoch = num(j.epoch)?;
    Ok(object(&[
        (
            "deviceState",
            secret_bytes(std::mem::take(&mut *out_device)),
        ),
        ("groupState", secret_bytes(std::mem::take(&mut *out_group))),
        ("groupId", bytes(&j.group_id)),
        ("epoch", epoch),
    ]))
}

/// `{ groupState, ciphertext, epoch }`
#[wasm_bindgen]
pub fn encrypt(
    device_state: Vec<u8>,
    group_state: Vec<u8>,
    plaintext: Vec<u8>,
) -> Result<JsValue, JsValue> {
    let device_state = Zeroizing::new(device_state);
    let group_state = Zeroizing::new(group_state);
    let plaintext = Zeroizing::new(plaintext);
    let e = dzmls::encrypt(&device_state, &group_state, &plaintext).map_err(fail)?;
    let mut out_group = Zeroizing::new(e.group_state);
    let epoch = num(e.epoch)?;
    Ok(object(&[
        ("groupState", secret_bytes(std::mem::take(&mut *out_group))),
        ("ciphertext", bytes(&e.ciphertext)),
        ("epoch", epoch),
    ]))
}

/// `{ groupState, event }` where `event` is `{ kind: "message", plaintext, senderDeviceId }` or
/// `{ kind: "commit", epoch, committerDeviceId, added, addedSignatureKeys, removed, selfRemoved }`
/// (`addedSignatureKeys` is parallel to `added`). An own message or commit throws `{ code: "own_leaf" }`, which is
/// not authenticated (see `dzmls::ErrorCode::OwnLeaf`).
#[wasm_bindgen]
pub fn process(
    device_state: Vec<u8>,
    group_state: Vec<u8>,
    wire: &[u8],
) -> Result<JsValue, JsValue> {
    let device_state = Zeroizing::new(device_state);
    let group_state = Zeroizing::new(group_state);
    let p = dzmls::process(&device_state, &group_state, wire).map_err(fail)?;
    let mut out_group = Zeroizing::new(p.group_state);
    let event = match p.event {
        Event::Message {
            plaintext,
            sender_device_id,
        } => object(&[
            ("kind", JsValue::from_str("message")),
            ("plaintext", secret_bytes(plaintext)),
            ("senderDeviceId", bytes(&sender_device_id)),
        ]),
        Event::Commit {
            epoch,
            committer_device_id,
            added,
            added_signature_keys,
            removed,
            self_removed,
        } => object(&[
            ("kind", JsValue::from_str("commit")),
            ("epoch", num(epoch)?),
            ("committerDeviceId", bytes(&committer_device_id)),
            ("added", bytes_list(&added)),
            ("addedSignatureKeys", bytes_list(&added_signature_keys)),
            ("removed", bytes_list(&removed)),
            ("selfRemoved", JsValue::from_bool(self_removed)),
        ]),
    };
    Ok(object(&[
        ("groupState", secret_bytes(std::mem::take(&mut *out_group))),
        ("event", event),
    ]))
}

/// `{ groupId, epoch, members: { deviceId, signaturePublicKey }[], hasPendingCommit }`
#[wasm_bindgen]
pub fn describe(group_state: Vec<u8>) -> Result<JsValue, JsValue> {
    let group_state = Zeroizing::new(group_state);
    let g = dzmls::describe(&group_state).map_err(fail)?;
    Ok(object(&[
        ("groupId", bytes(&g.group_id)),
        ("epoch", num(g.epoch)?),
        ("members", members(&g.members)),
        ("hasPendingCommit", JsValue::from_bool(g.has_pending_commit)),
    ]))
}

/// `{ epoch }`
#[wasm_bindgen(js_name = wireEpoch)]
pub fn wire_epoch(wire: &[u8]) -> Result<JsValue, JsValue> {
    let epoch = dzmls::wire_epoch(wire).map_err(fail)?;
    Ok(object(&[("epoch", num(epoch)?)]))
}

/// `a` and `b` are `{ userId: Uint8Array, deviceKeys: Uint8Array[] }`. Returns `{ code }`.
#[wasm_bindgen(js_name = securityCode)]
pub fn security_code(a: &JsValue, b: &JsValue) -> Result<JsValue, JsValue> {
    let code = dzmls::security_code(&party(a)?, &party(b)?).map_err(fail)?;
    Ok(object(&[("code", JsValue::from_str(&code))]))
}

/// `{ signature }`: this device's 64-byte Ed25519 approval of another device of the same user (the new-device hold).
#[wasm_bindgen(js_name = approveDevice)]
pub fn approve_device(
    device_state: Vec<u8>,
    approved_device_id: &[u8],
    approved_signature_key: &[u8],
) -> Result<JsValue, JsValue> {
    let device_state = Zeroizing::new(device_state);
    let signature =
        dzmls::approve_device(&device_state, approved_device_id, approved_signature_key)
            .map_err(fail)?;
    Ok(object(&[("signature", bytes(&signature))]))
}

/// `{ sealed }`: `nonce (12) || ciphertext || tag (16)` under a 32-byte key (AES-256-GCM, local storage).
#[wasm_bindgen]
pub fn seal(key: Vec<u8>, aad: &[u8], plaintext: Vec<u8>) -> Result<JsValue, JsValue> {
    let key = Zeroizing::new(key);
    let plaintext = Zeroizing::new(plaintext);
    let sealed = dzmls::seal(&key, aad, &plaintext).map_err(fail)?;
    Ok(object(&[("sealed", bytes(&sealed))]))
}

/// `{ plaintext }`. A wrong key, wrong aad or altered bytes throw `bad_input`.
#[wasm_bindgen]
pub fn open(key: Vec<u8>, aad: &[u8], sealed: &[u8]) -> Result<JsValue, JsValue> {
    let key = Zeroizing::new(key);
    let plaintext = dzmls::open(&key, aad, sealed).map_err(fail)?;
    Ok(object(&[("plaintext", secret_bytes(plaintext))]))
}

/// `{ bytes }`: `length` (1 to 64) random bytes.
#[wasm_bindgen(js_name = randomBytes)]
pub fn random_bytes(length: u32) -> Result<JsValue, JsValue> {
    let b = dzmls::random_bytes(length).map_err(fail)?;
    Ok(object(&[("bytes", secret_bytes(b))]))
}

#[cfg(all(test, target_arch = "wasm32"))]
mod tests {
    use super::*;
    use wasm_bindgen_test::*;

    #[wasm_bindgen_test]
    fn num_enforces_max_safe_epoch() {
        assert_eq!(
            num(dzmls::MAX_SAFE_EPOCH).unwrap().as_f64().unwrap() as u64,
            dzmls::MAX_SAFE_EPOCH
        );
        let err = num(dzmls::MAX_SAFE_EPOCH + 1).expect_err("epoch above 2^53 - 1 must fail");
        let code = Reflect::get(&err, &JsValue::from_str("code"))
            .unwrap()
            .as_string()
            .unwrap();
        assert_eq!(code, "bad_input");
    }
}
