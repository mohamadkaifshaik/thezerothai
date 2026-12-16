import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;

/// A sign-out removal of this device's key-directory entry that was not
/// confirmed (offline, a timeout, an app killed mid-call), kept so the next
/// sign-in of the same account on this device sends it again (auth audit
/// P3-5). Until then peers keep encrypting to a device that is gone.
class PendingDeviceRemoval {
  const PendingDeviceRemoval({required this.deviceId, required this.at});

  final String deviceId;
  final DateTime at;
}

/// The unconfirmed sign-out removals, one per account, in the device settings
/// (which a sign-out keeps). The key names the account only by a hash of its
/// uid; the value holds the device id, which the server already knows and
/// which identifies nothing else.
class PendingDeviceRemovals {
  PendingDeviceRemovals({
    required Future<String?> Function(String key) readSetting,
    required Future<void> Function(String key, String value) writeSetting,
    required Future<void> Function(String key) deleteSetting,
  }) : _read = readSetting,
       _write = writeSetting,
       _delete = deleteSetting;

  /// The server drops a device from lookups this long after it was last
  /// seen (keys.proto), so an older record is not worth sending.
  static const kMaxAge = Duration(days: 30);

  /// Device-setting key prefix. Not under `account:`, so the sign-out cache
  /// wipe keeps it.
  static const kKeyPrefix = 'keys.pendingRemoval.';

  final Future<String?> Function(String key) _read;
  final Future<void> Function(String key, String value) _write;
  final Future<void> Function(String key) _delete;

  static String keyFor(String uid) =>
      '$kKeyPrefix${sha256.convert(utf8.encode(uid)).toString().substring(0, 32)}';

  Future<void> record(String uid, String deviceId, DateTime at) => _write(
    keyFor(uid),
    jsonEncode({'id': deviceId, 'at': at.toUtc().microsecondsSinceEpoch}),
  );

  /// [uid]'s record, or null. A corrupt record is deleted and reads as none.
  Future<PendingDeviceRemoval?> read(String uid) async {
    final raw = await _read(keyFor(uid));
    if (raw == null) return null;
    try {
      final map = jsonDecode(raw) as Map<String, Object?>;
      final id = map['id'];
      final at = map['at'];
      if (id is String && id.isNotEmpty && at is int) {
        return PendingDeviceRemoval(
          deviceId: id,
          at: DateTime.fromMicrosecondsSinceEpoch(at, isUtc: true),
        );
      }
    } on FormatException {
      // Corrupt below.
    } on TypeError {
      // Corrupt below.
    }
    await _delete(keyFor(uid));
    return null;
  }

  /// Drops [uid]'s record; with [deviceId], only a record for that device.
  Future<void> clear(String uid, {String? deviceId}) async {
    if (deviceId != null) {
      final current = await read(uid);
      if (current == null || current.deviceId != deviceId) return;
    }
    await _delete(keyFor(uid));
  }
}
