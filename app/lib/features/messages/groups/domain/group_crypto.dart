import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:fixnum/fixnum.dart' show Int64;

import '../../../../core/crypto/crypto_engine.dart';
import '../../../../core/crypto/crypto_types.dart';
import '../../../../core/crypto/mls_derivations.dart' show reportCommitment;
import '../../../../core/network/app_exception.dart';
import '../../../../core/vault/keyed_mutex.dart';
import '../../../../gen/dzeroth/keys/v1/keys.pb.dart' as kpb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart'
    show GroupEncryption;
import '../../domain/e2ee/device/device_directory.dart'
    show DeviceList, ListState, directoryDevicesOf, kDirectoryBatchUsers;
import '../../domain/e2ee/membership/group_claims.dart'
    show checkGroupClaims;
import '../../domain/e2ee/receiver/mls_control_processor.dart'
    show kMaxEditAgeMicros;
import '../../domain/e2ee/sender/message_content_codec.dart';
import 'group_crypto_ports.dart';

/// The MLS generation of every group (groups are never reset: a device that
/// lost its state is removed and added again by another member).
const int kGroupGeneration = 1;

/// The epochs behind the current one whose messages the engine can still
/// open (`MAX_PAST_EPOCHS` in crypto/dzmls).
const int kGroupPastEpochs = 3;

/// `ListGroupCommits` pages one catch-up pass follows (50 commits a page).
const int kGroupCommitPagesMax = 20;

/// `ListGroupMessages` pages one sync pass follows.
const int kGroupMessagePagesMax = 10;

/// Attempts of one send or membership change that keeps meeting a newer epoch.
const int kGroupStaleRetries = 3;

/// Repeats of one call whose answer was lost (same key, same bytes).
const int kGroupUnknownOutcomeRetries = 2;

/// Why a group operation could not run on this device.
enum GroupCryptoFailure {
  /// Encryption is not set up on this device (no vault or device yet).
  unavailable,

  /// This device has no state for the group yet: it waits for a welcome.
  notJoined,

  /// A member to add has no device that can receive encrypted messages.
  memberHasNoDevice,

  /// `e2ee_required` applies and the group is not end-to-end encrypted: no
  /// plaintext text or membership change is sent to it.
  encryptionRequired,

  /// The group's encryption has a device that belongs to no member: nothing
  /// is sent until it is removed.
  untrusted,

  /// The group moved on while this device kept trying; try again later.
  busy,
}

class GroupCryptoException implements Exception {
  const GroupCryptoException(this.failure, [this.userId]);

  final GroupCryptoFailure failure;

  /// [GroupCryptoFailure.memberHasNoDevice]: who.
  final String? userId;

  @override
  String toString() => 'GroupCryptoException(${failure.name})';
}

/// What [GroupCrypto.verify] found when it compared the MLS tree with the
/// server's member list.
class GroupTrust {
  const GroupTrust({
    required this.unknownDevices,
    required this.membersWithoutDevice,
  });

  /// Tree devices that belong to no member and are not pending removal. Any
  /// one of them makes the group untrusted: it could read what is sent.
  final List<String> unknownDevices;

  /// Members with no device in the tree: they cannot read new messages yet.
  final List<String> membersWithoutDevice;

  bool get trusted => unknownDevices.isEmpty;
}

/// What one [GroupCrypto.sync] pass did.
class GroupSyncReport {
  const GroupSyncReport({
    required this.joined,
    this.epoch = 0,
    this.decrypted = 0,
    this.removed = false,
    this.rejoining = false,
    this.complete = true,
    this.group,
  });

  /// False when this device has no state for the group (no welcome yet).
  final bool joined;
  final int epoch;

  /// Messages stored by this pass (decrypted, undecryptable or tombstoned).
  final int decrypted;

  /// This device was removed from the group; its state is deleted.
  final bool removed;

  /// This device lost its state for the group while its owner is still a
  /// member (a gap past commit retention, a removal it did not ask for, a
  /// reinstall) and asked the members to add it again (`RejoinGroup`). It
  /// reads the group again once a member's commit welcomes it; what was sent
  /// in between stays unreadable here.
  final bool rejoining;

  /// False when something is left for the next pass (a gap, a message from an
  /// epoch whose commit is not listed yet).
  final bool complete;
  final pb.Group? group;
}

/// End-to-end encryption of group chats on this device (MLS, one tree per
/// group, every device of every member a leaf).
///
/// The server orders commits by epoch and never reads MLS bytes; this class
/// builds and applies commits, joins from welcomes, encrypts and decrypts.
/// Rules it keeps:
///
/// - One operation per group at a time ([KeyedMutex] by group id); every
///   engine call that changes the device state runs inside
///   [GroupStateStore.write] with the device state read fresh.
/// - The group state after an `encrypt` or `process` is stored before the
///   result is used, so a ratchet key is never used twice.
/// - A commit this device sends is stored as pending before the call; when
///   the answer is lost it is recognised in the commit list and confirmed.
/// - Nothing is sent while the tree holds a device that belongs to no member
///   ([verify]) or a device of someone who left (`pending_removal_device_ids`:
///   a removal commit goes first).
/// - A message's sender device must be one of the sender's devices as the
///   server lists them, otherwise it is stored as `unverified`.
class GroupCrypto {
  GroupCrypto({
    required GroupStateStore store,
    required CryptoEngine Function() engine,
    required GroupApi api,
    required GroupKeyClaims keys,
    required String Function() ownUserId,
    required Future<String> Function() newKey,
    DateTime Function() now = DateTime.now,
    Future<List<String>> Function()? ownDeviceIds,
    void Function()? onExpiringStored,
  }) : _store = store,
       _onExpiringStored = onExpiringStored,
       _ownDeviceIds = ownDeviceIds,
       _engine = engine,
       _api = api,
       _keys = keys,
       _ownUserId = ownUserId,
       _newKey = newKey,
       _now = now;

  final GroupStateStore _store;
  final CryptoEngine Function() _engine;
  final GroupApi _api;
  final GroupKeyClaims _keys;
  final String Function() _ownUserId;
  final Future<String> Function() _newKey;
  final DateTime Function() _now;
  final KeyedMutex _locks = KeyedMutex();

  /// Called after a message that disappears was stored, so the vault's
  /// expiry sweeper arms its timer (wired to the 1:1 pipeline's sweeper).
  final void Function()? _onExpiringStored;

  /// The caller's active key devices (`ListMyKeyDevices`); null: no upkeep.
  final Future<List<String>> Function()? _ownDeviceIds;
  List<String>? _ownDevicesCache;
  DateTime? _ownDevicesAt;

  /// How long one `ListMyKeyDevices` answer serves [addOwnDevices].
  static const Duration ownDevicesTtl = Duration(minutes: 10);

  /// Clears in-memory session caches on account switch or sign-out.
  void clearSession() {
    _ownDevicesCache = null;
    _ownDevicesAt = null;
  }

  static const String _createLock = '\u0000create';
  static const String _welcomeLock = '\u0000welcomes';

  // ---------------------------------------------------------------- create

