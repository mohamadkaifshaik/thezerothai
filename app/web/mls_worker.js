// Web Worker around the MLS core (crypto/dzmls_web, built by scripts/crypto/build-web.sh into mls/).
// Holds no state between requests: every op takes the device/group blobs as arguments and returns new ones.
// Never logs or echoes arguments or results.
//
// Protocol (see crypto/dzmls_web/src/lib.rs for result shapes):
//   first message after load : { ready: true } | { ready: false, message }
//   request                  : { id: number, op: string, args: object }   // byte values are Uint8Array
//   response                 : { id, ok: true, result: object }
//                            | { id, ok: false, code: string, message: string }
// Every Uint8Array in a response is transferred, not copied.
// Ops and their args (see `ops` below): createDevice { deviceId }; generateKeyPackages { deviceState, count,
// lastResort }; pruneKeyPackages { deviceState, delete: hashes } -> { deviceState, keyPackages: { hash, lastResort }[] };
// inspectKeyPackage { keyPackage } -> { deviceId, signaturePublicKey }; createGroup { deviceState, groupId }; commitChange { deviceState, groupState, addKeyPackages,
// removeDeviceIds }; selfUpdate { deviceState, groupState } (same result shape as commitChange, welcome null);
// confirmCommit / discardCommit { deviceState, groupState }; joinFromWelcome { deviceState, welcome };
// encrypt { deviceState, groupState, plaintext }; process { deviceState, groupState, wire }; describe { groupState };
// wireEpoch { wire }; securityCode { a, b }; approveDevice { deviceState, approvedDeviceId, approvedSignatureKey }
// -> { signature }.
// Local-storage sealing (AES-256-GCM, not MLS): seal { key, aad, plaintext } -> { sealed }, where sealed is
// nonce (12) || ciphertext || tag (16); open { key, aad, sealed } -> { plaintext }; randomBytes { length } -> { bytes }
// (length 1 to 64). Keys and plaintext are never logged; failures carry codes and sizes only.
'use strict';

importScripts('mls/dzmls_web.js');

// op name -> (args) => result. Argument names are camelCase, one binding function per dzmls function.
const ops = {
  createDevice: (a) => wasm_bindgen.createDevice(a.deviceId),
  generateKeyPackages: (a) =>
    wasm_bindgen.generateKeyPackages(a.deviceState, a.count, a.lastResort),
  pruneKeyPackages: (a) => wasm_bindgen.pruneKeyPackages(a.deviceState, a.delete),
  inspectKeyPackage: (a) => wasm_bindgen.inspectKeyPackage(a.keyPackage),
  createGroup: (a) => wasm_bindgen.createGroup(a.deviceState, a.groupId),
  commitChange: (a) =>
    wasm_bindgen.commitChange(a.deviceState, a.groupState, a.addKeyPackages, a.removeDeviceIds),
  selfUpdate: (a) => wasm_bindgen.selfUpdate(a.deviceState, a.groupState),
  confirmCommit: (a) => wasm_bindgen.confirmCommit(a.deviceState, a.groupState),
  discardCommit: (a) => wasm_bindgen.discardCommit(a.deviceState, a.groupState),
  joinFromWelcome: (a) => wasm_bindgen.joinFromWelcome(a.deviceState, a.welcome),
  encrypt: (a) => wasm_bindgen.encrypt(a.deviceState, a.groupState, a.plaintext),
  process: (a) => wasm_bindgen.process(a.deviceState, a.groupState, a.wire),
  describe: (a) => wasm_bindgen.describe(a.groupState),
  wireEpoch: (a) => wasm_bindgen.wireEpoch(a.wire),
  securityCode: (a) => wasm_bindgen.securityCode(a.a, a.b),
  approveDevice: (a) =>
    wasm_bindgen.approveDevice(a.deviceState, a.approvedDeviceId, a.approvedSignatureKey),
  seal: (a) => wasm_bindgen.seal(a.key, a.aad, a.plaintext),
  open: (a) => wasm_bindgen.open(a.key, a.aad, a.sealed),
  randomBytes: (a) => wasm_bindgen.randomBytes(a.length),
};

// Every Uint8Array reachable from a result, so its buffer can be transferred.
// Deduplicated via a Set so shared ArrayBuffers never trigger DataCloneError.
function collectBuffers(value, out) {
  if (value instanceof Uint8Array) {
    out.add(value.buffer);
  } else if (Array.isArray(value)) {
    for (const item of value) collectBuffers(item, out);
  } else if (value !== null && typeof value === 'object') {
    for (const key of Object.keys(value)) collectBuffers(value[key], out);
  }
  return out;
}

const ready = wasm_bindgen({ module_or_path: 'mls/dzmls_web_bg.wasm' }).then(
  () => {
    self.postMessage({ ready: true });
  },
  (e) => {
    self.postMessage({ ready: false, message: 'mls module failed to load' });
    throw e;
  },
);

// The core's error codes (crypto/dzmls ErrorCode::as_str). Only an error carrying one of them keeps its message (the
// core's fixed text with sizes); anything else (a wasm trap, a glue TypeError, anything unexpected) is answered with
// `internal` and a fixed text, never its own message or string form.
const coreCodes = new Set([
  'bad_input',
  'corrupt_state',
  'wrong_epoch',
  'evicted',
  'pending_commit',
  'no_pending_commit',
  'duplicate',
  'own_leaf',
  'internal',
]);

function failure(id, e) {
  const coded =
    e !== null && typeof e === 'object' && typeof e.code === 'string' && coreCodes.has(e.code) &&
    typeof e.message === 'string';
  if (!coded) {
    return { id, ok: false, code: 'internal', message: 'the MLS worker failed', fatal: true };
  }
  return { id, ok: false, code: e.code, message: e.message };
}

self.onmessage = async (event) => {
  const { id, op, args } = event.data || {};
  try {
    await ready;
  } catch (_) {
    self.postMessage({ id, ok: false, code: 'internal', message: 'mls module failed to load' });
    return;
  }
  const fn = Object.prototype.hasOwnProperty.call(ops, op) ? ops[op] : null;
  if (fn === null) {
    self.postMessage({ id, ok: false, code: 'bad_input', message: 'unknown op' });
    return;
  }
  try {
    const result = fn(args || {});
    self.postMessage({ id, ok: true, result }, Array.from(collectBuffers(result, new Set())));
  } catch (e) {
    const reply = failure(id, e);
    self.postMessage(reply);
    if (reply.fatal === true) {
      // A WASM trap/panic permanently poisons linear memory on wasm32; close so the host recycles the worker.
      self.close();
    }
  }
};
