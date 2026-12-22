import 'dart:convert';
import 'dart:typed_data';

import 'package:fixnum/fixnum.dart' show Int64;

import '../../../../core/crypto/crypto_engine.dart';
import '../../../../core/crypto/crypto_types.dart';
import '../../../../core/vault/secure_vault.dart';
import '../../../../core/vault/vault_session.dart';
import '../../../../gen/dzeroth/keys/v1/keys.pb.dart' as kpb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../e2ee/device/device_directory.dart';
import '../e2ee/membership/group_claims.dart';
import 'archived_messages.dart';
import 'message_archive.dart';

/// The wire name of FEATURE_HISTORY_TRANSFER.
const kFeatureHistoryTransfer = 'history_transfer';

/// The archive RPCs and the transfer of files over their signed URLs.
abstract interface class ArchiveApi {
  /// Uploads [sealed] as file [file] of [archiveId].
  Future<void> upload(String archiveId, int file, Uint8List sealed);

  Future<void> offer(pb.OfferArchiveRequest request);

  Future<List<pb.Archive>> list(String deviceId);

  /// File [file], of at most [maxBytes].
  Future<Uint8List> download(
    String archiveId,
    String deviceId,
    int file, {
    required int maxBytes,
  });

  Future<void> delete(String archiveId);
}

/// The key directory, of the person's own devices.
abstract interface class OwnKeys {
  Future<List<kpb.KeyDevice>> devices();

  /// One key package of each own device but [exceptDeviceId].
  Future<List<kpb.ClaimedKeyPackage>> claim(String exceptDeviceId);
}

/// Why history could not be sent or taken.
enum HistoryFailure {
  /// The vault closed, or this device has no encryption keys yet.
  notReady,

  /// The other device is not one that can take part: removed, held, not seen
  /// for long, or without keys to give.
  otherDevice,

  /// What came is not from the device whose code was compared, or was changed
  /// on the way. Nothing of it was kept.
  notTrusted,

  /// It can't be opened any more: it was taken before, or meant for keys this
  /// device no longer has. The other device can send it again.
  spent,
}

class HistoryException implements Exception {
  const HistoryException(this.failure);

  final HistoryFailure failure;
}

/// The other device of a transfer, with the code to compare. Holds a key: no
/// `toString`.
class HistoryPeer {
  const HistoryPeer({
    required this.deviceId,
    required this.code,
    required this.key,
  });

  final String deviceId;

  /// 60 digits in groups of five: the same on both devices when each has the
  /// other's real key.
  final String code;

  /// Its signature key, which [code] is made of.
  final Uint8List key;
}

/// The message history of one device of a person for another one (messages plan
/// P3.1).
///
/// - Both devices show a code made of their two keys, and the person says on
///   each that they match before anything is sent or taken. So a server that
///   names a device which is not the person's gets nothing, and gives nothing.
///   For that a device takes its own key from its own state, never from the
///   server's list, which could name another one to it.
/// - The files are sealed under a fresh key. It travels in an MLS group that is
///   made for this and holds exactly the two devices.
/// - What is offered is complete: the offer goes out after the last file.
/// - What was taken in part goes on where it stopped, also after a restart.
class MessageHistory {
  MessageHistory({
    required this._session,
    required this._engine,
    required this._api,
    required this._keys,
    this._now = DateTime.now,
    this._onStored,
  });

  final VaultSession _session;
  final CryptoEngine Function() _engine;
  final ArchiveApi _api;
  final OwnKeys _keys;
  final DateTime Function() _now;

  /// Messages were added, some of which may disappear.
  final void Function()? _onStored;

  static String _settingOf(String archiveId) => 'messages.history.$archiveId';

  SecureVault _vault() =>
      _session.vault ?? (throw const HistoryException(HistoryFailure.notReady));

  Future<(String, Uint8List)> _own(SecureVault vault) async {
    final id = await vault.deviceId();
    final state = await vault.deviceState();
    if (id == null || state == null) {
      throw const HistoryException(HistoryFailure.notReady);
    }
    return (utf8.decode(id, allowMalformed: true), state);
  }

  /// The device [deviceId] of the person, read fresh, with the code both show.
  Future<HistoryPeer> peer(String deviceId) async {
    final (me, state) = await _own(_vault());
    final engine = _engine();
    final own = (await engine.describe(
      await engine.createGroup(state, await engine.randomBytes(32)),
    )).members.single.signaturePublicKey;
    final other = _listed(await _keys.devices())
        .where((d) => utf8.decode(d.deviceId) == deviceId)
        .firstOrNull;
    if (other == null || other.inactive || deviceId == me) {
      throw const HistoryException(HistoryFailure.otherDevice);
    }
    return HistoryPeer(
      deviceId: deviceId,
      code: await engine.securityCode(
        SecurityParty(userId: utf8.encode(me), deviceKeys: [own]),
        SecurityParty(
          userId: utf8.encode(deviceId),
          deviceKeys: [other.signatureKey],
        ),
      ),
      key: other.signatureKey,
    );
  }