  /// Creates an encrypted group of [memberIds] (not the caller) named [name].
  /// Every member must have at least one device that can receive encrypted
  /// messages ([GroupCryptoFailure.memberHasNoDevice] otherwise); the
  /// caller's other devices are added when they can be.
  Future<pb.Group> createGroup({
    required String name,
    required List<String> memberIds,
  }) => _locks.run(_createLock, () async {
    await _resumeCreateLocked();
    final device = await _device();
    final ownId = utf8.decode(device.id);
    final lists = await _usableDevicesOrThrow(memberIds);
    final packages = <_Claimed>[];
    for (final uid in memberIds) {
      final claimed = await _claim(uid, lists: lists);
      if (claimed.isEmpty) {
        throw GroupCryptoException(GroupCryptoFailure.memberHasNoDevice, uid);
      }
      packages.addAll(claimed);
    }
    packages.addAll(
      await _claim(
        _ownUserId(),
        excludeDeviceId: ownId,
        optional: true,
        lists: lists,
      ),
    );

    final engine = _engine();
    final groupId = await engine.randomBytes(32);
    final empty = await engine.createGroup(device.state, groupId);
    final built = await engine.commitChange(
      device.state,
      empty,
      addKeyPackages: [for (final p in packages) p.keyPackage],
    );
    final request = pb.CreateGroupRequest(
      idempotencyKey: await _newKey(),
      name: name,
      memberIds: memberIds,
      mlsInit: pb.GroupMlsChange(
        commit: built.commit,
        welcome: built.welcome,
        welcomeDeviceIds: [for (final p in packages) p.deviceId],
        senderDeviceId: ownId,
      ),
    );
    await _store.write(
      () => _store.putPendingCreate(
        GroupPendingCreate(request: request, state: built.groupState),
      ),
    );
    return _finishCreate(request, built.groupState);
  });

  /// Sends a create a killed launch left unanswered again (same key, same
  /// bytes): the server answers the group it made, or refuses for good.
  Future<void> resumePendingCreate() =>
      _locks.run(_createLock, _resumeCreateLocked);

  Future<void> _resumeCreateLocked() async {
    final pending = await _store.pendingCreate();
    if (pending == null) return;
    try {
      await _finishCreate(pending.request, pending.state);
    } on NetworkException {
      // Still unknown: kept for the next launch.
    } on AppException {
      // _finishCreate cleared it.
    }
  }

  Future<pb.Group> _finishCreate(
    pb.CreateGroupRequest request,
    Uint8List pendingState,
  ) async {
    final pb.Group group;
    try {
      group = await _unknownOutcomeRetry(() => _api.createGroup(request));
    } on NetworkException {
      rethrow; // kept pending: resumePendingCreate sends it again
    } on AppException {
      await _store.write(() => _store.putPendingCreate(null));
      rethrow;
    }
    await _store.write(() async {
      final device = await _device();
      final state = await _engine().confirmCommit(device.state, pendingState);
      await _store.putGroup(
        GroupLocal(groupId: group.id, epoch: 1, state: state, afterEpoch: 0),
      );
      await _store.putPendingCreate(null);
    });
    return group;
  }

  // ------------------------------------------------------------ membership

  /// Adds [userIds] (an admin's call). Catches up first and removes the
  /// devices of people who left, so the add is built on the current epoch.
  Future<pb.Group> addMembers(String groupId, List<String> userIds) =>
      _locks.run(groupId, () async {
        // New members are not in the group yet: no group id on these calls.
        final lists = await _usableDevicesOrThrow(userIds);
        final packages = <_Claimed>[];
        for (final uid in userIds) {
          final claimed = await _claim(uid, lists: lists);
          if (claimed.isEmpty) {
            throw GroupCryptoException(
              GroupCryptoFailure.memberHasNoDevice,
              uid,
            );
          }
          packages.addAll(claimed);
        }
        return _changeLocked(groupId, (local, group, device) async {
          final built = await _engine().commitChange(
            device.state,
            local.state,
            addKeyPackages: [for (final p in packages) p.keyPackage],
          );
          return _Step(
            built,
            (change, key) => _api.addMembers(
              pb.AddGroupMembersRequest(
                idempotencyKey: key,
                groupId: groupId,
                memberIds: userIds,
                mls: change,
                mlsGeneration: Int64(kGroupGeneration),
                mlsEpoch: Int64(local.epoch),
              ),
            ),
            welcomeIds: [for (final p in packages) p.deviceId],
          );
        });
      });

  /// Device upkeep (audit P0, PR 1.4): brings the caller's other active key
  /// devices into [groupId] when the group does not have them yet (a device
  /// added to the account after the group was made never got a welcome, and
  /// nothing else adds it). Any of the caller's devices in the group may do
  /// it: one commit that adds their key packages, with welcomes, through
  /// `CommitGroup` (the server checks each welcome target is a member's
  /// registered device).
  ///
  /// [group] is the group as just read (open, sync), so the check reads
  /// nothing more. The device list is one `ListMyKeyDevices` answer kept for
  /// [ownDevicesTtl]; key packages are claimed only when a device is
  /// missing. Answers how many devices were added (0 when nothing was
  /// missing, the claim found no package, or upkeep is off).
  Future<int> addOwnDevices(String groupId, pb.Group group) =>
      _locks.run(groupId, () async {
        final list = _ownDeviceIds;
        if (list == null ||
            group.encryption != GroupEncryption.GROUP_ENCRYPTION_MLS) {
          return 0;
        }
        final local = await _store.group(groupId);
        if (local == null) return 0;
        final now = _now();
        final at = _ownDevicesAt;
        if (_ownDevicesCache == null ||
            at == null ||
            now.difference(at) >= ownDevicesTtl) {
          _ownDevicesCache = await list();
          _ownDevicesAt = now;
        }
        final me = _ownUserId();
        final device = await _device();
        final ownId = utf8.decode(device.id, allowMalformed: true);
        final tree = await _treeDevices(local.state);
        final known = {
          ..._devicesOf(group, me),
          ...group.pendingRemovalDeviceIds,
          ...tree,
          ownId,
        };
        final missing = {
          for (final d in _ownDevicesCache!)
            if (!known.contains(d)) d,
        };
        if (missing.isEmpty) return 0;
        final packages = [
          for (final c in await _claim(
            me,
            excludeDeviceId: ownId,
            optional: true,
          ))
            if (missing.contains(c.deviceId)) c,
        ];
        if (packages.isEmpty) return 0;
        await _changeLocked(groupId, (local, g, device) async {
          final built = await _engine().commitChange(
            device.state,
            local.state,
            addKeyPackages: [for (final p in packages) p.keyPackage],
          );
          return _Step(built, (change, key) async {
            await _api.commit(
              pb.CommitGroupRequest(
                idempotencyKey: key,
                groupId: groupId,
                mlsGeneration: Int64(kGroupGeneration),
                mlsEpoch: Int64(local.epoch),
                change: change,
              ),
            );
            return g;
          }, welcomeIds: [for (final p in packages) p.deviceId]);
        });
        return packages.length;
      });

  /// Asks the members to add this device to [groupId] again (audit P0-4, PR
  /// 1.5) when [group] says its owner is a member and the device is not
  /// listed for it yet. Answers whether a rejoin is pending for this device
  /// (asked now or earlier). Offline, a revoked device and a group this user
  /// left are not errors here: the next sync asks again.
  Future<bool> _requestRejoin(String groupId, pb.Group group) async {
    if (group.encryption != GroupEncryption.GROUP_ENCRYPTION_MLS) return false;
    final me = _ownUserId();
    pb.GroupMember? mine;
    for (final m in group.members) {
      if (m.user.userId == me && me.isNotEmpty) mine = m;
    }
    if (mine == null) return false;
    final String ownId;
    try {
      ownId = utf8.decode((await _device()).id, allowMalformed: true);
    } on GroupCryptoException {
      return false;
    }
    if (mine.rejoinDeviceIds.contains(ownId)) return true;
    try {
      await _api.rejoin(
        pb.RejoinGroupRequest(
          idempotencyKey: await _newKey(),
          groupId: groupId,
          deviceId: ownId,
        ),
      );
      return true;
    } on AppException {
      return false;
    }
  }

