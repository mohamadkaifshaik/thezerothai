import 'dart:convert';
import 'dart:typed_data';

/// When a private key package was first seen missing from the key directory, by
/// the server's clock and by this device's.
typedef FirstMissed = ({int serverMicros, int deviceMicros});

/// What this device knows of the private key packages the directory does not
/// list (`kVaultSettingKeyPrune`). No key material: names and times only.
class KeyPruneRecord {
  const KeyPruneRecord({
    this.checkedMicros = 0,
    this.missing = const <String, FirstMissed>{},
  });

  /// The last check, by this device's clock.
  final int checkedMicros;

  /// Package id (32 hex characters) to when it was first missed.
  final Map<String, FirstMissed> missing;

  Uint8List encode() => Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        'v': 1,
        'checked': checkedMicros,
        'missing': {
          for (final e in missing.entries)
            e.key: [e.value.serverMicros, e.value.deviceMicros],
        },
      }),
    ),
  );

  /// The stored record. One that can't be read is an empty one: every wait
  /// starts again, so nothing is deleted too early.
  static KeyPruneRecord decode(Uint8List? bytes) {
    if (bytes == null) return const KeyPruneRecord();
    try {
      final m = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      if (m['v'] != 1) return const KeyPruneRecord();
      return KeyPruneRecord(
        checkedMicros: m['checked']! as int,
        missing: {
          for (final e in (m['missing']! as Map<String, Object?>).entries)
            if (e.value case [final int server, final int device])
              e.key: (serverMicros: server, deviceMicros: device),
        },
      );
    } on Object {
      return const KeyPruneRecord();
    }
  }
}

/// What to do with the packages this device holds ([held]) when the directory
/// lists [listed], at [serverMicros] and [deviceMicros].
///
/// A package that is listed is forgotten. One that is not keeps the time it was
/// first missed, and is due once [after] has passed since then by BOTH clocks,
/// so that neither a wrong device clock nor a wrong answer alone deletes
/// anything early. Pure, for tests.
({KeyPruneRecord record, Set<String> due}) planKeyPrune(
  KeyPruneRecord before, {
  required Set<String> held,
  required Set<String> listed,
  required int serverMicros,
  required int deviceMicros,
  required Duration after,
}) {
  final missing = <String, FirstMissed>{};
  final due = <String>{};
  for (final id in held) {
    if (listed.contains(id)) continue;
    var first = before.missing[id];
    // A time ahead of now was taken from a clock that has been set back.
    if (first == null ||
        first.serverMicros > serverMicros ||
        first.deviceMicros > deviceMicros) {
      first = (serverMicros: serverMicros, deviceMicros: deviceMicros);
    }
    if (serverMicros - first.serverMicros >= after.inMicroseconds &&
        deviceMicros - first.deviceMicros >= after.inMicroseconds) {
      due.add(id);
    } else {
      missing[id] = first;
    }
  }
  return (
    record: KeyPruneRecord(checkedMicros: deviceMicros, missing: missing),
    due: due,
  );
}