  List<DirectoryDevice> _listed(List<kpb.KeyDevice> devices) {
    try {
      return directoryDevicesOf(devices, _now());
    } on FormatException {
      throw const HistoryException(HistoryFailure.otherDevice);
    }
  }

  /// What [peer] offered this device, the newest first.
  Future<List<pb.Archive>> offers(HistoryPeer peer) async {
    final (me, _) = await _own(_vault());
    return [
      for (final a in await _api.list(me))
        if (a.senderDeviceId == peer.deviceId) a,
    ];
  }

  /// Sends the messages of this device to [peer], whose code the person
  /// compared. Answers how many. [onProgress]: 0 to 1.
  Future<int> send(
    HistoryPeer peer, {
    void Function(double done)? onProgress,
  }) async {
    final vault = _vault();
    final (me, state) = await _own(vault);
    final engine = _engine();
    // First, so that a device that can't take it costs no upload.
    final package = await _packageOf(peer, me);
    final archiveId = [
      for (final b in await engine.randomBytes(16))
        b.toRadixString(16).padLeft(2, '0'),
    ].join();
    final key = await engine.randomBytes(32);

    final sizes = <int>[];
    var messages = 0;
    Future<void> upload(Uint8List file) async {
      _same(vault);
      final n = sizes.length;
      await _api.upload(
        archiveId,
        n,
        await sealArchiveFile(engine, key, archiveId, n, file),
      );
      sizes.add(file.length);
    }

    final packer = ArchivePacker();
    await for (final m in archivableMessages(
      vault,
      now: _now,
      onConversation: (done, of) => onProgress?.call(done / of * 0.95),
    )) {
      final full = packer.add(m);
      messages++;
      if (full == null) continue;
      await upload(full);
      // Half a gigabyte of text. The rest stays on this device.
      if (sizes.length == kArchiveFilesMax - 1) break;
    }
    if (packer.finish() case final rest?) await upload(rest);
    if (messages == 0) {
      onProgress?.call(1);
      return 0;
    }

    final group = await engine.createGroup(state, await engine.randomBytes(32));
    final commit = await engine.commitChange(
      state,
      group,
      addKeyPackages: [package],
    );
    final header = await engine.encrypt(
      state,
      await engine.confirmCommit(state, commit.groupState),
      pb.ArchiveHeader(
        version: kArchiveVersion,
        archiveId: archiveId,
        key: key,
        fileSizes: [for (final s in sizes) Int64(s)],
        messages: messages,
      ).writeToBuffer(),
    );
    _same(vault);
    await _api.offer(
      pb.OfferArchiveRequest(
        archiveId: archiveId,
        senderDeviceId: me,
        targetDeviceId: peer.deviceId,
        welcome: commit.welcome,
        header: header.ciphertext,
        files: sizes.length,
      ),
    );
    onProgress?.call(1);
    return messages;
  }

  /// The vault is still that of the person who asked.
  void _same(SecureVault vault) {
    if (!identical(_session.vault, vault)) {
      throw const HistoryException(HistoryFailure.notReady);
    }
  }

  /// A key package of [peer] that carries the key its code was made of.
  Future<Uint8List> _packageOf(HistoryPeer peer, String me) async {
    final engine = _engine();
    final claimed = await _keys.claim(me);
    final inspected = <KeyPackageInfo?>[];
    for (final p in claimed) {
      try {
        inspected.add(
          p.keyPackage.isEmpty
              ? null
              : await engine.inspectKeyPackage(
                  Uint8List.fromList(p.keyPackage),
                ),
        );
      } on MlsException {
        inspected.add(null);
      }
    }
    // The list as the person saw it in the code, not as it is by now.
    final compared = DeviceList(ListState.readable, [
      DirectoryDevice(
        deviceId: utf8.encode(peer.deviceId),
        signatureKey: peer.key,
        inactive: false,
      ),
    ], _now());
    final usable = checkGroupClaims(
      mine: true,
      claimed: claimed,
      inspected: inspected,
      directory: compared,
      ownList: compared,
      thisDeviceId: utf8.encode(me),
    ).where((u) => u.deviceId == peer.deviceId).firstOrNull;
    if (usable == null) {
      throw const HistoryException(HistoryFailure.otherDevice);
    }
    return usable.keyPackage;
  }