  /// Adds back the devices of members that asked to rejoin (audit P0-4, PR
  /// 1.5): any member's device may, with one commit that adds their key
  /// packages and welcomes them (`CommitGroup` clears the rejoin entries).
  /// A listed device still in the tree is a pending removal and goes first
  /// (as [_changeLocked] removes pending devices before any change).
  ///
  /// [group] is the group as just read, so nothing more is read when no one
  /// waits. Answers how many devices were added.
  Future<int> addRejoinDevices(String groupId, pb.Group group) =>
      _locks.run(groupId, () async {
        if (group.encryption != GroupEncryption.GROUP_ENCRYPTION_MLS) return 0;
        final waiting = <String, Set<String>>{
          for (final m in group.members)
            if (m.user.userId.isNotEmpty && m.rejoinDeviceIds.isNotEmpty)
              m.user.userId: {...m.rejoinDeviceIds},
        };
        if (waiting.isEmpty) return 0;
        final local = await _store.group(groupId);
        if (local == null) return 0;
        final ownId = utf8.decode((await _device()).id, allowMalformed: true);
        final packages = <_Claimed>[];
        for (final MapEntry(key: uid, value: devices) in waiting.entries) {
          devices.remove(ownId);
          if (devices.isEmpty) continue;
          for (final c in await _claim(
            uid,
            optional: true,
            groupId: groupId,
          )) {
            if (devices.contains(c.deviceId)) packages.add(c);
          }
        }
        if (packages.isEmpty) return 0;
        var added = 0;
        await _changeLocked(groupId, (local, g, device) async {
          // After the removals: only what is still waiting and not in the tree.
          final tree = await _treeDevices(local.state);
          final still = {for (final m in g.members) ...m.rejoinDeviceIds};
          final add = [
            for (final p in packages)
              if (still.contains(p.deviceId) && !tree.contains(p.deviceId)) p,
          ];
          added = add.length;
          if (add.isEmpty) {
            throw const GroupCryptoException(GroupCryptoFailure.busy);
          }
          final built = await _engine().commitChange(
            device.state,
            local.state,
            addKeyPackages: [for (final p in add) p.keyPackage],
          );
          return _Step(built, (change, key) async {
            await _api.commit(
              pb.CommitGroupRequest(
                idempotencyKey: key,
                groupId: groupId,
                mlsGeneration: Int64(kGroupGeneration),
                mlsEpoch: Int64(local.epoch),
                change: change,
              ),
            );
            return g;
          }, welcomeIds: [for (final p in add) p.deviceId]);
        }).onError<GroupCryptoException>((e, _) {
          if (e.failure != GroupCryptoFailure.busy) throw e;
          added = 0;
          return group;
        });
        return added;
      });

  /// Removes [userId] (an admin's call): a commit that removes every device
  /// of theirs in the tree.
  Future<pb.Group> removeMember(String groupId, String userId) =>
      _locks.run(groupId, () async {
        return _changeLocked(groupId, (local, group, device) async {
          final theirs = _devicesOf(group, userId);
          final engine = _engine();
          final tree = await _treeDevices(local.state);
          final remove = [
            for (final id in theirs)
              if (tree.contains(id)) Uint8List.fromList(utf8.encode(id)),
          ];
          final built = remove.isEmpty
              ? await engine.selfUpdate(device.state, local.state)
              : await engine.commitChange(
                  device.state,
                  local.state,
                  removeDeviceIds: remove,
                );
          return _Step(
            built,
            (change, key) => _api.removeMember(
              pb.RemoveGroupMemberRequest(
                idempotencyKey: key,
                groupId: groupId,
                userId: userId,
                mls: change,
                mlsGeneration: Int64(kGroupGeneration),
                mlsEpoch: Int64(local.epoch),
              ),
            ),
          );
        });
      });

  /// Leaves the group. No commit: the server marks this user's devices for
  /// removal and the next member to send removes them. The local state goes.
  Future<pb.Group> leave(String groupId) => _locks.run(groupId, () async {
    final group = await _unknownOutcomeRetry(
      () async => _api.removeMember(
        pb.RemoveGroupMemberRequest(
          idempotencyKey: await _newKey(),
          groupId: groupId,
          userId: _ownUserId(),
        ),
      ),
    );
    await _store.write(() => _store.deleteGroup(groupId));
    return group;
  });

  // ------------------------------------------------------------------ send

  /// Encrypts and sends [text]; returns the stored message. [replyTo] is a
  /// message id of this group. [media] is an uploaded encrypted image
  /// (`ChatImages.upload`); its key travels only inside this message.
  Future<pb.GroupMessage> sendText(
    String groupId,
    String text, {
    String replyTo = '',
    pb.MessageMedia? media,
  }) => _locks.run(groupId, () async {
    final reportKey = await _engine().randomBytes(kReportKeyBytes);
    final ttl = await _store.disappearingTtl(groupId);
    final content = encodeMessageContent(
      text: text,
      reportKey: reportKey,
      replyToMessageId: replyTo,
      ttlSeconds: ttl,
      media: media,
    );
    return _sendLocked(groupId, content, control: false);
  });

  /// The group's disappearing-messages timer on this device (0: off).
  Future<int> disappearingTimer(String groupId) =>
      _store.disappearingTtl(groupId);

  /// Sets the group's disappearing-messages timer for everyone: an encrypted
  /// control message (the server never learns the timer); members apply it
  /// to the messages sent after it. [ttlSeconds] is one of
  /// [kGroupTimerChoices].
  Future<pb.GroupMessage> setDisappearingTimer(
    String groupId,
    int ttlSeconds,
  ) => _locks.run(groupId, () async {
    if (!kGroupTimerChoices.contains(ttlSeconds)) {
      throw ArgumentError.value(ttlSeconds, 'ttlSeconds');
    }
    final reportKey = await _engine().randomBytes(kReportKeyBytes);
    final content = encodeMessageContent(
      text: '',
      reportKey: reportKey,
      ttlUpdate: pb.MessageTtlUpdate(ttlSeconds: Int64(ttlSeconds)),
    );
    final sent = await _sendLocked(groupId, content, control: true);
    final device = await _device();
    await _storeTimer(
      groupId,
      sent.id,
      content,
      ttlSeconds,
      mine: true,
      senderDeviceId: device.id,
      createdAtMicros: _micros(sent.createdAt.toDateTime()),
      epoch: sent.mlsEpoch.toInt(),
    );
    return sent;
  });

  /// Stores a timer change as a line of the feed and makes it the group's
  /// timer.
  Future<void> _storeTimer(
    String groupId,
    String messageId,
    Uint8List content,
    int ttlSeconds, {
    required bool mine,
    required Uint8List senderDeviceId,
    required int createdAtMicros,
    required int epoch,
  }) => _store.write(() async {
    await _store.putMessage(
      GroupStoredMessage(
        groupId: groupId,
        messageId: messageId,
        createdAtMicros: createdAtMicros,
        mine: mine,
        epoch: epoch,
        content: content,
        senderDeviceId: senderDeviceId,
        isTimer: true,
      ),
    );
    await _store.putDisappearingTtl(groupId, ttlSeconds);
  });

  /// Edits one of this user's messages: an encrypted control message the
  /// members apply (the server never sees the new text).
  Future<pb.GroupMessage> sendEdit(
    String groupId,
    String messageId,
    String newText,
  ) => _locks.run(groupId, () async {
    final reportKey = await _engine().randomBytes(kReportKeyBytes);
    final content = encodeMessageContent(
      text: '',
      reportKey: reportKey,
      edit: pb.MessageEdit(targetMessageId: messageId, newText: newText),
    );
    final (sent, group) = await _sendLockedWithGroup(
      groupId,
      content,
      control: true,
    );
    final device = await _device();
    await _applyEdit(
      groupId,
      messageId,
      newText,
      mine: true,
      editorDeviceId: utf8.decode(device.id, allowMalformed: true),
      editorDevices: _devicesOf(group, _ownUserId()).toList(),
      editCreatedAtMicros: _micros(sent.createdAt.toDateTime()),
    );
    return sent;
  });

