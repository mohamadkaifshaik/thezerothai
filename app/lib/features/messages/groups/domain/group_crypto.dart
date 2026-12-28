import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter/foundation.dart' show setEquals;

import '../../../../core/crypto/crypto_engine.dart';
import '../../../../core/crypto/crypto_types.dart';
import '../../../../core/crypto/mls_derivations.dart' show reportCommitment;
import '../../../../core/crypto/mls_pair.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/vault/keyed_mutex.dart';
import '../../../../core/vault/secure_vault.dart'
    show MessageRowCache, kMaxEditsPerMessage;
import '../../../../gen/dzeroth/keys/v1/keys.pb.dart' as kpb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart'
    show GroupEncryption, GroupEventKind;
import '../../../keys/domain/device_code.dart' show deviceCode;
import '../../domain/message_controls.dart';
import '../../domain/e2ee/device/device_directory.dart'
    show DeviceList, ListState, directoryDevicesOf, kDirectoryBatchUsers;
import '../../domain/e2ee/membership/group_claims.dart' show checkGroupClaims;
import '../../domain/e2ee/pipeline/pipeline_support.dart' show retryAfterOf;
import '../../domain/e2ee/receiver/deferred_record.dart' show kDeferredStrikes;
import '../../domain/e2ee/receiver/mls_control_processor.dart'
    show kMaxEditAgeMicros;
import '../../domain/e2ee/pipeline/encrypted_messaging.dart' show UnsentDiscard;
import '../../domain/e2ee/sender/encrypted_sender.dart'
    show sendErrorName, sendOutcomeUnknown;
import '../../domain/e2ee/sender/message_content_codec.dart';
import '../groups_feature_flag.dart' show kMaxGroupDevices;
import 'group_crypto_ports.dart';

part 'group_outbox.dart';
part 'group_repair.dart';
part 'welcome_inbox.dart';

/// The epochs behind the current one whose messages the engine can still
/// open (`MAX_PAST_EPOCHS` in crypto/dzmls).
const int kGroupPastEpochs = 3;

/// `ListGroupCommits` pages one catch-up pass follows (50 commits a page).
const int kGroupCommitPagesMax = 20;

/// `ListGroupMessages` pages one sync pass follows.
const int kGroupMessagePagesMax = 10;

/// The largest commit or welcome a device can process, and the server takes
/// (`MAX_WIRE_LEN` in crypto/dzmls).
const int kGroupWireMax = 64 * 1024;

