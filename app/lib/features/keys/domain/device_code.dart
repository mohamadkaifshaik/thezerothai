import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;

/// The tag that keeps a device code from matching any other hash of the key.
const kDeviceCodeTag = 'dzeroth:device-code:v1';

/// The verification code of a device (Keys audit K-5): four groups of five
/// digits from SHA-256 over [kDeviceCodeTag] and the device's 32-byte
/// Ed25519 signature key, so the held device and the approving device show
/// the same code for the same key.
///
/// Each group is a 40-bit slice of the hash taken mod 100000, as safety
/// numbers are, about 66 bits in all: an attacker who can read the user's
/// directory cannot grind a key whose code matches the user's new device
/// within the 24-hour hold.
///
/// Null when the key is not 32 bytes: no code is better than a wrong one.
String? deviceCode(List<int> signatureKey) {
  if (signatureKey.length != 32) return null;
  final digest = sha256
      .convert([...utf8.encode(kDeviceCodeTag), ...signatureKey])
      .bytes;
  final groups = <String>[];
  for (var i = 0; i < 4; i++) {
    var n = 0;
    for (var j = 0; j < 5; j++) {
      n = n * 256 + digest[i * 5 + j];
    }
    groups.add((n % 100000).toString().padLeft(5, '0'));
  }
  return groups.join(' ');
}