  /// Reacts to [messageId] with [emoji] (or takes this user's reaction back
  /// with [remove]): an encrypted control message; stored here as sent, as
  /// the members store it on receipt.
  Future<pb.GroupMessage> sendReaction(
    String groupId,
    String messageId,
    String emoji, {
    bool remove = false,
  }) => _locks.run(groupId, () async {
    final reportKey = await _engine().randomBytes(kReportKeyBytes);
    final content = encodeMessageContent(
      text: '',
      reportKey: reportKey,
      reaction: pb.MessageReaction(
        targetMessageId: messageId,
        emoji: remove ? '' : emoji,
        remove: remove,
      ),
    );
    final sent = await _sendLocked(groupId, content, control: true);
    final device = await _device();
    await _storeReaction(
      groupId,
      sent.id,
      content,
      mine: true,
      senderDeviceId: device.id,
      createdAtMicros: _micros(sent.createdAt.toDateTime()),
      epoch: sent.mlsEpoch.toInt(),
    );
    return sent;
  });

  Future<void> _storeReaction(
    String groupId,
    String messageId,
    Uint8List content, {
    required bool mine,
    required Uint8List senderDeviceId,
    required int createdAtMicros,
    required int epoch,
  }) => _store.write(
    () => _store.putMessage(
      GroupStoredMessage(
        groupId: groupId,
        messageId: messageId,
        createdAtMicros: createdAtMicros,
        mine: mine,
        epoch: epoch,
        content: content,
        senderDeviceId: senderDeviceId,
        isReaction: true,
      ),
    ),
  );

  /// This device's reaction rows of [groupId], newest first.
  Future<List<GroupStoredMessage>> reactions(String groupId) =>
      _store.reactions(groupId);

  Future<pb.GroupMessage> _sendLocked(
    String groupId,
    Uint8List content, {
    required bool control,
  }) async =>
      (await _sendLockedWithGroup(groupId, content, control: control)).$1;

  /// [_sendLocked], with the group as it was checked for the send (its
  /// member devices; no extra read).
  Future<(pb.GroupMessage, pb.Group)> _sendLockedWithGroup(
    String groupId,
    Uint8List content, {
    required bool control,
  }) async {
    final commitment = reportCommitment(content);
    for (var attempt = 0; attempt < kGroupStaleRetries; attempt++) {
      final report = await _syncLocked(groupId);
      if (!report.joined) {
        throw const GroupCryptoException(GroupCryptoFailure.notJoined);
      }
      var group = report.group ?? await _api.getGroup(groupId);
      if (group.pendingRemovalDeviceIds.isNotEmpty) {
        await _commitRemovalsLocked(groupId, group);
        group = await _api.getGroup(groupId);
      }
      final local = await _local(groupId);
      if (!(await verify(group, state: local.state)).trusted) {
        throw const GroupCryptoException(GroupCryptoFailure.untrusted);
      }
      if (group.mlsEpoch.toInt() != local.epoch) continue;

      // The ratchet moved: persist both the advanced MLS state and a durable
      // pending-send record in the same vault transaction so a dropped network
      // response followed by an `ownLeaf` echo recovers the plaintext cleanly.
      final key = await _newKey();
      Uint8List? ownDeviceId;
      final ciphertext = await _store.write(() async {
        final device = await _device();
        ownDeviceId = device.id;
        final fresh = await _local(groupId);
        final enc = await _engine().encrypt(device.state, fresh.state, content);
        await _store.putGroup(fresh.copyWith(state: enc.groupState));
        await _store.putPendingSend(
          groupId,
          GroupPendingSend(
            idempotencyKey: key,
            ciphertextDigest: _ciphertextDigest(enc.ciphertext),
            content: content,
            epoch: fresh.epoch,
            senderDeviceId: device.id,
            control: control,
          ),
        );
        return enc.ciphertext;
      });
      final pb.GroupMessage sent;
      try {
        sent = await _unknownOutcomeRetry(
          () => _api.send(
            pb.SendGroupMessageRequest(
              idempotencyKey: key,
              groupId: groupId,
              ciphertext: ciphertext,
              reportCommitment: commitment,
              mlsGeneration: Int64(kGroupGeneration),
              mlsEpoch: Int64(local.epoch),
              controlMessage: control,
            ),
          ),
        );
      } on StaleEpochException {
        await _store.write(() => _store.deletePendingSend(groupId, key));
        continue;
      }
      if (!control) {
        await _store.write(() async {
          await _store.putMessage(
            GroupStoredMessage(
              groupId: groupId,
              messageId: sent.id,
              createdAtMicros: _micros(sent.createdAt.toDateTime()),
              mine: true,
              epoch: local.epoch,
              content: content,
              // The author's device: what a later edit is checked against.
              senderDeviceId: ownDeviceId,
              expiresAtMicros: groupExpiresAtMicros(
                content,
                _micros(sent.createdAt.toDateTime()),
              ),
            ),
          );
          await _store.deletePendingSend(groupId, key);
        });
        _noteExpiring(content);
      } else {
        await _store.write(() => _store.deletePendingSend(groupId, key));
      }
      return (sent, group);
    }
    throw const GroupCryptoException(GroupCryptoFailure.busy);
  }

  // ------------------------------------------------------------------ sync

  /// Brings the group up to date on this device: joins from a welcome when it
  /// has no state, applies every listed commit in order (opening each
  /// epoch's messages before its commit moves the group on) and stores every
  /// new message.
  Future<GroupSyncReport> sync(String groupId) =>
      _locks.run(groupId, () => _syncLocked(groupId));