  /// Takes what [peer], whose code the person compared, offered as [archive].
  /// Answers how many messages are new here. Can be called again after it
  /// failed.
  Future<int> take(
    HistoryPeer peer,
    pb.Archive archive, {
    void Function(double done)? onProgress,
  }) async {
    final vault = _vault();
    final (me, _) = await _own(vault);
    final engine = _engine();
    final header = await _headerOf(peer, archive, me);
    final id = archive.archiveId;
    final sizes = [for (final s in header.fileSizes) s.toInt()];
    var added = 0;
    for (final (file, size) in sizes.indexed) {
      onProgress?.call(file / sizes.length);
      final Uint8List plain;
      try {
        plain = await openArchiveFile(
          engine,
          Uint8List.fromList(header.key),
          id,
          file,
          size,
          await _api.download(id, me, file, maxBytes: sealedArchiveSize(size)),
        );
      } on ArchiveException {
        throw const HistoryException(HistoryFailure.notTrusted);
      } on MlsException catch (e) {
        if (e.code != MlsErrorCode.badInput) rethrow;
        throw const HistoryException(HistoryFailure.notTrusted);
      }
      final batch = <pb.ArchivedMessage>[];
      Future<void> store() async {
        _same(vault);
        added += await _session.runWrite(
          (v) => storeArchived(v, batch, now: _now()),
        );
        batch.clear();
      }

      try {
        for (final m in unpackArchive(plain)) {
          batch.add(m);
          if (batch.length == kArchivePage) await store();
        }
      } on ArchiveException {
        throw const HistoryException(HistoryFailure.notTrusted);
      }
      if (batch.isNotEmpty) await store();
    }
    onProgress?.call(1);
    if (added > 0) _onStored?.call();
    await dismiss(archive);
    return added;
  }

  /// The opened header of [archive]. Opening it uses up a key package of this
  /// device, so it is kept in the vault, in the same write, until the archive
  /// is done.
  Future<pb.ArchiveHeader> _headerOf(
    HistoryPeer peer,
    pb.Archive archive,
    String me,
  ) => _session.runWrite((vault) async {
    final id = archive.archiveId;
    final kept = await vault.setting(_settingOf(id));
    if (kept != null) return _checked(kept, id, archive.files);
    final engine = _engine();
    return vault.transaction((tx) async {
      final (_, state) = await _own(vault);
      final JoinResult joined;
      final ProcessResult opened;
      try {
        joined = await engine.joinFromWelcome(
          state,
          Uint8List.fromList(archive.welcome),
        );
        await _onlyUs(engine, joined, peer, me);
        opened = await engine.process(
          joined.deviceState,
          joined.groupState,
          Uint8List.fromList(archive.header),
        );
      } on MlsException catch (e) {
        if (e.code != MlsErrorCode.badInput) rethrow;
        throw const HistoryException(HistoryFailure.spent);
      }
      final event = opened.event;
      if (event is! MlsMessageEvent ||
          utf8.decode(event.senderDeviceId, allowMalformed: true) !=
              peer.deviceId) {
        throw const HistoryException(HistoryFailure.notTrusted);
      }
      final header = _checked(event.plaintext, id, archive.files);
      await tx.putDeviceState(joined.deviceState);
      await tx.putSetting(_settingOf(id), event.plaintext);
      return header;
    });
  });

  /// The group holds exactly this device and the one whose code was compared,
  /// with the key of that code.
  Future<void> _onlyUs(
    CryptoEngine engine,
    JoinResult joined,
    HistoryPeer peer,
    String me,
  ) async {
    final group = await engine.describe(joined.groupState);
    final keys = {
      for (final m in group.members)
        utf8.decode(m.deviceId, allowMalformed: true): m.signaturePublicKey,
    };
    if (group.members.length != 2 ||
        !keys.containsKey(me) ||
        !_equal(keys[peer.deviceId], peer.key)) {
      throw const HistoryException(HistoryFailure.notTrusted);
    }
  }

  static pb.ArchiveHeader _checked(Uint8List bytes, String id, int files) {
    try {
      final h = pb.ArchiveHeader.fromBuffer(bytes);
      if (h.version == kArchiveVersion &&
          h.archiveId == id &&
          h.key.length == 32 &&
          h.fileSizes.length == files &&
          files <= kArchiveFilesMax &&
          h.fileSizes.every((s) => s > Int64.ZERO && s <= kArchiveFileBytes)) {
        return h;
      }
    } on Object {
      // Below.
    }
    throw const HistoryException(HistoryFailure.notTrusted);
  }

  static bool _equal(Uint8List? a, Uint8List b) {
    if (a == null || a.length != b.length) return false;
    var different = 0;
    for (var i = 0; i < a.length; i++) {
      different |= a[i] ^ b[i];
    }
    return different == 0;
  }

  /// Ends [archive]: taken, or not wanted.
  Future<void> dismiss(pb.Archive archive) async {
    await _api.delete(archive.archiveId);
    await _session.runWrite(
      (v) => v.transaction(
        (tx) => tx.deleteSettings(_settingOf(archive.archiveId)),
      ),
    );
  }
}