/// How many people's key packages are claimed at a time.
const int kGroupClaimsAtOnce = 4;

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

  /// The message has every edit it can have ([kMaxEditsPerMessage]).
  editLimit,

  /// A reset is not possible now: no other member has a device that can
  /// receive encrypted messages.
  nobodyToAdd,

  /// The group has [kMaxGroupDevices] devices, or the change would need a
  /// commit or welcome larger than a device can process ([kGroupWireMax]).
  /// Nothing was sent.
  groupFull,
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
    this.repair,
    this.retryAfter,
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

  /// The commit this device is stopped at: it reads nothing new until a
  /// member's welcome or an admin's reset brings it back ([rejoining]).
  final GroupRepair? repair;

  /// The engine failed in a way that may pass: what it failed on is kept and
  /// tried again by a sync after this long.
  final Duration? retryAfter;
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
/// - A message of the outbox ([GroupOutbox]) is stored before it is encrypted,
///   and as encrypted before it is sent; every try sends the same bytes under
///   the same key.
/// - An engine failure that may pass never costs a message: what failed is
///   tried again, a few times ([kDeferredStrikes]) while the engine answers
///   otherwise and without limit while it does not.
/// - A listed commit that cannot be applied stops this device where it is
///   ([GroupSyncReport.repair]); it asks to be added again. An admin may start
///   the next generation ([GroupReset.resetEncryption]); every device then
///   opens what it still can of the old one and moves over.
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
    Future<void> Function(Duration) ackDelay = Future<void>.delayed,
    int Function()? welcomeDevicesMax,
    int maxDevices = kMaxGroupDevices,
  }) : _welcomes = _WelcomeInbox(store, engine, api, newKey, ackDelay),
       _store = store,
       _onExpiringStored = onExpiringStored,
       _ownDeviceIds = ownDeviceIds,
       _engine = engine,
       _api = api,
       _keys = keys,
       _welcomeDevicesMax =
           welcomeDevicesMax ?? (() => kGroupWelcomeDevicesMax),
       _maxDevices = maxDevices,
       _ownUserId = ownUserId,
       _newKey = newKey,
       _now = now;

  final _WelcomeInbox _welcomes;
  final GroupStateStore _store;
  final CryptoEngine Function() _engine;
  final GroupApi _api;
  final GroupKeyClaims _keys;

  /// The most devices one commit welcomes: what the server takes.
  final int Function() _welcomeDevicesMax;

  /// The most devices a group holds ([kMaxGroupDevices]).
  final int _maxDevices;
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
    _welcomes.clearSession();
    _ownDevicesCache = null;
    _ownDevicesAt = null;
    _session++;
    _drains.clear();
    _drainAgain.clear();
    _sendErrors.clear();
  }

  // What [GroupOutbox] keeps in memory.

  /// Counts the sessions: a drain of an earlier one stops at its next step.
  int _session = 0;
  final Map<String, Future<GroupDrain>> _drains = {};
  final Set<String> _drainAgain = {};

  /// The typed refusal of a row, by its local id (its name is stored).
  final Map<String, AppException> _sendErrors = {};
  final StreamController<GroupOutboxEvent> _outboxEvents =
      StreamController.broadcast();

  static const String _createLock = '\u0000create';

  // ---------------------------------------------------------------- create

  /// Creates an encrypted group of [memberIds] (not the caller) named [name].
  /// Every member must have at least one device that can receive encrypted
  /// messages ([GroupCryptoFailure.memberHasNoDevice] otherwise); their
  /// other devices and the caller's are added while there is room
  /// ([kMaxGroupDevices]). [GroupCryptoFailure.groupFull] when the people alone
  /// do not fit.
  ///
  /// A create whose answer never came is settled first. When it was for the
  /// same group (the person tapped Create again), its group is the answer, not
  /// a second one; while it still cannot be settled this throws the
  /// [NetworkException] and keeps it, since the server may already have that
  /// group and only the kept state opens it.
  Future<pb.Group> createGroup({
    required String name,
    required List<String> memberIds,
    String beaconId = '',
  }) => _locks.run(_createLock, () async {
    final pending = await _store.pendingCreate();
    if (pending != null) {
      final settled = await _settleCreateLocked(pending);
      final asked = pending.request;
      if (settled != null &&
          asked.name == name &&
          asked.beaconId == beaconId &&
          setEquals(asked.memberIds.toSet(), memberIds.toSet())) {
        return settled;
      }
    }
    final device = await _device();
    final ownId = utf8.decode(device.id);
    final room = _maxDevices - 1;
    if (memberIds.length > room) {
      throw const GroupCryptoException(GroupCryptoFailure.groupFull);
    }
    final lists = await _usableDevicesOrThrow(memberIds);
    final claimed = await _claimNew(memberIds, lists);
    final own = await _claim(
      _ownUserId(),
      excludeDeviceId: ownId,
      optional: true,
      lists: lists,
    );
    final (first, rest) = _firstWelcomes([...claimed, own], room);

    final engine = _engine();
    final groupId = await engine.randomBytes(32);
    final empty = await engine.createGroup(device.state, groupId);
    final (built, packages) = await _commitAdding(
      device.state,
      empty,
      first,
      needed: memberIds.length,
    );
    final request = pb.CreateGroupRequest(
      idempotencyKey: await _newKey(),
      name: name,
      memberIds: memberIds,
      beaconId: beaconId,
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
    final group = await _finishCreate(request, built.groupState);
    _addRest(group.id, [...first.skip(packages.length), ...rest]);
    return group;
  });

  /// Sends a create a killed launch left unanswered again (same key, same
  /// bytes): the server answers the group it made, or refuses for good.
  Future<void> resumePendingCreate() =>
      _locks.run(_createLock, _resumeCreateLocked);

  Future<void> _resumeCreateLocked() async {
    final pending = await _store.pendingCreate();
    if (pending == null) return;
    try {
      await _settleCreateLocked(pending);
    } on NetworkException {
      // Still unknown: kept for the next launch.
    }
  }

  /// The group of [pending], or null when the server refused it for good. A
  /// [NetworkException] leaves it pending.
  Future<pb.Group?> _settleCreateLocked(GroupPendingCreate pending) async {
    try {
      return await _finishCreate(pending.request, pending.state);
    } on NetworkException {
      rethrow;
    } on AppException {
      return null; // _finishCreate cleared it.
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
  /// [GroupCryptoFailure.groupFull] when the group has no room for a device of
  /// each.
  Future<pb.Group> addMembers(String groupId, List<String> userIds) async {
    var rest = const <_Claimed>[];
    final changed = await _locks.run(groupId, () async {
      List<List<_Claimed>>? claimed;
      return _changeLocked(groupId, (local, group, device) async {
        // Asked here, after the removals, where the tree is the one the add is
        // built on; and before the claims, so a full group costs no one a
        // package.
        final room = _maxDevices - (await _treeDevices(local.state)).length;
        if (userIds.length > room) {
          throw const GroupCryptoException(GroupCryptoFailure.groupFull);
        }
        // New members are not in the group yet: no group id on these calls.
        // Claimed once: another try after a race uses the same packages.
        final perPerson = claimed ??= await _claimNew(
          userIds,
          await _usableDevicesOrThrow(userIds),
        );
        final (first, left) = _firstWelcomes(perPerson, room);
        final (built, packages) = await _commitAdding(
          device.state,
          local.state,
          first,
          needed: userIds.length,
        );
        rest = [...first.skip(packages.length), ...left];
        return _Step(
          built,
          (change, key) => _api.addMembers(
            pb.AddGroupMembersRequest(
              idempotencyKey: key,
              groupId: groupId,
              memberIds: userIds,
              mls: change,
              mlsGeneration: Int64(local.generation),
              mlsEpoch: Int64(local.epoch),
            ),
          ),
          welcomeIds: [for (final p in packages) p.deviceId],
        );
      });
    });
    // Not before: it takes the group's lock itself.
    _addRest(groupId, rest);
    return changed;
  }

  /// A key package of each device of each of [userIds], who are to join: at
  /// least one each, or [GroupCryptoFailure.memberHasNoDevice].
  Future<List<List<_Claimed>>> _claimNew(
    List<String> userIds,
    Map<String, DeviceList> lists,
  ) => _someAtOnce(userIds, (uid) async {
    final claimed = await _claim(uid, lists: lists);
    if (claimed.isEmpty) {
      throw GroupCryptoException(GroupCryptoFailure.memberHasNoDevice, uid);
    }
    return claimed;
  });

  static Future<List<T>> _someAtOnce<T>(
    List<String> userIds,
    Future<T> Function(String userId) one,
  ) async {
    final out = <T>[];
    for (var i = 0; i < userIds.length; i += kGroupClaimsAtOnce) {
      out.addAll(
        await Future.wait(
          userIds.skip(i).take(kGroupClaimsAtOnce).map(one),
          eagerError: true,
        ),
      );
    }
    return out;
  }

  /// What one commit welcomes, and what is left for the next ones: a device
  /// of each person first (the server wants everyone welcomed), then their
  /// others, [room] at most. A device past that is left out: the group cannot
  /// hold it.
  (List<_Claimed>, List<_Claimed>) _firstWelcomes(
    List<List<_Claimed>> perPerson,
    int room,
  ) {
    final all = [
      for (final p in perPerson) ...p.take(1),
      for (final p in perPerson) ...p.skip(1),
    ].take(room);
    final max = _welcomeDevicesMax();
    return (all.take(max).toList(), all.skip(max).toList());
  }

  static bool _fits(CommitResult built) =>
      math.max(built.commit.length, built.welcome?.length ?? 0) <=
      kGroupWireMax;

  /// Builds the commit that adds [packages], or fewer of them when a device
  /// could not process it ([kGroupWireMax]); the first [needed] are never left
  /// out. Answers it with the ones it adds.
  /// [GroupCryptoFailure.groupFull] when even those are too many.
  Future<(CommitResult, List<_Claimed>)> _commitAdding(
    Uint8List deviceState,
    Uint8List groupState,
    List<_Claimed> packages, {
    int needed = 1,
  }) async {
    var add = packages;
    while (true) {
      final built = await _engine().commitChange(
        deviceState,
        groupState,
        addKeyPackages: [for (final p in add) p.keyPackage],
      );
      if (_fits(built)) return (built, add);
      if (add.length <= needed) {
        throw const GroupCryptoException(GroupCryptoFailure.groupFull);
      }
      // The welcome holds the whole tree: a large group leaves less room.
      add = add.sublist(0, math.max(needed, add.length ~/ 2));
    }
  }

  /// Adds the devices that did not fit the first commit, meanwhile. Best
  /// effort: one that is left out is added by another device of its owner
  /// ([addOwnDevices]).
  void _addRest(String groupId, List<_Claimed> rest) {
    if (rest.isEmpty) return;
    final session = _session;
    unawaited(
      _locks
          .run(groupId, () async {
            if (session != _session) return;
            await _addLocked(
              groupId,
              rest,
              (group, p) => group.members.any((m) => m.user.userId == p.userId),
            );
          })
          .catchError((Object _) {}),
    );
  }

  /// Adds those of [packages] that are [wanted] in the group as it is then and
  /// not in its tree yet, in as many commits as they need. Answers how many
  /// were added.
  Future<int> _addLocked(
    String groupId,
    List<_Claimed> packages,
    bool Function(pb.Group group, _Claimed p) wanted,
  ) async {
    var left = packages;
    var added = 0;
    while (left.isNotEmpty) {
      var add = const <_Claimed>[];
      try {
        await _changeLocked(groupId, (local, g, device) async {
          // After the removals: only what is still wanted, not in the tree, and
          // has room there.
          final tree = await _treeDevices(local.state);
          final room = math.max(0, _maxDevices - tree.length);
          final fitting = [
            for (final p in left)
              if (wanted(g, p) && !tree.contains(p.deviceId)) p,
          ].take(math.min(room, _welcomeDevicesMax())).toList();
          if (fitting.isEmpty) {
            throw const GroupCryptoException(GroupCryptoFailure.busy);
          }
          final CommitResult built;
          (built, add) = await _commitAdding(
            device.state,
            local.state,
            fitting,
          );
          return _Step(built, (change, key) async {
            await _api.commit(
              pb.CommitGroupRequest(
                idempotencyKey: key,
                groupId: groupId,
                mlsGeneration: Int64(local.generation),
                mlsEpoch: Int64(local.epoch),
                change: change,
              ),
            );
            return g;
          }, welcomeIds: [for (final p in add) p.deviceId]);
        });
      } on GroupCryptoException catch (e) {
        if (e.failure != GroupCryptoFailure.busy) rethrow;
        return added; // nothing left to add, or everyone else is quicker
      }
      added += add.length;
      final done = {for (final p in add) p.deviceId};
      left = [
        for (final p in left)
          if (!done.contains(p.deviceId)) p,
      ];
    }
    return added;
  }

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
  /// [GroupCryptoFailure.groupFull] when one is missing and the group has no
  /// room: asked before the claim, or every opening of the group would cost
  /// the caller's devices a package.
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
        if (_roomIn(tree, group) <= 0) {
          throw const GroupCryptoException(GroupCryptoFailure.groupFull);
        }
        final claimed = [
          for (final c in await _claim(
            me,
            excludeDeviceId: ownId,
            optional: true,
          ))
            if (missing.contains(c.deviceId)) c,
        ];
        if (claimed.isEmpty) return 0;
        var packages = claimed;
        await _changeLocked(groupId, (local, g, device) async {
          final room = _maxDevices - (await _treeDevices(local.state)).length;
          if (room <= 0) {
            throw const GroupCryptoException(GroupCryptoFailure.groupFull);
          }
          final CommitResult built;
          (built, packages) = await _commitAdding(
            device.state,
            local.state,
            claimed.take(room).toList(),
          );
          return _Step(built, (change, key) async {
            await _api.commit(
              pb.CommitGroupRequest(
                idempotencyKey: key,
                groupId: groupId,
                mlsGeneration: Int64(local.generation),
                mlsEpoch: Int64(local.epoch),
                change: change,
              ),
            );
            return g;
          }, welcomeIds: [for (final p in packages) p.deviceId]);
        });
        return packages.length;
      });

  /// How many devices fit in [group], whose tree is [tree], once those of
  /// people who left are gone (they go before any other change).
  int _roomIn(Set<String> tree, pb.Group group) =>
      _maxDevices - tree.difference({...group.pendingRemovalDeviceIds}).length;

  /// Asks the members to add this device to [groupId] again (audit P0-4, PR
  /// 1.5) when [group] says its owner is a member and the device is not
  /// listed for it yet. Answers whether a rejoin is pending for this device
  /// (asked now or earlier). Offline, a revoked device and a group this user
  /// left are not errors here: the next sync asks again.
  ///
  /// [bad]: the commit that stopped it, told to the server once.
  Future<bool> _requestRejoin(
    String groupId,
    pb.Group group, {
    GroupRepair? bad,
  }) async {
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
    final report = bad != null && !bad.reported ? bad : null;
    if (report == null && mine.rejoinDeviceIds.contains(ownId)) return true;
    try {
      await _api.rejoin(
        pb.RejoinGroupRequest(
          idempotencyKey: await _newKey(),
          groupId: groupId,
          deviceId: ownId,
          badCommitGeneration: report == null ? null : Int64(report.generation),
          badCommitEpoch: report == null ? null : Int64(report.epoch),
        ),
      );
      if (report != null) {
        await _store.write(
          () => _store.putRepair(groupId, report.asReported()),
        );
      }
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
  /// waits. Nor is a package claimed for a device that cannot be added now
  /// (the group is full, or the directory lists it as inactive or not at all):
  /// it may wait for long, and every opening of the group asks. Answers how
  /// many devices were added.
  Future<int> addRejoinDevices(
    String groupId,
    pb.Group group,
  ) => _locks.run(groupId, () async {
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
    for (final devices in waiting.values) {
      devices.remove(ownId);
    }
    waiting.removeWhere((_, devices) => devices.isEmpty);
    final room = _roomIn(await _treeDevices(local.state), group);
    if (waiting.isEmpty || room <= 0) return 0;
    final Map<String, DeviceList> lists;
    try {
      lists = await _lookUp([...waiting.keys, _ownUserId()], groupId: groupId);
    } on AppException {
      return 0;
    }
    final packages = <_Claimed>[];
    for (final MapEntry(key: uid, value: devices) in waiting.entries) {
      if (packages.length >= room) break;
      final usable =
          lists[uid]?.devices.any(
            (d) =>
                !d.inactive &&
                devices.contains(utf8.decode(d.deviceId, allowMalformed: true)),
          ) ??
          false;
      if (!usable) continue;
      for (final c in await _claim(
        uid,
        optional: true,
        groupId: groupId,
        lists: lists,
      )) {
        if (devices.contains(c.deviceId)) packages.add(c);
      }
    }
    if (packages.isEmpty) return 0;
    return _addLocked(
      groupId,
      packages,
      (g, p) => g.members.any((m) => m.rejoinDeviceIds.contains(p.deviceId)),
    );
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
                mlsGeneration: Int64(local.generation),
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
    await _store.write(() async {
      await _store.deleteGroup(groupId);
      await _store.clearOutbox(groupId);
      await _store.deletePage(groupId);
    });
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
    pb.MessageAttachment? attachment,
    bool forwarded = false,
  }) => _locks.run(groupId, () async {
    final reportKey = await _engine().randomBytes(kReportKeyBytes);
    final ttl = await _store.disappearingTtl(groupId);
    final content = encodeMessageContent(
      text: text,
      reportKey: reportKey,
      replyToMessageId: replyTo,
      ttlSeconds: ttl,
      attachment: attachment,
      forwarded: forwarded,
    );
    return _sendLocked(groupId, content, control: false);
  });

  /// The group's disappearing-messages timer on this device (0: off).
  Future<int> disappearingTimer(String groupId) =>
      _store.disappearingTtl(groupId);

  /// Sets the group's disappearing-messages timer for everyone: an encrypted
  /// control message (the server never learns the timer); members apply it
  /// to the messages sent after it. [ttlSeconds] is one of
  /// those [isGroupTimer] takes.
  Future<pb.GroupMessage> setDisappearingTimer(
    String groupId,
    int ttlSeconds,
  ) => _locks.run(groupId, () async {
    if (!isGroupTimer(ttlSeconds)) {
      throw ArgumentError.value(ttlSeconds, 'ttlSeconds');
    }
    final reportKey = await _engine().randomBytes(kReportKeyBytes);
    final content = encodeMessageContent(
      text: '',
      reportKey: reportKey,
      ttlUpdate: pb.MessageTtlUpdate(ttlSeconds: Int64(ttlSeconds)),
    );
    return _sendLocked(groupId, content, control: true);
  });

  /// Edits one of this user's messages: an encrypted control message the
  /// members apply (the server never sees the new text).
  Future<pb.GroupMessage> sendEdit(
    String groupId,
    String messageId,
    String newText,
  ) => _locks.run(groupId, () async {
    if ((await _store.edits(groupId, messageId)).length >=
        kMaxEditsPerMessage) {
      throw const GroupCryptoException(GroupCryptoFailure.editLimit);
    }
    final reportKey = await _engine().randomBytes(kReportKeyBytes);
    final content = encodeMessageContent(
      text: '',
      reportKey: reportKey,
      edit: pb.MessageEdit(targetMessageId: messageId, newText: newText),
    );
    return _sendLocked(groupId, content, control: true);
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
    return _sendLocked(groupId, content, control: true);
  });

  /// This device's pin rows of [groupId], newest first.
  Future<List<GroupStoredMessage>> pins(String groupId) => _store.pins(groupId);

  /// This device's reaction rows of [groupId], newest first.
  Future<List<GroupStoredMessage>> reactions(
    String groupId, {
    MessageRowCache? cache,
  }) => _store.reactions(groupId, cache: cache);

  Future<pb.GroupMessage> _sendLocked(
    String groupId,
    Uint8List content, {
    required bool control,
  }) async {
    final commitment = reportCommitment(content);
    for (var attempt = 0; attempt < kGroupStaleRetries; attempt++) {
      final group = await _prepareToSend(groupId);
      if (group == null) continue;
      final local = await _local(groupId);

      // The ratchet moved: persist both the advanced MLS state and a durable
      // pending-send record in the same vault transaction so a dropped network
      // response followed by an `ownLeaf` echo recovers the plaintext cleanly.
      final key = await _newKey();
      late GroupPendingSend pending;
      final ciphertext = await _store.write(() async {
        final device = await _device();
        final fresh = await _local(groupId);
        final enc = await _engine().encrypt(device.state, fresh.state, content);
        await _store.putGroup(fresh.copyWith(state: enc.groupState));
        pending = GroupPendingSend(
          idempotencyKey: key,
          ciphertextDigest: _ciphertextDigest(enc.ciphertext),
          content: content,
          epoch: fresh.epoch,
          senderDeviceId: device.id,
          control: control,
        );
        await _store.putPendingSend(groupId, pending);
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
              mlsGeneration: Int64(local.generation),
              mlsEpoch: Int64(local.epoch),
              controlMessage: control,
            ),
          ),
        );
      } on StaleEpochException {
        await _store.write(() => _store.deletePendingSend(groupId, key));
        continue;
      }
      await _keepOwn(groupId, group, sent, pending);
      return sent;
    }
    throw const GroupCryptoException(GroupCryptoFailure.busy);
  }

  /// The newest messages back to one that is stored, oldest first, and the
  /// since token after them.
  Future<(List<pb.GroupMessage>, String)> _listBack(String groupId) async {
    final rows = <pb.GroupMessage>[];
    var since = '';
    var before = '';
    for (var page = 0; page < kGroupMessagePagesMax; page++) {
      final resp = await _api.listMessages(
        pb.ListGroupMessagesRequest(
          groupId: groupId,
          pageToken: before,
          pageSize: 50,
        ),
      );
      if (page == 0) since = resp.sinceToken;
      rows.addAll(resp.messages);
      before = resp.nextPageToken;
      if (before.isEmpty) break;
      var known = false;
      for (final m in resp.messages) {
        known = known || await _store.hasMessage(groupId, m.id);
      }
      if (known) break;
    }
    return (rows.reversed.toList(), since);
  }

  /// Everything an encrypt needs: caught up, the devices of people who left
  /// removed, no device that belongs to nobody. Answers the group; null when
  /// it moved on meanwhile (try again).
  Future<pb.Group?> _prepareToSend(String groupId) async {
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
    return _isCurrent(group, local) ? group : null;
  }

  // ------------------------------------------------------------------ sync

  /// Brings the group up to date on this device: joins from a welcome when it
  /// has no state, applies every listed commit in order (opening each
  /// epoch's messages before its commit moves the group on) and stores every
  /// new message.
  Future<GroupSyncReport> sync(String groupId) =>
      _locks.run(groupId, () => _syncLocked(groupId));

  /// Opens the new messages among [rows], which the caller just listed, with
  /// no call to the server: what most polls of an open thread need. Null when
  /// that is not enough and a whole [sync] is: a message of another epoch, a
  /// change of the group, a sender it does not know, or anything this device
  /// is still behind on. [known]: the group as last read.
  ///
  /// [rows] is everything that changed since a moment this device had read
  /// everything up to, and [sinceToken] the token after them: once all of them
  /// are read, the next [sync] continues from there.
  Future<GroupSyncReport?> openListed(
    String groupId, {
    required pb.Group known,
    required List<pb.GroupMessage> rows,
    required String sinceToken,
  }) => _locks.run(groupId, () async {
    final local = await _store.group(groupId);
    if (local == null ||
        local.pending != null ||
        !_isCurrent(known, local) ||
        await _store.repair(groupId) != null ||
        (await _store.retries(groupId)).isNotEmpty) {
      return null;
    }
    final here = MlsPair(local.generation, local.epoch);
    final members = {for (final m in known.members) m.user.userId};
    final gone = <pb.GroupMessage>[];
    final waiting = <pb.GroupMessage>[];
    for (final m in rows) {
      if (m.event != GroupEventKind.GROUP_EVENT_KIND_TEXT) return null;
      if (!m.encrypted) continue;
      if (m.unsent || m.ciphertextRemoved || m.ciphertext.isEmpty) {
        gone.add(m);
      } else if (!await _store.hasMessage(groupId, m.id)) {
        if (_pairOf(m) != here || !members.contains(m.senderId)) return null;
        waiting.add(m);
      }
    }
    var stored = 0;
    for (final m in gone) {
      if (await _tombstone(groupId, m)) stored++;
    }
    final opened = await _openEpoch(groupId, known, waiting);
    if (opened.lost) return null;
    if (waiting.isEmpty && sinceToken.isNotEmpty) {
      await _store.write(() async {
        final fresh = await _local(groupId);
        await _store.putGroup(fresh.copyWith(sinceToken: sinceToken));
      });
    }
    return GroupSyncReport(
      joined: true,
      epoch: local.epoch,
      decrypted: stored + opened.stored,
      complete: waiting.isEmpty,
      retryAfter: opened.retryAfter,
    );
  });

  Future<GroupSyncReport> _syncLocked(String groupId) async {
    var local = await _store.group(groupId);
    if (local == null || await _store.repair(groupId) != null) {
      // No state, or one stopped at a commit it cannot apply: a welcome
      // replaces it.
      await _welcomes.join(_device, replace: groupId);
      local = await _store.group(groupId);
    }
    var group = await _api.getGroup(groupId);
    if (local == null) {
      // No state and no welcome: a member's device that lost it (a reinstall,
      // or an earlier gap or removal) asks to be added again.
      if (!await _adoptGeneration(groupId, group)) {
        return GroupSyncReport(
          joined: false,
          rejoining: await _requestRejoin(groupId, group),
          group: group,
        );
      }
      local = await _local(groupId);
    }
    final me = _ownUserId();
    if (!group.members.any((m) => m.user.userId == me)) {
      await _store.write(() async {
        await _store.deleteGroup(groupId);
        await _store.deletePage(groupId);
      });
      return GroupSyncReport(joined: false, removed: true, group: group);
    }

    // 1. New messages, in change order.
    final fetched = <pb.GroupMessage>[];
    var token = local.sinceToken;
    var nextToken = token;
    for (var page = 0; page < kGroupMessagePagesMax; page++) {
      final pb.ListGroupMessagesResponse resp;
      try {
        resp = await _api.listMessages(
          pb.ListGroupMessagesRequest(
            groupId: groupId,
            sinceToken: token,
            pageSize: 50,
          ),
        );
      } on ValidationException {
        if (token.isEmpty) rethrow;
        // The server takes a token for 30 days: back from the newest message
        // to one this device has.
        final (rows, next) = await _listBack(groupId);
        fetched
          ..clear()
          ..addAll(rows);
        nextToken = next;
        break;
      }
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
      if (await _store.hasMessage(groupId, m.id)) continue;
      waiting.add(m);
    }

    // 2. Commits after the last applied one, each epoch's messages first, and
    // on into the next generation when the group was reset.
    _CatchUp end;
    for (;;) {
      end = await _catchUp(groupId, group, waiting, me);
      stored += end.stored;
      if (end.kind == _CatchUpEnd.newGeneration) {
        group = await _api.getGroup(groupId); // reset since it was read
      }
      final at = await _store.group(groupId);
      if (at != null && _generationOf(group) <= at.generation) break;
      if (at == null && _generationOf(group) <= end.generation) break;
      if (at != null) {
        // What the old generation can still open goes first, and what failed
        // for a reason that may pass keeps this device there a little longer.
        final rest = await _openEpoch(groupId, group, waiting);
        stored += rest.stored;
        if (rest.retryAfter != null || end.kind == _CatchUpEnd.later) {
          return _laterReport(groupId, group, stored);
        }
      }
      stored += await _closeGenerations(groupId, group, waiting);
      if (!await _adoptGeneration(groupId, group)) {
        return GroupSyncReport(
          joined: false,
          rejoining: await _requestRejoin(groupId, group),
          decrypted: stored,
          complete: false,
          group: group,
        );
      }
    }
    switch (end.kind) {
      case _CatchUpEnd.done || _CatchUpEnd.newGeneration:
        break;
      case _CatchUpEnd.removed:
        // Removed from the tree while still a member (a commit that took this
        // device out without its owner leaving): ask to be added again. A
        // revoked device is refused by the server, and so is one whose owner
        // was removed meanwhile.
        return GroupSyncReport(
          joined: false,
          removed: true,
          rejoining: await _requestRejoin(groupId, group),
          decrypted: stored,
          group: group,
        );
      case _CatchUpEnd.lost:
        // The commit this state needs is gone (past commit retention), or the
        // state itself is unusable: it can never move on. It is dropped (the
        // stored messages stay) and the device asks to be added again.
        await _store.write(() => _store.deleteGroup(groupId));
        return GroupSyncReport(
          joined: false,
          rejoining: await _requestRejoin(groupId, group),
          decrypted: stored,
          complete: false,
          group: group,
        );
      case _CatchUpEnd.badCommit:
        final mark = await _markRepair(groupId, group, end.bad!);
        return GroupSyncReport(
          joined: false,
          rejoining: await _requestRejoin(groupId, group, bad: mark),
          repair: mark,
          decrypted: stored,
          complete: false,
          group: group,
        );
      case _CatchUpEnd.later:
        return _laterReport(groupId, group, stored);
    }
    var complete = end.complete;

    // A commit of this device that the server did not take (its answer was
    // lost and no commit of it is listed): dropped, so the next one can be
    // built.
    final left = await _local(groupId);
    if (complete &&
        left.pending != null &&
        left.pending!.builtOn == left.epoch) {
      if (_isCurrent(await _api.getGroup(groupId), left)) {
        await _dropPending(groupId);
      }
    }

    // 3. What the current epoch (and the few before it) can open.
    final rest = await _openEpoch(groupId, group, waiting);
    stored += rest.stored;
    if (rest.lost) {
      await _store.write(() => _store.deleteGroup(groupId));
      return GroupSyncReport(
        joined: false,
        rejoining: await _requestRejoin(groupId, group),
        decrypted: stored,
        complete: false,
        group: group,
      );
    }
    final now = await _local(groupId);
    if (waiting.isNotEmpty) complete = false;
    final past = await _store.repair(groupId) != null;
    if (past || (complete && nextToken != now.sinceToken)) {
      await _store.write(() async {
        // It got past the commit it was stopped at.
        if (past) await _store.putRepair(groupId, null);
        if (!complete) return;
        final fresh = await _local(groupId);
        await _store.putGroup(fresh.copyWith(sinceToken: nextToken));
      });
    }
    return GroupSyncReport(
      joined: true,
      epoch: now.epoch,
      decrypted: stored,
      complete: complete,
      retryAfter: rest.retryAfter,
      group: group,
    );
  }

  Future<GroupSyncReport> _laterReport(
    String groupId,
    pb.Group group,
    int stored,
  ) async {
    final repair = await _store.repair(groupId);
    return GroupSyncReport(
      joined: repair == null,
      epoch: (await _local(groupId)).epoch,
      repair: repair,
      decrypted: stored,
      complete: false,
      retryAfter: kGroupRetrySpacing,
      group: group,
    );
  }

  /// Opens every waiting message the state can open or never will (its epoch
  /// or an earlier one), oldest first, and removes it from [waiting]. One the
  /// engine failed on for a reason that may pass stays there, and so do that
  /// sender's later ones: opened past it, they would push it out of the
  /// engine's window.
  Future<_Opening> _openEpoch(
    String groupId,
    pb.Group group,
    List<pb.GroupMessage> waiting,
  ) async {
    final at = await _local(groupId);
    final here = MlsPair(at.generation, at.epoch);
    var stored = 0;
    Duration? retry;
    final held = <String>{};
    for (final m in [
      for (final m in waiting)
        if (_pairOf(m).compareTo(here) <= 0) m,
    ]) {
      if (held.contains(m.senderId)) continue;
      switch (await _open(groupId, group, m)) {
        case _Opened.stored:
          waiting.remove(m);
          stored++;
        case _Opened.skipped:
          waiting.remove(m);
        case _Opened.later:
          held.add(m.senderId);
          retry = kGroupRetrySpacing;
        case _Opened.engineDown:
          return _Opening(stored, retryAfter: kGroupRetrySpacing);
        case _Opened.lost:
          return _Opening(stored, lost: true);
      }
    }
    return _Opening(stored, retryAfter: retry);
  }

  Future<_Opened> _open(
    String groupId,
    pb.Group group,
    pb.GroupMessage m,
  ) async {
    // This device's own message whose answer was lost: its content is here.
    if (m.fromSelf) {
      final digest = _ciphertextDigest(Uint8List.fromList(m.ciphertext));
      for (final p in await _store.pendingSends(groupId)) {
        if (p.ciphertextDigest != digest) continue;
        await _keepOwn(groupId, group, m, p);
        return _Opened.stored;
      }
      for (final r in (await _store.outbox(groupId)).rows) {
        final sent = r.ciphertext;
        if (sent == null || _ciphertextDigest(sent) != digest) continue;
        await _keepOwnRow(groupId, group, m, r);
        return _Opened.stored;
      }
    }
    final at = await _local(groupId);
    final pair = _pairOf(m);
    if (pair.generation < at.generation ||
        at.epoch - pair.epoch > kGroupPastEpochs) {
      return _unreadable(groupId, m);
    }
    if (await _tooSoon(groupId, m.id)) return _Opened.later;
    try {
      late Uint8List content;
      await _store.write(() async {
        final device = await _device();
        final local = await _local(groupId);
        final res = await _engine().process(
          device.state,
          local.state,
          Uint8List.fromList(m.ciphertext),
        );
        final event = res.event;
        if (event is! MlsMessageEvent) {
          throw const MlsException(
            MlsErrorCode.badInput,
            'not an application message',
          );
        }
        // One transaction: the ratchet moved, so a message not stored with it
        // could never be opened again.
        await _store.putGroup(local.copyWith(state: res.groupState));
        content = event.plaintext;
        await _keep(groupId, group, m, content, event.senderDeviceId);
        await _clearRetry(groupId, m.id);
      });
      _noteExpiring(content);
      return _Opened.stored;
    } on MlsException catch (e) {
      switch (e.code) {
        case MlsErrorCode.internal ||
            MlsErrorCode.deadline ||
            MlsErrorCode.unavailable:
          return switch (await _failed(groupId, m.id, e.code)) {
            _Failure.engineDown => _Opened.engineDown,
            _Failure.later => _Opened.later,
            _Failure.final_ => _unreadable(groupId, m),
          };
        case MlsErrorCode.corruptState:
          // The state is unusable, not the message.
          return _Opened.lost;
        default:
          // A replay, or one no device state will ever open.
          return _unreadable(groupId, m);
      }
    }
  }

  /// Keeps [m] as one this device cannot read. A control message has no row
  /// of its own, and a message stored before (a replay) keeps what it has.
  Future<_Opened> _unreadable(String groupId, pb.GroupMessage m) async {
    if (m.controlMessage || await _store.hasMessage(groupId, m.id)) {
      return _Opened.skipped;
    }
    await _store.write(
      () => _store.putMessage(
        GroupStoredMessage(
          groupId: groupId,
          messageId: m.id,
          createdAtMicros: _micros(m.createdAt.toDateTime()),
          mine: m.fromSelf,
          epoch: m.mlsEpoch.toInt(),
          generation: _pairOf(m).generation,
          state: GroupMessageLocalState.undecryptable,
        ),
      ),
    );
    return _Opened.stored;
  }

  /// Keeps a message this device sent ([sent] is the server's row of it) and
  /// drops its pending record, in one transaction: right after the answer, or
  /// when a lost answer's message comes back in the list.
  Future<void> _keepOwn(
    String groupId,
    pb.Group group,
    pb.GroupMessage sent,
    GroupPendingSend pending,
  ) async {
    await _store.write(() async {
      await _keep(
        groupId,
        group,
        sent,
        pending.content,
        pending.senderDeviceId,
        own: true,
      );
      await _store.deletePendingSend(groupId, pending.idempotencyKey);
    });
    _noteExpiring(pending.content);
  }

  /// Stores one opened message, or applies it when it is a control: a
  /// reaction, a timer change or an edit. [own]: this device wrote [content].
  /// Runs inside a [GroupStateStore.write].
  Future<void> _keep(
    String groupId,
    pb.Group group,
    pb.GroupMessage m,
    Uint8List content,
    Uint8List senderDeviceId, {
    bool own = false,
  }) async {
    final pair = _pairOf(m);
    final createdAt = _micros(m.createdAt.toDateTime());
    final devices = _devicesOf(
      group,
      m.fromSelf ? _ownUserId() : m.senderId,
    ).toList();
    var check = 'ok';
    if (!own) {
      check = checkMessageContentDetail(
        content,
        Uint8List.fromList(m.reportCommitment),
      ).storedName;
      final sender = utf8.decode(senderDeviceId, allowMalformed: true);
      if (!devices.contains(sender)) check = 'unverified';
    }
    GroupStoredMessage row({
      bool isReaction = false,
      bool isTimer = false,
      bool isPin = false,
    }) => GroupStoredMessage(
      groupId: groupId,
      messageId: m.id,
      createdAtMicros: createdAt,
      mine: m.fromSelf,
      epoch: pair.epoch,
      generation: pair.generation,
      content: content,
      check: check,
      // The author's device: what a later edit is checked against.
      senderDeviceId: senderDeviceId,
      isReaction: isReaction,
      isTimer: isTimer,
      isPin: isPin,
      expiresAtMicros: isReaction || isTimer || isPin
          ? null
          : groupExpiresAtMicros(content, createdAt),
    );
    if (!m.controlMessage) {
      await _store.putMessage(row());
      // Edits that came first. Their sender was bound to its user's devices
      // then; here it must be one of this message's sender.
      await _store.applyWaitingEdits(
        groupId,
        m.id,
        allowed: (target, edit) => _mayEdit(target, edit, devices),
      );
      return;
    }
    // A control applies only from an authenticated member device.
    if (check != 'ok') return;
    final d = decodeMessageContentLenient(content);
    // A row the feed folds into counts (audit PR 3.2).
    if (d.reaction != null) return _store.putMessage(row(isReaction: true));
    if (d.pin != null) return _store.putMessage(row(isPin: true));
    // A line of the feed, and the group's timer (audit PR 3.4).
    final ttl = groupTimerChangeOf(content);
    if (ttl != null) {
      await _store.putMessage(row(isTimer: true));
      // The newest change wins, whatever order they arrive in.
      final newest = await _store.newestTimer(groupId);
      if (newest == null || newest.messageId == m.id) {
        await _store.putDisappearingTtl(groupId, ttl);
      }
      return;
    }
    final edit = d.edit;
    if (edit == null) return;
    // The server checks nothing of an encrypted edit, so every rule is here
    // ([_mayEdit]). An edit that comes before its message waits for it.
    final stored = GroupEdit(
      groupId: groupId,
      messageId: m.id,
      targetMessageId: edit.targetMessageId,
      createdAtMicros: createdAt,
      mine: m.fromSelf,
      epoch: pair.epoch,
      generation: pair.generation,
      content: content,
      senderDeviceId: senderDeviceId,
    );
    await _store.putEdit(
      stored,
      allowed: (target) => _mayEdit(target, stored, devices),
    );
  }

  void _noteExpiring(Uint8List content) {
    if (groupExpiresAtMicros(content, 0) != null) _onExpiringStored?.call();
  }

  /// Whether [edit] may change [target]:
  ///
  /// - the target is a visible message sent by the same user: its stored
  ///   sender device is the editing device, or both are among [devices] (that
  ///   user's devices in the group). A target with no stored device (rows from
  ///   before this rule) takes only this user's own edit of their own message;
  /// - the edit is at most `kMaxEditAgeMicros` (15 minutes plus 5 of slack, as
  ///   for one-to-one chats) after the target.
  static bool _mayEdit(
    GroupStoredMessage target,
    GroupEdit edit,
    List<String> devices,
  ) {
    if (target.state != GroupMessageLocalState.visible ||
        target.mine != edit.mine ||
        edit.createdAtMicros - target.createdAtMicros > kMaxEditAgeMicros) {
      return false;
    }
    final author = target.senderDeviceId;
    if (author == null) return target.mine && edit.mine;
    final editor = edit.senderDeviceId;
    if (editor == null) return false;
    if (_sameBytes(author, editor)) return true;
    return devices.contains(utf8.decode(author, allowMalformed: true)) &&
        devices.contains(utf8.decode(editor, allowMalformed: true));
  }

  /// This device's copies of the edits that apply to [messageId].
  Future<List<GroupEdit>> edits(String groupId, String messageId) =>
      _store.edits(groupId, messageId);

  /// [m], which the server no longer has the text of.
  static GroupStoredMessage _removedRow(String groupId, pb.GroupMessage m) =>
      GroupStoredMessage(
        groupId: groupId,
        messageId: m.id,
        createdAtMicros: _micros(m.createdAt.toDateTime()),
        mine: m.fromSelf,
        epoch: m.mlsEpoch.toInt(),
        generation: _pairOf(m).generation,
        state: m.unsent
            ? GroupMessageLocalState.removed
            : GroupMessageLocalState.undecryptable,
      );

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
    await _store.write(() => _store.putMessage(_removedRow(groupId, m)));
    return true;
  }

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
              mlsGeneration: Int64(local.generation),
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
              mlsGeneration: Int64(local.generation),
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
      if (!_isCurrent(group, local)) continue;
      final device = await _device();
      final step = await build(local, group, device);
      // The last word on size, for every kind of commit: one no device can
      // process would stop the group for everyone.
      if (!_fits(step.built)) {
        throw const GroupCryptoException(GroupCryptoFailure.groupFull);
      }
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

  Future<bool> isJoined(String groupId) async =>
      await _store.group(groupId) != null;

  /// Joins the groups this device was welcomed to. A group it is already in
  /// keeps its state: a welcome to its next generation is taken by [sync],
  /// after the old generation's messages were opened.
  Future<List<String>> joinFromWelcomes() => _welcomes.join(_device);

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

  /// Wipes this device's copy of [messageId], for this person only.
  Future<void> deleteForMe(String groupId, String messageId) =>
      _store.write(() => _store.deleteForMe(groupId, messageId));

  /// The decrypted messages of [groupId] on this device, newest first.
  Future<List<GroupStoredMessage>> messages(
    String groupId, {
    int limit = 50,
    MessageRowCache? cache,
  }) => _store.messages(groupId, limit: limit, cache: cache);

  /// [GroupStateStore.feedRows].
  Future<Map<String, GroupStoredMessage>> feedRows(
    String groupId,
    Iterable<String> messageIds, {
    MessageRowCache? cache,
  }) => _store.feedRows(groupId, messageIds, cache: cache);

  /// [GroupStateStore.editTargets].
  Future<Set<String>> editTargets(
    String groupId,
    Iterable<String> messageIds,
  ) => _store.editTargets(groupId, messageIds);

  // The newest page of a thread, kept for the next time it is opened.

  Future<pb.ListGroupMessagesResponse?> page(String groupId) =>
      _store.page(groupId);
  Future<List<pb.Group>> pagedGroups() => _store.pagedGroups();
  Future<void> keepPage(pb.ListGroupMessagesResponse page) =>
      _store.write(() => _store.putPage(page));

  /// The commit this device is stopped at in [groupId], or null.
  Future<GroupRepair?> repairOf(String groupId) => _store.repair(groupId);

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
        _Claimed(userId, u.deviceId, u.keyPackage),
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
  const _Claimed(this.userId, this.deviceId, this.keyPackage);

  final String userId;
  final String deviceId;
  final Uint8List keyPackage;
}

/// Whether a group can be given this timer: one of those that are offered.
bool isGroupTimer(int ttlSeconds) =>
    kMessageTimerChoices.contains(ttlSeconds) ||
    kMoreTimerChoices.contains(ttlSeconds);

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