  Future<GroupSyncReport> _syncLocked(String groupId) async {
    var local = await _store.group(groupId);
    if (local == null) {
      await joinFromWelcomes();
      local = await _store.group(groupId);
      if (local == null) {
        // No state and no welcome: a member's device that lost it (a
        // reinstall, or an earlier gap or removal) asks to be added again.
        final group = await _api.getGroup(groupId);
        return GroupSyncReport(
          joined: false,
          rejoining: await _requestRejoin(groupId, group),
          group: group,
        );
      }
    }
    final group = await _api.getGroup(groupId);
    final me = _ownUserId();
    if (!group.members.any((m) => m.user.userId == me)) {
      await _store.write(() => _store.deleteGroup(groupId));
      return GroupSyncReport(joined: false, removed: true, group: group);
    }

    // 1. New messages, in change order.
    final fetched = <pb.GroupMessage>[];
    var token = local.sinceToken;
    var nextToken = token;
    for (var page = 0; page < kGroupMessagePagesMax; page++) {
      final resp = await _api.listMessages(
        pb.ListGroupMessagesRequest(
          groupId: groupId,
          sinceToken: token,
          pageSize: 50,
        ),
      );
      final rows = token.isEmpty ? resp.messages.reversed : resp.messages;
      fetched.addAll(rows);
      nextToken = resp.sinceToken;
      if (token.isEmpty ||
          resp.messages.length < 50 ||
          resp.sinceToken == token) {
        break;
      }
      token = resp.sinceToken;
    }
    final waiting = <pb.GroupMessage>[];
    var stored = 0;
    for (final m in fetched) {
      if (!m.encrypted) continue;
      if (m.unsent || m.ciphertextRemoved || m.ciphertext.isEmpty) {
        if (await _tombstone(groupId, m)) stored++;
        continue;
      }
      if (m.fromSelf && await _store.hasMessage(groupId, m.id)) continue;
      if (await _store.hasMessage(groupId, m.id)) continue;
      waiting.add(m);
    }

    // 2. Commits after the last applied one, each epoch's messages first.
    var complete = true;
    var after = local.afterEpoch;
    for (var page = 0; page < kGroupCommitPagesMax; page++) {
      final resp = await _api.listCommits(
        pb.ListGroupCommitsRequest(
          groupId: groupId,
          afterGeneration: Int64(kGroupGeneration),
          afterEpoch: Int64(after),
        ),
      );
      for (final c in resp.commits) {
        final current = await _local(groupId);
        final epoch = c.mlsEpoch.toInt();
        if (epoch < current.epoch) {
          after = epoch;
          continue;
        }
        if (epoch != current.epoch) {
          // A gap: the commit this state needs is gone (past commit
          // retention), so the state can never move on. It is dropped (the
          // stored messages stay) and the device asks to be added again.
          stored += await _openEpoch(
            groupId,
            group,
            waiting,
            upTo: current.epoch,
          );
          await _store.write(() => _store.deleteGroup(groupId));
          return GroupSyncReport(
            joined: false,
            rejoining: await _requestRejoin(groupId, group),
            decrypted: stored,
            complete: false,
            group: group,
          );
        }
        stored += await _openEpoch(groupId, group, waiting, upTo: epoch);
        final removed = await _applyCommit(groupId, c, me);
        if (removed) {
          // Removed from the tree while still a member (a commit that took
          // this device out without its owner leaving): ask to be added
          // again. A revoked device is refused by the server, and so is one
          // whose owner was removed meanwhile.
          return GroupSyncReport(
            joined: false,
            removed: true,
            rejoining: await _requestRejoin(groupId, group),
            decrypted: stored,
            group: group,
          );
        }
        after = epoch;
      }
      if (!resp.hasMore) break;
      if (page == kGroupCommitPagesMax - 1) complete = false;
    }

    // A commit of this device that the server did not take (its answer was
    // lost and no commit of it is listed): dropped, so the next one can be
    // built.
    final left = await _local(groupId);
    if (complete &&
        left.pending != null &&
        left.pending!.builtOn == left.epoch) {
      final fresh = await _api.getGroup(groupId);
      if (fresh.mlsEpoch.toInt() == left.epoch) await _dropPending(groupId);
    }

    // 3. What the current epoch (and the few before it) can open.
    final now = await _local(groupId);
    stored += await _openEpoch(groupId, group, waiting, upTo: now.epoch);
    if (waiting.isNotEmpty) complete = false;
    if (complete && nextToken != now.sinceToken) {
      await _store.write(() async {
        final fresh = await _local(groupId);
        await _store.putGroup(fresh.copyWith(sinceToken: nextToken));
      });
    }
    return GroupSyncReport(
      joined: true,
      epoch: now.epoch,
      decrypted: stored,
      complete: complete,
      group: group,
    );
  }

  /// Opens every waiting message of an epoch at or below [upTo] (oldest
  /// first) and removes it from [waiting]; one too old to open is stored as
  /// undecryptable. Returns how many were stored.
  Future<int> _openEpoch(
    String groupId,
    pb.Group group,
    List<pb.GroupMessage> waiting, {
    required int upTo,
  }) async {
    var stored = 0;
    final ready = [
      for (final m in waiting)
        if (m.mlsEpoch.toInt() <= upTo) m,
    ];
    for (final m in ready) {
      waiting.remove(m);
      if (await _open(groupId, group, m, current: upTo)) stored++;
    }
    return stored;
  }

  Future<bool> _open(
    String groupId,
    pb.Group group,
    pb.GroupMessage m, {
    required int current,
  }) async {
    final epoch = m.mlsEpoch.toInt();
    final createdAt = _micros(m.createdAt.toDateTime());
    if (current - epoch > kGroupPastEpochs) {
      await _store.write(
        () => _store.putMessage(
          GroupStoredMessage(
            groupId: groupId,
            messageId: m.id,
            createdAtMicros: createdAt,
            mine: m.fromSelf,
            epoch: epoch,
            state: GroupMessageLocalState.undecryptable,
          ),
        ),
      );
      return true;
    }
    MlsMessageEvent? event;
    try {
      event = await _store.write(() async {
        final device = await _device();
        final local = await _local(groupId);
        final res = await _engine().process(
          device.state,
          local.state,
          Uint8List.fromList(m.ciphertext),
        );
        if (res.event is! MlsMessageEvent) {
          throw const MlsException(
            MlsErrorCode.badInput,
            'not an application message',
          );
        }
        await _store.putGroup(local.copyWith(state: res.groupState));
        return res.event as MlsMessageEvent;
      });
    } on MlsException catch (e) {
      // A replay: already processed.
      if (e.code == MlsErrorCode.duplicate) {
        return false;
      }
      if (e.code == MlsErrorCode.ownLeaf) {
        // Own ciphertext echoed back after a dropped send response: promote
        // the durable pending-send record if present, otherwise mark
        // undecryptable so the row never stays stuck in `waiting`.
        final digest = _ciphertextDigest(Uint8List.fromList(m.ciphertext));
        final pending = await _store.pendingSends(groupId);
        GroupPendingSend? match;
        for (final p in pending) {
          if (p.ciphertextDigest == digest) {
            match = p;
            break;
          }
        }
        if (match != null) {
          final recovered = match;
          if (!recovered.control) {
            await _store.write(() async {
              await _store.putMessage(
                GroupStoredMessage(
                  groupId: groupId,
                  messageId: m.id,
                  createdAtMicros: createdAt,
                  mine: true,
                  epoch: epoch,
                  content: recovered.content,
                  senderDeviceId: recovered.senderDeviceId,
                  expiresAtMicros: groupExpiresAtMicros(
                    recovered.content,
                    createdAt,
                  ),
                ),
              );
              await _store.deletePendingSend(groupId, recovered.idempotencyKey);
            });
            _noteExpiring(recovered.content);
            return true;
          }
          await _store.write(
            () => _store.deletePendingSend(groupId, recovered.idempotencyKey),
          );
          return false;
        }
        if (m.controlMessage || await _store.hasMessage(groupId, m.id)) {
          return false;
        }
        await _store.write(
          () => _store.putMessage(
            GroupStoredMessage(
              groupId: groupId,
              messageId: m.id,
              createdAtMicros: createdAt,
              mine: m.fromSelf,
              epoch: epoch,
              state: GroupMessageLocalState.undecryptable,
            ),
          ),
        );
        return true;
      }
      event = null;
    }
    if (event == null) {
      if (m.controlMessage) return false;
      await _store.write(
        () => _store.putMessage(
          GroupStoredMessage(
            groupId: groupId,
            messageId: m.id,
            createdAtMicros: createdAt,
            mine: m.fromSelf,
            epoch: epoch,
            state: GroupMessageLocalState.undecryptable,
          ),
        ),
      );
      return true;
    }
    final content = event.plaintext;
    var check = checkMessageContentDetail(
      content,
      Uint8List.fromList(m.reportCommitment),
    ).storedName;
    final sender = utf8.decode(event.senderDeviceId, allowMalformed: true);
    if (!_devicesOf(group, m.senderId).contains(sender)) check = 'unverified';
    if (m.controlMessage) {
      final d = decodeMessageContentLenient(content);
      // A reaction, from an authenticated member device: kept as a row the
      // feed folds into counts (audit PR 3.2).
      if (d.reaction != null && check == 'ok') {
        await _storeReaction(
          groupId,
          m.id,
          content,
          mine: m.fromSelf,
          senderDeviceId: event.senderDeviceId,
          createdAtMicros: createdAt,
          epoch: epoch,
        );
        return true;
      }
      // A timer change, from an authenticated member device (audit PR 3.4).
      final ttl = groupTimerChangeOf(content);
      if (ttl != null && check == 'ok') {
        await _storeTimer(
          groupId,
          m.id,
          content,
          ttl,
          mine: m.fromSelf,
          senderDeviceId: event.senderDeviceId,
          createdAtMicros: createdAt,
          epoch: epoch,
        );
        return true;
      }
      final edit = d.edit;
      if (edit != null && check == 'ok') {
        await _applyEdit(
          groupId,
          edit.targetMessageId,
          edit.newText,
          mine: m.fromSelf,
          editorDeviceId: sender,
          editorDevices: _devicesOf(group, m.senderId).toList(),
          editCreatedAtMicros: createdAt,
        );
      }
      return false;
    }
    await _store.write(
      () => _store.putMessage(
        GroupStoredMessage(
          groupId: groupId,
          messageId: m.id,
          createdAtMicros: createdAt,
          mine: m.fromSelf,
          epoch: epoch,
          content: content,
          check: check,
          senderDeviceId: event!.senderDeviceId,
          expiresAtMicros: groupExpiresAtMicros(content, createdAt),
        ),
      ),
    );
    _noteExpiring(content);
    return true;
  }

  void _noteExpiring(Uint8List content) {
    if (groupExpiresAtMicros(content, 0) != null) _onExpiringStored?.call();
  }

  /// An edit applies only to a stored, visible message written by the
  /// edit's own author, inside the edit window (the server checks nothing of
  /// an encrypted edit, so every rule is here):
  ///
  /// - the editor is the MLS-authenticated sender, already bound to the
  ///   sending user's devices (`check == 'ok'`) by the caller;
  /// - the target was sent by that same user: its stored sender device is
  ///   [editorDeviceId] or one of [editorDevices] (the editor's devices in
  ///   the group). A target with no stored device (rows from before this
  ///   rule) takes only this user's own edit of their own message;
  /// - [editCreatedAtMicros] is at most `kMaxEditAgeMicros` (15 minutes
  ///   plus 5 of slack, as for one-to-one chats) after the target.
  Future<void> _applyEdit(
    String groupId,
    String targetId,
    String newText, {
    required bool mine,
    required String editorDeviceId,
    required List<String> editorDevices,
    required int editCreatedAtMicros,
  }) => _store.write(() async {
    final target = await _store.message(groupId, targetId);
    if (target == null ||
        target.state != GroupMessageLocalState.visible ||
        target.mine != mine) {
      return;
    }
    final author = target.senderDeviceId;
    if (author == null) {
      if (!(target.mine && mine)) return;
    } else {
      final authorId = utf8.decode(author, allowMalformed: true);
      if (authorId != editorDeviceId && !editorDevices.contains(authorId)) {
        return;
      }
    }
    if (editCreatedAtMicros - target.createdAtMicros > kMaxEditAgeMicros) {
      return;
    }
    final old = decodeMessageContentLenient(target.content!);
    final reportKey = old.reportKey;
    if (reportKey == null || reportKey.length != kReportKeyBytes) return;
    await _store.putMessage(
      GroupStoredMessage(
        groupId: groupId,
        messageId: targetId,
        createdAtMicros: target.createdAtMicros,
        mine: target.mine,
        epoch: target.epoch,
        // The edit changes the text (a photo's caption) and keeps the rest,
        // the photo included; written as the one-to-one edit is, without the
        // send-time size check (an edited caption beside a photo can pass
        // 4096 bytes, and the edit must still apply).
        content: pb.MessageContent(
          text: newText,
          reportKey: reportKey,
          replyToMessageId: old.replyToMessageId,
          media: old.media,
        ).writeToBuffer(),
        check: target.check,
        senderDeviceId: target.senderDeviceId,
        editedAtMicros: _micros(_now()),
        expiresAtMicros: target.expiresAtMicros,
      ),
    );
  });

  Future<bool> _tombstone(String groupId, pb.GroupMessage m) async {
    final old = await _store.message(groupId, m.id);
    if (old != null && old.state == GroupMessageLocalState.removed) {
      return false;
    }
    if (old != null &&
        !m.unsent &&
        old.state == GroupMessageLocalState.visible) {
      return false; // the ciphertext expired on the server; the local copy stays
    }
    await _store.write(
      () => _store.putMessage(
        GroupStoredMessage(
          groupId: groupId,
          messageId: m.id,
          createdAtMicros: _micros(m.createdAt.toDateTime()),
          mine: m.fromSelf,
          epoch: m.mlsEpoch.toInt(),
          state: m.unsent
              ? GroupMessageLocalState.removed
              : GroupMessageLocalState.undecryptable,
        ),
      ),
    );
    return true;
  }

  /// Applies one listed commit (or confirms this device's own pending one).
  /// True when it removed this device (the state is deleted).
  Future<bool> _applyCommit(String groupId, pb.GroupCommit c, String me) =>
      _store.write(() async {
        final device = await _device();
        final local = await _local(groupId);
        final engine = _engine();
        final pending = local.pending;
        if (pending != null && pending.builtOn == c.mlsEpoch.toInt()) {
          if (c.senderId == me && _sameBytes(pending.commit, c.commit)) {
            final state = await engine.confirmCommit(device.state, local.state);
            await _store.putGroup(
              local.copyWith(
                state: state,
                epoch: local.epoch + 1,
                afterEpoch: c.mlsEpoch.toInt(),
                clearPending: true,
              ),
            );
            return false;
          }
        }
        var state = local.state;
        if (pending != null) {
          state = await engine.discardCommit(device.state, state);
        }
        final ProcessResult res;
        try {
          res = await engine.process(
            device.state,
            state,
            Uint8List.fromList(c.commit),
          );
        } on MlsException catch (e) {
          if (e.code == MlsErrorCode.evicted) {
            await _store.deleteGroup(groupId);
            return true;
          }
          rethrow;
        }
        final event = res.event;
        if (event is MlsCommitEvent && event.selfRemoved) {
          await _store.deleteGroup(groupId);
          return true;
        }
        final epoch = event is MlsCommitEvent ? event.epoch : local.epoch + 1;
        await _store.putGroup(
          local.copyWith(
            state: res.groupState,
            epoch: epoch,
            afterEpoch: c.mlsEpoch.toInt(),
            clearPending: true,
          ),
        );
        return false;
      });

  /// Renews this device's leaf in [groupId] when it is [kGroupSelfUpdateEvery]
  /// old: a self-update commit (an empty commit with an update path), so a
  /// key taken from this device stops opening the group's new messages
  /// (post-compromise security, audit PR 3.6). A group seen for the first
  /// time counts as renewed now (as one-to-one chats: the 30 days start then,
  /// so every member does not commit at once). Called on open and after a
  /// send, never from a timer; one commit per device per group per 30 days.
  /// Answers whether a commit was made. A race (another commit first) or
  /// being offline is left for the next call.
  Future<bool> selfUpdateIfDue(String groupId) => _locks.run(groupId, () async {
    final local = await _store.group(groupId);
    if (local == null || local.pending != null) return false;
    final now = _micros(_now());
    final last = await _store.lastSelfUpdate(groupId);
    if (last == null) {
      await _store.write(() => _store.putLastSelfUpdate(groupId, now));
      return false;
    }
    final age = now - last;
    if (age >= 0 && age < kGroupSelfUpdateEvery.inMicroseconds) return false;
    try {
      await _changeLocked(groupId, (local, g, device) async {
        final built = await _engine().selfUpdate(device.state, local.state);
        return _Step(built, (change, key) async {
          await _api.commit(
            pb.CommitGroupRequest(
              idempotencyKey: key,
              groupId: groupId,
              mlsGeneration: Int64(kGroupGeneration),
              mlsEpoch: Int64(local.epoch),
              change: change,
            ),
          );
          return g;
        });
      });
    } on GroupCryptoException catch (e) {
      if (e.failure == GroupCryptoFailure.busy) return false;
      rethrow;
    }
    await _store.write(
      () => _store.putLastSelfUpdate(groupId, _micros(_now())),
    );
    return true;
  });

  /// Removes the devices of people who left (any member may; the first
  /// commit wins and the others catch up).
  Future<void> _commitRemovalsLocked(String groupId, pb.Group group) async {
    final pending = [...group.pendingRemovalDeviceIds];
    try {
      await _changeLocked(groupId, (local, g, device) async {
        final tree = await _treeDevices(local.state);
        final remove = [
          for (final id in pending)
            if (tree.contains(id)) Uint8List.fromList(utf8.encode(id)),
        ];
        final engine = _engine();
        final built = remove.isEmpty
            ? await engine.selfUpdate(device.state, local.state)
            : await engine.commitChange(
                device.state,
                local.state,
                removeDeviceIds: remove,
              );
        return _Step(built, (change, key) async {
          await _api.commit(
            pb.CommitGroupRequest(
              idempotencyKey: key,
              groupId: groupId,
              mlsGeneration: Int64(kGroupGeneration),
              mlsEpoch: Int64(local.epoch),
              change: change,
              removedDeviceIds: pending,
            ),
          );
          return g;
        });
      }, skipRemovals: true);
    } on GroupCryptoException catch (e) {
      if (e.failure != GroupCryptoFailure.busy) rethrow;
    }
  }

  /// One membership commit, built on the current epoch: catch up, remove the
  /// leavers' devices first (unless this is that removal), build, store as
  /// pending, send, confirm. A newer epoch drops the commit and starts again.
  Future<pb.Group> _changeLocked(
    String groupId,
    Future<_Step> Function(GroupLocal local, pb.Group group, GroupDevice device)
    build, {
    bool skipRemovals = false,
  }) async {
    for (var attempt = 0; attempt < kGroupStaleRetries; attempt++) {
      final report = await _syncLocked(groupId);
      if (!report.joined) {
        throw const GroupCryptoException(GroupCryptoFailure.notJoined);
      }
      var group = report.group ?? await _api.getGroup(groupId);
      if (!skipRemovals && group.pendingRemovalDeviceIds.isNotEmpty) {
        await _commitRemovalsLocked(groupId, group);
        group = await _api.getGroup(groupId);
      }
      final local = await _local(groupId);
      if (group.mlsEpoch.toInt() != local.epoch) continue;
      final device = await _device();
      final step = await build(local, group, device);
      final change = pb.GroupMlsChange(
        commit: step.built.commit,
        welcome: step.built.welcome,
        welcomeDeviceIds: step.welcomeIds,
        senderDeviceId: utf8.decode(device.id),
      );
      await _store.write(
        () => _store.putGroup(
          local.copyWith(
            state: step.built.groupState,
            pending: GroupPendingCommit(
              builtOn: local.epoch,
              commit: step.built.commit,
            ),
          ),
        ),
      );
      final key = await _newKey();
      try {
        final result = await _unknownOutcomeRetry(() => step.send(change, key));
        await _store.write(() async {
          final fresh = await _device();
          final pendingLocal = await _local(groupId);
          if (pendingLocal.pending == null) {
            return; // already confirmed by a catch-up
          }
          final state = await _engine().confirmCommit(
            fresh.state,
            pendingLocal.state,
          );
          await _store.putGroup(
            pendingLocal.copyWith(
              state: state,
              epoch: local.epoch + 1,
              afterEpoch: local.epoch,
              clearPending: true,
            ),
          );
        });
        return result;
      } on NetworkException {
        rethrow; // left pending: the next catch-up confirms or drops it
      } on AppException catch (e) {
        await _dropPending(groupId);
        if (e is StaleEpochException) continue;
        rethrow;
      }
    }
    throw const GroupCryptoException(GroupCryptoFailure.busy);
  }

  Future<void> _dropPending(String groupId) => _store.write(() async {
    final local = await _store.group(groupId);
    if (local == null || local.pending == null) return;
    final device = await _device();
    final state = await _engine().discardCommit(device.state, local.state);
    await _store.putGroup(local.copyWith(state: state, clearPending: true));
  });

  // -------------------------------------------------------------- welcomes

  /// Joins every group this device was welcomed to and acknowledges the
  /// welcomes. Returns the groups joined.
  Future<List<String>> joinFromWelcomes() => _locks.run(_welcomeLock, () async {
    final device = await _device();
    final deviceId = utf8.decode(device.id);
    final resp = await _api.listWelcomes(deviceId);
    final joined = <String>[];
    final done = <String>[];
    for (final w in resp.welcomes) {
      var shouldAck = false;
      var didJoin = false;
      try {
        await _store.write(() async {
          // Check inside the write transaction to avoid TOCTOU with concurrent
          // sync/leave operations.
          if (await _store.group(w.groupId) != null) {
            shouldAck = true;
            return;
          }
          final fresh = await _device();
          final res = await _engine().joinFromWelcome(
            fresh.state,
            Uint8List.fromList(w.welcome),
          );
          await _store.putDeviceState(res.deviceState);
          await _store.putGroup(
            GroupLocal(
              groupId: w.groupId,
              epoch: res.epoch,
              state: res.groupState,
              afterEpoch: w.mlsEpoch.toInt(),
            ),
          );
          didJoin = true;
          shouldAck = true;
        });
        if (didJoin) joined.add(w.groupId);
      } on MlsException catch (e) {
        // Only acknowledge permanently unusable welcomes; keep welcomes on
        // transient engine failures (deadline, unavailable, internal) so the
        // next pass can retry.
        if (_isPermanentWelcomeError(e.code)) {
          shouldAck = true;
        }
      }
      if (shouldAck) done.add(w.id);
    }
    for (var i = 0; i < done.length; i += 50) {
      final ids = done.sublist(i, i + 50 > done.length ? done.length : i + 50);
      await _api.ackWelcomes(
        pb.AckGroupWelcomesRequest(
          idempotencyKey: await _newKey(),
          deviceId: deviceId,
          ids: ids,
        ),
      );
    }
    return joined;
  });

  // ---------------------------------------------------------------- checks

  /// Compares the MLS tree with the server's member list ([state]: the
  /// group state, read from the store when null).
  Future<GroupTrust> verify(pb.Group group, {Uint8List? state}) async {
    final s = state ?? (await _store.group(group.id))?.state;
    if (s == null) {
      return const GroupTrust(unknownDevices: [], membersWithoutDevice: []);
    }
    final tree = await _treeDevices(s);
    final known = <String>{
      for (final m in group.members) ...m.deviceIds,
      ...group.pendingRemovalDeviceIds,
    };
    return GroupTrust(
      unknownDevices: [
        for (final d in tree)
          if (!known.contains(d)) d,
      ],
      membersWithoutDevice: [
        for (final m in group.members)
          if (!m.deviceIds.any(tree.contains)) m.user.userId,
      ],
    );
  }

  /// One stored message of [groupId] on this device, or null.
  Future<GroupStoredMessage?> stored(String groupId, String messageId) =>
      _store.message(groupId, messageId);

  /// The decrypted messages of [groupId] on this device, newest first.
  Future<List<GroupStoredMessage>> messages(String groupId, {int limit = 50}) =>
      _store.messages(groupId, limit: limit);

  // --------------------------------------------------------------- helpers

  Future<Set<String>> _treeDevices(Uint8List state) async {
    final d = await _engine().describe(state);
    return {
      for (final m in d.members) utf8.decode(m.deviceId, allowMalformed: true),
    };
  }

  Iterable<String> _devicesOf(pb.Group group, String userId) sync* {
    for (final m in group.members) {
      if (m.user.userId == userId) yield* m.deviceIds;
    }
  }

  Future<GroupDevice> _device() async {
    final d = await _store.device();
    if (d == null) {
      throw const GroupCryptoException(GroupCryptoFailure.unavailable);
    }
    return d;
  }

  Future<GroupLocal> _local(String groupId) async {
    final l = await _store.group(groupId);
    if (l == null) {
      throw const GroupCryptoException(GroupCryptoFailure.notJoined);
    }
    return l;
  }

  /// The key devices of [userIds], each as one [DeviceList] (unreadable when
  /// the server left the user out or listed a malformed or repeated entry),
  /// read fresh with `GetKeyDevices` in batches of [kDirectoryBatchUsers].
  /// [groupId]: every other user shares that encrypted group with the caller.
  /// A refusal (CANNOT_MESSAGE, a limit, offline) is rethrown.
  Future<Map<String, DeviceList>> _lookUp(
    Iterable<String> userIds, {
    String groupId = '',
  }) async {
    final ids = {...userIds}.toList();
    final out = <String, DeviceList>{};
    for (var i = 0; i < ids.length; i += kDirectoryBatchUsers) {
      final batch = ids.sublist(
        i,
        i + kDirectoryBatchUsers > ids.length
            ? ids.length
            : i + kDirectoryBatchUsers,
      );
      final resp = await _keys.devices(userIds: batch, groupId: groupId);
      final now = _now();
      for (var j = 0; j < batch.length; j++) {
        // Same order as asked; a short answer leaves the rest unknown.
        if (resp.users.length != batch.length) {
          out[batch[j]] = const DeviceList.unreadable();
          continue;
        }
        try {
          out[batch[j]] = DeviceList(
            ListState.readable,
            directoryDevicesOf(resp.users[j].devices, now),
            now,
          );
        } on FormatException {
          out[batch[j]] = const DeviceList.unreadable();
        }
      }
    }
    return out;
  }

  /// Reads the directory of [memberIds] and the caller once, before any key
  /// package is claimed, so a member who cannot be added costs no one a
  /// package (audit K-1). Throws [GroupCryptoFailure.memberHasNoDevice] for
  /// the first member whose list is unreadable or holds no active device.
  Future<Map<String, DeviceList>> _usableDevicesOrThrow(
    List<String> memberIds,
  ) async {
    final lists = await _lookUp([...memberIds, _ownUserId()]);
    for (final uid in memberIds) {
      final list = lists[uid];
      if (list == null ||
          !list.readable ||
          !list.devices.any((d) => !d.inactive)) {
        throw GroupCryptoException(GroupCryptoFailure.memberHasNoDevice, uid);
      }
    }
    return lists;
  }

  /// One key package per device of [userId] that has one, each checked as a
  /// one-to-one claim is ([checkGroupClaims], audit K-1): the package's
  /// credential names the claimed device id and signature key, the directory
  /// (read fresh, or [lists] when the caller just read it) lists that id with
  /// that key and not inactive or held, no id or key is repeated, it is not
  /// this device, and another user's device is not one of the caller's. A
  /// package that fails any check is skipped; never retried (a claim
  /// consumes).
  /// [groupId]: [userId] is a co-member of that encrypted group, so the
  /// server does not ask the one-to-one messaging permission.
  Future<List<_Claimed>> _claim(
    String userId, {
    String excludeDeviceId = '',
    bool optional = false,
    String groupId = '',
    Map<String, DeviceList>? lists,
  }) async {
    final me = _ownUserId();
    final Uint8List thisDeviceId;
    final kpb.ClaimKeyPackagesResponse resp;
    final Map<String, DeviceList> directory;
    try {
      thisDeviceId = (await _device()).id;
      directory = lists ?? await _lookUp([userId, me], groupId: groupId);
      resp = await _keys.claim(
        userId: userId,
        excludeDeviceId: excludeDeviceId,
        idempotencyKey: await _newKey(),
        groupId: groupId,
      );
    } on AppException {
      if (optional) return const [];
      rethrow;
    }
    final inspected = <KeyPackageInfo?>[];
    for (final p in resp.keyPackages) {
      if (!p.hasKeyPackage_4 || p.keyPackage.isEmpty) {
        inspected.add(null);
        continue;
      }
      try {
        inspected.add(
          await _engine().inspectKeyPackage(Uint8List.fromList(p.keyPackage)),
        );
      } on MlsException {
        inspected.add(null);
      }
    }
    return [
      for (final u in checkGroupClaims(
        mine: userId == me,
        claimed: resp.keyPackages,
        inspected: inspected,
        directory: directory[userId] ?? const DeviceList.unreadable(),
        ownList: directory[me] ?? const DeviceList.unreadable(),
        thisDeviceId: thisDeviceId,
      ))
        _Claimed(u.deviceId, u.keyPackage),
    ];
  }

  /// Repeats [call] when its answer was lost; the call must be replayable
  /// (same idempotency key and bytes on every try).
  Future<T> _unknownOutcomeRetry<T>(Future<T> Function() call) async {
    for (var i = 0; ; i++) {
      try {
        return await call();
      } on NetworkException {
        if (i >= kGroupUnknownOutcomeRetries) rethrow;
      }
    }
  }

  static bool _isPermanentWelcomeError(MlsErrorCode code) => switch (code) {
    MlsErrorCode.badInput ||
    MlsErrorCode.corruptState ||
    MlsErrorCode.wrongEpoch ||
    MlsErrorCode.evicted ||
    MlsErrorCode.duplicate => true,
    MlsErrorCode.pendingCommit ||
    MlsErrorCode.noPendingCommit ||
    MlsErrorCode.ownLeaf ||
    MlsErrorCode.internal ||
    MlsErrorCode.deadline ||
    MlsErrorCode.unavailable => false,
  };

  static String _ciphertextDigest(Uint8List ciphertext) =>
      base64Encode(sha256.convert(ciphertext).bytes);

  static int _micros(DateTime t) => t.microsecondsSinceEpoch;

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

class _Step {
  const _Step(this.built, this.send, {this.welcomeIds = const []});

  final CommitResult built;
  final Future<pb.Group> Function(pb.GroupMlsChange change, String key) send;
  final List<String> welcomeIds;
}

class _Claimed {
  const _Claimed(this.deviceId, this.keyPackage);

  final String deviceId;
  final Uint8List keyPackage;
}

/// The disappearing-messages timers a group offers (as one-to-one chats).
const kGroupTimerChoices = <int>[0, 86400, 604800, 7776000];

/// When a group message stored now disappears: the server's send time plus
/// the timer the sender's device put in it (never the sender's clock), at most
/// 90 days; null when it carries none.
int? groupExpiresAtMicros(Uint8List content, int createdAtMicros) {
  final ttl = _contentOf(content)?.ttlSeconds.toInt() ?? 0;
  if (ttl <= 0) return null;
  return createdAtMicros +
      (ttl > kGroupMaxTimerSeconds ? kGroupMaxTimerSeconds : ttl) * 1000000;
}

/// The longest timer a group message takes (90 days).
const kGroupMaxTimerSeconds = 90 * 24 * 60 * 60;

/// The timer a timer-change control message sets, clamped to 0-90 days;
/// null for any other content.
int? groupTimerChangeOf(Uint8List content) {
  final c = _contentOf(content);
  if (c == null || !c.hasTtlUpdate()) return null;
  final ttl = c.ttlUpdate.ttlSeconds.toInt();
  return ttl <= 0
      ? 0
      : (ttl > kGroupMaxTimerSeconds ? kGroupMaxTimerSeconds : ttl);
}

pb.MessageContent? _contentOf(Uint8List content) {
  try {
    return pb.MessageContent.fromBuffer(content);
  } on Object {
    return null;
  }
}

/// How often a device renews its leaf in each encrypted group (as
/// one-to-one chats).
const kGroupSelfUpdateEvery = Duration(days: 30);
