import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:dzeroth/core/crypto/crypto_types.dart';
import 'package:dzeroth/core/crypto/mls_derivations.dart'
    show expectedGroupMessageId;
import 'package:dzeroth/core/crypto/mls_pair.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/vault/db/vault_database.dart';
import 'package:dzeroth/core/vault/secure_vault.dart' show MessageRowCache;
import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_content_codec.dart';
import 'package:dzeroth/features/messages/groups/data/vault_group_state_store.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto_ports.dart';
import 'package:dzeroth/features/messages/groups/domain/groups_feature_flag.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as cpb;
import 'package:dzeroth/gen/dzeroth/keys/v1/keys.pb.dart' as kpb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:fixnum/fixnum.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as tpb;

import '../../../support/fakes/fake_crypto_engine.dart';
import '../../../support/fakes/fake_vault_cipher.dart';
import '../../../support/rigs/vault_session_rig.dart';

// People, their devices and a group server, for tests of GroupCrypto: the fake
// engine, an in-memory server that keeps the server's group rules (epoch
// order, pending removals, welcomes, replays, resets), and each device's
// storage in memory or in a real vault.

final _engine = FakeCryptoEngine();

String groupDev(String name) => 'device-$name-0000000000';

// ------------------------------------------------------------------ world

class GroupWorld {
  /// [vault]: every device keeps its state in a real vault database.
  GroupWorld(this.server, {this.vault = false}) {
    // One database per device, on purpose.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  }

  final bool vault;
  final List<VaultSession> _sessions = [];
  final Map<String, VaultDatabase> databases = {};

  /// The cipher of each device's first launch (it counts what it opens).
  final Map<String, FakeVaultCipher> ciphers = {};

  final FakeGroupServer server;
  final FakeGroupKeys keys = FakeGroupKeys();
  final Map<String, GroupStateStore> _stores = {};
  final Map<String, FlakyCryptoEngine> _engines = {};
  final Map<String, String> _owner = {};
  final Map<String, GroupCrypto> _cryptos = {};
  var _keyN = 0;

  /// The cryptos' clock (moved by tests of time-based rules).
  DateTime clock = DateTime.now();

  Future<void> addDevice(String user, String name) async {
    final id = groupDev(name);
    final created = await _engine.createDevice(
      Uint8List.fromList(utf8.encode(id)),
    );
    final pkgs = await _engine.generateKeyPackages(
      created.deviceState,
      count: 5,
      lastResort: false,
    );
    final idBytes = Uint8List.fromList(utf8.encode(id));
    if (vault) {
      final db = databases[name] = VaultDatabase.forTesting(
        NativeDatabase(File('${_dir.path}/$name.sqlite')),
      );
      final (session, _) = await openVaultSession(
        uid: user,
        db: db,
        launchId: '$name-0',
        now: () => clock,
        cipher: ciphers[name] = FakeVaultCipher(),
      );
      _sessions.add(session);
      _sessionOf[name] = session;
      await session.runWrite(
        (v) => v.transaction((tx) => tx.putDevice(idBytes, pkgs.deviceState)),
      );
      _stores[name] = FlakyVaultStore(session, kill(name));
    } else {
      _stores[name] = MemoryGroupStore(idBytes, pkgs.deviceState, kill(name));
    }
    _owner[name] = user;
    server.deviceOwner[id] = user;
    keys.byUser
        .putIfAbsent(user, () => [])
        .add(
          FakeKeyDevice(id, created.signaturePublicKey, [...pkgs.keyPackages]),
        );
  }

  /// Key packages whose credential names [name]'s device id but carry
  /// another key (a malicious server or a stolen session's upload, audit
  /// K-1/K-2).
  Future<List<Uint8List>> forgedPackages(String name) async {
    final forger = _engine.createDeviceWithKey(
      Uint8List.fromList(utf8.encode(groupDev(name))),
      Uint8List.fromList(List.filled(32, 7)),
    );
    final pkgs = await _engine.generateKeyPackages(
      forger.deviceState,
      count: 3,
      lastResort: false,
    );
    return pkgs.keyPackages;
  }

  FakeKeyDevice keyDevice(String name) =>
      keys.byUser[_owner[name]!]!.firstWhere((d) => d.id == groupDev(name));

  GroupStateStore store(String name) => _stores[name]!;

  /// [name]'s engine: tell it to fail ([FlakyCryptoEngine.fail]).
  FlakyCryptoEngine engine(String name) =>
      _engines.putIfAbsent(name, FlakyCryptoEngine.new);

  Future<void> close() async {
    for (final s in _sessions) {
      await s.close();
    }
    if (vault) await _dir.delete(recursive: true);
  }

  /// The vault session of [name]'s current launch.
  VaultSession session(String name) => _sessionOf[name]!;
  final Map<String, VaultSession> _sessionOf = {};
  late final Directory _dir = Directory.systemTemp.createTempSync('groups');
  int _launches = 0;

  /// Closes [name]'s vault, and [reopenVault] opens the same file again in a
  /// new launch of the app.
  Future<void> closeVault(String name) => _sessionOf[name]!.close();

  Future<void> reopenVault(String name) async {
    await closeVault(name);
    restart(name);
    clock = clock.add(const Duration(seconds: 1));
    final db = databases[name] = VaultDatabase.forTesting(
      NativeDatabase(File('${_dir.path}/$name.sqlite')),
    );
    final (session, _) = await openVaultSession(
      uid: _owner[name]!,
      db: db,
      launchId: '$name-${++_launches}',
      now: () => clock,
    );
    _sessionOf[name] = session;
    _sessions.add(session);
    _stores[name] = FlakyVaultStore(session, kill(name));
  }

  /// Drops [name]'s crypto, as an app restart would; the local store stays.
  void restart(String name) {
    _cryptos.remove(name);
    kill(name)
      ..dead = false
      ..after = null;
  }

  final Map<String, KillSwitch> _kills = {};
  KillSwitch kill(String name) => _kills.putIfAbsent(name, KillSwitch.new);

  GroupCrypto crypto(String name) => _cryptos.putIfAbsent(
    name,
    () => GroupCrypto(
      store: _stores[name]!,
      engine: () => engine(name),
      api: _Api(server, _owner[name]!, kill(name)),
      keys: keys,
      ownUserId: () => _owner[name]!,
      newKey: () async => (_keyN++).toRadixString(16).padLeft(32, '0'),
      now: () => clock,
      ackDelay: (delay) async => server.delays.add(delay),
      welcomeDevicesMax: () => welcomeDevicesMax,
      maxDevices: maxDevices,
      ownDeviceIds: () async {
        listCalls++;
        return [for (final d in keys.byUser[_owner[name]!]!) d.id];
      },
    ),
  );

  /// The most devices one commit welcomes.
  int welcomeDevicesMax = kGroupWelcomeDevicesMax;

  /// The most devices a group holds, for the cryptos made from now on.
  int maxDevices = kMaxGroupDevices;

  /// How many `ListMyKeyDevices` reads the cryptos made.
  var listCalls = 0;

  Future<List<String>> texts(String name, String gid) async => [
    for (final m in await _stores[name]!.messages(gid, limit: 500))
      if (m.state == GroupMessageLocalState.visible)
        decodeMessageContentLenient(m.content!).text,
  ];
}

/// The vault store, failing to write a message when told to (the app dying
/// between two writes, or a full disk).
class FlakyVaultStore extends VaultGroupStateStore {
  FlakyVaultStore(super.session, this.kill);

  final KillSwitch kill;

  @override
  Future<T> write<T>(Future<T> Function() body) =>
      kill.around(() => super.write(body));

  int failPutMessage = 0;

  @override
  Future<void> putMessage(GroupStoredMessage m) {
    if (failPutMessage > 0) {
      failPutMessage--;
      throw StateError('disk full');
    }
    return super.putMessage(m);
  }
}

/// The fake engine, failing `process` when told to.
class FlakyCryptoEngine extends FakeCryptoEngine {
  /// The code the next `process` calls of a wire [failWhen] picks fail with.
  MlsErrorCode? fail;
  bool Function(Uint8List wire) failWhen = (_) => true;

  /// The engine answers nothing at all.
  bool down = false;
  int processed = 0;

  /// The bytes each member of the tree takes in a welcome.
  int welcomePerMember = 0;

  /// The size of every commit, when not 0.
  int commitSize = 0;

  CommitResult _sized(CommitResult r) => commitSize == 0
      ? r
      : CommitResult(
          groupState: r.groupState,
          commit: Uint8List(commitSize),
          welcome: r.welcome,
          epoch: r.epoch,
        );

  @override
  Future<CommitResult> selfUpdate(
    Uint8List deviceState,
    Uint8List groupState,
  ) async => _sized(await super.selfUpdate(deviceState, groupState));

  @override
  Future<CommitResult> commitChange(
    Uint8List deviceState,
    Uint8List groupState, {
    List<Uint8List> addKeyPackages = const [],
    List<Uint8List> removeDeviceIds = const [],
  }) async {
    final built = _sized(
      await super.commitChange(
        deviceState,
        groupState,
        addKeyPackages: addKeyPackages,
        removeDeviceIds: removeDeviceIds,
      ),
    );
    final welcome = built.welcome;
    if (welcomePerMember == 0 || welcome == null) return built;
    final size = addKeyPackages.length * welcomePerMember;
    welcomeSizes.add(size);
    return CommitResult(
      groupState: built.groupState,
      commit: built.commit,
      welcome: size > kGroupWireMax ? Uint8List(size) : welcome,
      epoch: built.epoch,
    );
  }

  final List<int> welcomeSizes = [];

  @override
  Future<ProcessResult> process(
    Uint8List deviceState,
    Uint8List groupState,
    Uint8List wire,
  ) async {
    processed++;
    if (down) throw const MlsException(MlsErrorCode.internal, 'down');
    final code = fail;
    if (code != null && failWhen(wire)) throw MlsException(code, 'told to');
    return super.process(deviceState, groupState, wire);
  }

  @override
  Future<GroupDescription> describe(Uint8List groupState) async {
    if (down) throw const MlsException(MlsErrorCode.internal, 'down');
    return super.describe(groupState);
  }
}

class FakeKeyDevice {
  FakeKeyDevice(this.id, this.key, this.packages);

  final String id;

  /// The signature key the directory lists for the device.
  final Uint8List key;
  final List<Uint8List> packages;

  /// Listed with `inactive` (unseen for 30 days).
  bool inactive = false;

  /// Listed with `held_until` (the new-device hold).
  DateTime? heldUntil;

  /// A server that answers a claim with another key than the directory's.
  Uint8List? claimKey;
}

class FakeGroupKeys implements GroupKeyClaims {
  /// Each user's key devices.
  final Map<String, List<FakeKeyDevice>> byUser = {};

  /// The user claimed for and the group id of every claim, in order.
  final List<(String, String)> claims = [];

  /// The users and group id of every `GetKeyDevices`, in order.
  final List<(List<String>, String)> lookups = [];

  @override
  Future<kpb.ClaimKeyPackagesResponse> claim({
    required String userId,
    String excludeDeviceId = '',
    required String idempotencyKey,
    String groupId = '',
  }) async {
    claims.add((userId, groupId));
    final out = kpb.ClaimKeyPackagesResponse();
    for (final d in byUser[userId] ?? const <FakeKeyDevice>[]) {
      if (d.id == excludeDeviceId) continue;
      if (d.packages.isEmpty) {
        out.keyPackages.add(
          kpb.ClaimedKeyPackage(deviceId: d.id, hasKeyPackage_4: false),
        );
        continue;
      }
      out.keyPackages.add(
        kpb.ClaimedKeyPackage(
          deviceId: d.id,
          signaturePublicKey: d.claimKey ?? d.key,
          keyPackage: d.packages.removeAt(0),
          hasKeyPackage_4: true,
        ),
      );
    }
    return out;
  }

  @override
  Future<kpb.GetKeyDevicesResponse> devices({
    required List<String> userIds,
    String groupId = '',
  }) async {
    lookups.add((List.of(userIds), groupId));
    return kpb.GetKeyDevicesResponse(
      users: [
        for (final uid in userIds)
          kpb.UserKeyDevices(
            userId: uid,
            devices: [
              for (final d in byUser[uid] ?? const <FakeKeyDevice>[])
                kpb.KeyDevice(
                  deviceId: d.id,
                  signaturePublicKey: d.key,
                  inactive: d.inactive,
                  heldUntil: d.heldUntil == null
                      ? null
                      : tpb.Timestamp.fromDateTime(d.heldUntil!),
                ),
            ],
          ),
      ],
    );
  }
}

class MemoryGroupStore implements GroupStateStore {
  MemoryGroupStore(this._id, this._state, [KillSwitch? kill])
    : _kill = kill ?? KillSwitch();

  final KillSwitch _kill;

  final Uint8List _id;
  Uint8List _state;
  final Map<String, GroupLocal> _groups = {};
  final Map<String, Map<String, GroupStoredMessage>> _messages = {};
  GroupPendingCreate? _pending;
  var _inWrite = false;

  @override
  Future<T> write<T>(Future<T> Function() body) => _kill.around(() async {
    // One at a time, as the vault's; a write inside a write is a mistake.
    if (Zone.current[_txKey] != null) throw StateError('nested write');
    while (_inWrite) {
      await Future<void>.delayed(Duration.zero);
    }
    _inWrite = true;
    try {
      return await runZoned(body, zoneValues: {_txKey: true});
    } finally {
      _inWrite = false;
    }
  });

  final Object _txKey = Object();

  @override
  Future<GroupDevice?> device() async => GroupDevice(id: _id, state: _state);

  @override
  Future<void> putDeviceState(Uint8List state) async => _state = state;

  @override
  Future<GroupLocal?> group(String groupId) async => _groups[groupId];

  int groupWrites = 0;
  @override
  Future<void> putGroup(GroupLocal group) async {
    groupWrites++;
    _groups[group.groupId] = group;
  }

  @override
  Future<void> deleteGroup(String groupId) async {
    _groups.remove(groupId);
    _repairs.remove(groupId);
    _retries.remove(groupId);
  }

  final Map<String, GroupRepair> _repairs = {};
  final Map<String, Map<String, GroupRetry>> _retries = {};
  final Map<String, GroupPendingReset> _resets = {};

  @override
  Future<GroupRepair?> repair(String groupId) async => _repairs[groupId];

  @override
  Future<void> putRepair(String groupId, GroupRepair? repair) async {
    repair == null ? _repairs.remove(groupId) : _repairs[groupId] = repair;
  }

  @override
  Future<Map<String, GroupRetry>> retries(String groupId) async =>
      _retries[groupId] ?? const {};

  @override
  Future<void> putRetries(
    String groupId,
    Map<String, GroupRetry> retries,
  ) async => _retries[groupId] = Map.of(retries);

  @override
  Future<GroupPendingReset?> pendingReset(String groupId) async =>
      _resets[groupId];

  @override
  Future<void> putPendingReset(
    String groupId,
    GroupPendingReset? pending,
  ) async {
    pending == null ? _resets.remove(groupId) : _resets[groupId] = pending;
  }

  @override
  Future<bool> hasMessage(String groupId, String messageId) async =>
      _messages[groupId]?.containsKey(messageId) ?? false;

  @override
  Future<GroupStoredMessage?> message(String groupId, String messageId) async =>
      _messages[groupId]?[messageId];

  @override
  Future<void> deleteForMe(String groupId, String messageId) async {
    final m = _messages[groupId]?[messageId];
    if (m == null) return;
    _messages[groupId]![messageId] = GroupStoredMessage(
      groupId: groupId,
      messageId: messageId,
      createdAtMicros: m.createdAtMicros,
      mine: m.mine,
      epoch: m.epoch,
      generation: m.generation,
      state: GroupMessageLocalState.removed,
      senderDeviceId: m.senderDeviceId,
      expired: true,
    );
  }

  @override
  Future<void> putMessage(GroupStoredMessage message) async =>
      (_messages[message.groupId] ??= {})[message.messageId] = message;

  @override
  Future<List<GroupStoredMessage>> messages(
    String groupId, {
    int limit = 50,
    MessageRowCache? cache,
  }) async {
    final all = [
      for (final m in [...?_messages[groupId]?.values])
        if (!m.isReaction && !m.isTimer && !m.isPin) m,
    ]..sort((a, b) => b.createdAtMicros.compareTo(a.createdAtMicros));
    return all.take(limit).toList();
  }

  @override
  Future<List<GroupStoredMessage>> pins(
    String groupId, {
    int limit = 200,
  }) async => [
    for (final m in [...?_messages[groupId]?.values])
      if (m.isPin) m,
  ];

  @override
  Future<List<GroupStoredMessage>> reactions(
    String groupId, {
    int limit = 500,
    MessageRowCache? cache,
  }) async {
    final all = [
      for (final m in [...?_messages[groupId]?.values])
        if (m.isReaction) m,
    ]..sort((a, b) => b.createdAtMicros.compareTo(a.createdAtMicros));
    return all.take(limit).toList();
  }

  // Edits as the vault store keeps them (its rules have their own test):
  // enough here for who may edit what, and in which order.
  final Map<String, List<GroupEdit>> _edits = {};
  final Map<String, List<GroupEdit>> _waiting = {};

  @override
  Future<void> putEdit(
    GroupEdit edit, {
    required bool Function(GroupStoredMessage target) allowed,
  }) async {
    final target = _messages[edit.groupId]?[edit.targetMessageId];
    if (target == null) {
      (_waiting[edit.targetMessageId] ??= []).add(edit);
    } else if (allowed(target)) {
      _apply(edit, target);
    }
  }

  void _apply(GroupEdit edit, GroupStoredMessage target) {
    final all = (_edits[edit.targetMessageId] ??= [])
      ..add(edit)
      ..sort((a, b) => a.createdAtMicros.compareTo(b.createdAtMicros));
    final original = target.originalContent ?? target.content!;
    final text = pb.MessageContent.fromBuffer(all.last.content).edit.newText;
    _messages[edit.groupId]![target.messageId] = GroupStoredMessage(
      groupId: target.groupId,
      messageId: target.messageId,
      createdAtMicros: target.createdAtMicros,
      mine: target.mine,
      epoch: target.epoch,
      generation: target.generation,
      content: (pb.MessageContent.fromBuffer(
        original,
      )..text = text).writeToBuffer(),
      check: target.check,
      senderDeviceId: target.senderDeviceId,
      editedAtMicros: all.last.createdAtMicros,
      originalContent: original,
      expiresAtMicros: target.expiresAtMicros,
    );
  }

  @override
  Future<void> applyWaitingEdits(
    String groupId,
    String messageId, {
    required bool Function(GroupStoredMessage target, GroupEdit edit) allowed,
  }) async {
    for (final edit in _waiting.remove(messageId) ?? const <GroupEdit>[]) {
      final target = _messages[groupId]![messageId]!;
      if (allowed(target, edit)) _apply(edit, target);
    }
  }

  @override
  Future<List<GroupEdit>> edits(String groupId, String messageId) async =>
      _edits[messageId] ?? const [];

  @override
  Future<GroupStoredMessage?> newestTimer(String groupId) async {
    final all = [
      for (final m in [...?_messages[groupId]?.values])
        if (m.isTimer) m,
    ]..sort((a, b) => b.createdAtMicros.compareTo(a.createdAtMicros));
    return all.isEmpty ? null : all.first;
  }

  final Map<String, int> _ttl = {};
  final Map<String, int> _renewed = {};

  @override
  Future<int?> lastSelfUpdate(String groupId) async => _renewed[groupId];

  @override
  Future<void> putLastSelfUpdate(String groupId, int micros) async =>
      _renewed[groupId] = micros;

  @override
  Future<int> disappearingTtl(String groupId) async => _ttl[groupId] ?? 0;

  @override
  Future<void> putDisappearingTtl(String groupId, int ttlSeconds) async =>
      _ttl[groupId] = ttlSeconds;

  @override
  Future<GroupPendingCreate?> pendingCreate() async => _pending;

  @override
  Future<void> putPendingCreate(GroupPendingCreate? pending) async =>
      _pending = pending;

  final Map<String, List<GroupPendingSend>> _pendingSends = {};

  @override
  Future<List<GroupPendingSend>> pendingSends(String groupId) async =>
      List<GroupPendingSend>.from(_pendingSends[groupId] ?? const []);

  @override
  Future<void> putPendingSend(String groupId, GroupPendingSend send) async {
    final list = _pendingSends.putIfAbsent(groupId, () => []);
    list.removeWhere((s) => s.idempotencyKey == send.idempotencyKey);
    list.add(send);
  }

  @override
  Future<void> deletePendingSend(String groupId, String idempotencyKey) async {
    _pendingSends[groupId]?.removeWhere(
      (s) => s.idempotencyKey == idempotencyKey,
    );
  }

  final Map<String, List<GroupOutboxRow>> _outbox = {};
  final Map<String, (DateTime, Duration)> _holds = {};
  final Map<String, pb.ListGroupMessagesResponse> _pages = {};

  @override
  Future<GroupOutboxRead> outbox(String groupId) async => GroupOutboxRead(
    [...?_outbox[groupId]]
      ..sort((a, b) => a.createdAtMicros.compareTo(b.createdAtMicros)),
  );

  @override
  Future<void> reviewOutbox(String groupId) async {}

  @override
  Future<List<String>> outboxGroups() async => [
    for (final e in _outbox.entries)
      if (e.value.isNotEmpty) e.key,
  ];

  @override
  Future<void> putOutbox(String groupId, GroupOutboxRow row) async {
    if (!_inWrite) throw StateError('outside write()');
    (_outbox[groupId] ??= [])
      ..removeWhere((r) => r.key == row.key)
      ..add(row);
  }

  @override
  Future<void> deleteOutbox(String key) async {
    if (!_inWrite) throw StateError('outside write()');
    for (final rows in _outbox.values) {
      rows.removeWhere((r) => r.key == key);
    }
    _holds.remove(key);
  }

  @override
  Future<void> clearOutbox(String groupId) async => _outbox.remove(groupId);

  @override
  Future<bool> confirmStored(String key) async =>
      _outbox.values.any((rows) => rows.any((r) => r.key == key));

  @override
  Future<void> holdOutbox(String key, DateTime until, Duration delay) async =>
      _holds[key] = (until, delay);

  @override
  Future<Duration?> outboxHold(String key, DateTime now) async =>
      _holds[key]?.$1.difference(now);

  @override
  Future<pb.ListGroupMessagesResponse?> page(String groupId) async =>
      _pages[groupId];

  @override
  Future<List<pb.Group>> pagedGroups() async => [
    for (final p in _pages.values) p.group,
  ];

  @override
  Future<void> putPage(pb.ListGroupMessagesResponse page) async =>
      _pages[page.group.id] = page;

  @override
  Future<void> deletePage(String groupId) async => _pages.remove(groupId);

  @override
  Future<Map<String, GroupStoredMessage>> feedRows(
    String groupId,
    Iterable<String> messageIds, {
    MessageRowCache? cache,
  }) async => {
    for (final id in messageIds)
      if (_messages[groupId]?[id] case final m? when !m.isReaction && !m.isPin)
        id: m,
  };

  @override
  Future<Set<String>> editTargets(
    String groupId,
    Iterable<String> messageIds,
  ) async => {
    for (final e in _edits.entries)
      if (e.value.any((edit) => messageIds.contains(edit.messageId))) e.key,
  };
}

// ------------------------------------------------------------------ server

class FakeGroupCommit {
  FakeGroupCommit(
    this.generation,
    this.epoch,
    this.data,
    this.sender,
    this.senderDevice,
  );

  final int generation;
  final int epoch;
  List<int> data;
  final String sender;

  /// "" for a commit from before the server stored it.
  String senderDevice;
}

class FakeGroupMsg {
  FakeGroupMsg(this.id, this.sender, this.at, this.req);

  final String id;
  final String sender;
  final int at;
  final pb.SendGroupMessageRequest req;
  bool unsent = false;
  int changedAt = 0;
}

class FakeGroup {
  FakeGroup(this.id, this.name);

  final String id;
  final String name;
  final List<String> members = [];
  final List<String> admins = [];
  final Map<String, List<String>> devices = {};
  List<String> pending = [];
  final Map<String, List<String>> rejoin = {};
  int generation = 1;
  int epoch = 1;
  final List<FakeGroupCommit> commits = [];
  final List<FakeGroupMsg> messages = [];
}

/// Ends an app at a chosen step: a step is the moment before or after a call
/// to the server or a write to the device's storage. From then on nothing it
/// does has an effect, until [GroupWorld.restart].
class KillSwitch {
  /// How many steps are left; null: it lives.
  int? after;
  bool dead = false;

  /// Steps taken so far.
  int steps = 0;

  void _step() {
    if (dead) throw StateError('killed');
    steps++;
    final left = after;
    if (left == null) return;
    if (left == 0) {
      dead = true;
      throw StateError('killed');
    }
    after = left - 1;
  }

  Future<T> around<T>(Future<T> Function() call) async {
    _step();
    final answer = await call();
    _step();
    return answer;
  }
}

class FakeGroupServer {
  /// No request gets through.
  bool offline = false;

  /// Thrown at the next lists of messages, one each.
  final List<AppException> refuseLists = [];

  /// Whose messages the caller blocked.
  String? hideSender;

  /// Since tokens are no longer taken (they expire).
  bool refuseSince = false;

  /// What every request takes, and how many arrived.
  Duration latency = Duration.zero;
  int requests = 0;

  /// One request on its way.
  Future<void> arrive() async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    if (offline) throw const NetworkException('offline');
    requests++;
  }

  final delays = <Duration>[];
  final ackKeys = <String>[];
  AppException? ackError;
  final Map<String, FakeGroup> groups = {};
  final Map<String, String> deviceOwner = {};
  final Map<String, List<pb.GroupWelcome>> welcomes = {};
  final Map<String, Object> _replays = {};
  var _n = 0;
  var _clock = 1000000;

  /// Moves the server clock on (message times are server stamps).
  void advance(Duration d) => _clock += d.inSeconds;
  var _change = 0;
  String? hideDevice;

  /// How many answers of a create, a send, an add or a reset are lost (done all the
  /// same).
  int loseAnswers = 0;
  set loseNextAnswer(bool lose) => loseAnswers = lose ? 1 : 0;
  var rejoinCalls = 0;
  var resetCalls = 0;

  /// The commit pairs devices reported, as (device, generation, epoch).
  final List<(String, int, int)> badCommits = [];

  /// `groups_reset` as the server has it.
  bool resetOn = true;

  String _id() => (++_n).toRadixString(16).padLeft(32, '0');
  tpb.Timestamp _ts() => tpb.Timestamp(seconds: Int64(_clock++));

  T _maybeLose<T>(T value) {
    if (loseAnswers > 0) {
      loseAnswers--;
      throw const NetworkException('lost');
    }
    return value;
  }

  Never _stale(FakeGroup g) => throw StaleEpochException(
    'stale',
    generation: g.generation,
    epoch: g.epoch,
  );

  /// The most devices a group ever had, those waiting for removal included, and
  /// the largest commit or welcome that got here.
  int mostDevices = 0;
  int largestWire = 0;

  void _measure(FakeGroup g, pb.GroupMlsChange c) {
    final tree = {for (final d in g.devices.values) ...d, ...g.pending};
    mostDevices = math.max(mostDevices, tree.length);
    largestWire = [
      largestWire,
      c.commit.length,
      c.welcome.length,
    ].reduce(math.max);
  }

  void _welcome(FakeGroup g, pb.GroupMlsChange c, int builtOn) {
    for (final d in c.welcomeDeviceIds) {
      // The newest welcome of a device to a group replaces an older one.
      welcomes[d]?.removeWhere((w) => w.groupId == g.id);
      final owner = deviceOwner[d]!;
      if (!g.members.contains(owner)) {
        throw const ValidationException('welcome to a non-member');
      }
      (g.devices[owner] ??= []).add(d);
      g.rejoin[owner]?.remove(d);
      welcomes
          .putIfAbsent(d, () => [])
          .add(
            pb.GroupWelcome(
              id: _id(),
              groupId: g.id,
              mlsGeneration: Int64(g.generation),
              mlsEpoch: Int64(builtOn),
              welcome: c.welcome,
            ),
          );
    }
    final senderOwner = deviceOwner[c.senderDeviceId]!;
    final own = g.devices[senderOwner] ??= [];
    if (!own.contains(c.senderDeviceId)) own.add(c.senderDeviceId);
    _measure(g, c);
  }

  void _applyCommit(
    FakeGroup g,
    String uid,
    pb.GroupMlsChange c,
    int epoch, {
    required Int64 generation,
  }) {
    if (epoch != g.epoch || generation.toInt() != g.generation) _stale(g);
    g.commits.add(
      FakeGroupCommit(g.generation, epoch, c.commit, uid, c.senderDeviceId),
    );
    g.epoch++;
  }

  pb.Group groupFor(String gid, String uid) {
    final g = groups[gid]!;
    return pb.Group(
      id: g.id,
      name: g.name,
      memberCount: g.members.length,
      callerIsAdmin: g.admins.contains(uid),
      encryption: GroupEncryption.GROUP_ENCRYPTION_MLS,
      mlsGeneration: Int64(g.generation),
      mlsEpoch: Int64(g.epoch),
      pendingRemovalDeviceIds: g.pending,
      members: [
        for (final m in g.members)
          pb.GroupMember(
            user: cpb.AuthorSnapshot(userId: m),
            admin: g.admins.contains(m),
            deviceIds: [
              for (final d in g.devices[m] ?? const <String>[])
                if (d != hideDevice) d,
            ],
            rejoinDeviceIds: g.rejoin[m] ?? const [],
          ),
      ],
    );
  }

  pb.GroupMessage _msgFor(FakeGroup g, FakeGroupMsg m, String uid) =>
      pb.GroupMessage(
        id: m.id,
        groupId: g.id,
        senderId: m.sender,
        fromSelf: m.sender == uid,
        createdAt: tpb.Timestamp(seconds: Int64(m.at)),
        encrypted: true,
        unsent: m.unsent,
        ciphertext: m.unsent ? null : m.req.ciphertext,
        reportCommitment: m.unsent ? null : m.req.reportCommitment,
        mlsGeneration: m.req.mlsGeneration,
        mlsEpoch: m.req.mlsEpoch,
        controlMessage: m.req.controlMessage,
        event: GroupEventKind.GROUP_EVENT_KIND_TEXT,
      );

  void unsend(String gid, String id) {
    final m = groups[gid]!.messages.firstWhere((m) => m.id == id);
    m.unsent = true;
    m.changedAt = ++_change;
  }

  // RPCs, by caller.

  pb.Group create(String uid, pb.CreateGroupRequest r) {
    final replay = _replays[r.idempotencyKey];
    if (replay is String) return _maybeLose(groupFor(replay, uid));
    final g = FakeGroup(_id(), r.name)
      ..members.addAll([uid, ...r.memberIds])
      ..admins.add(uid);
    for (final m in r.memberIds) {
      final welcomed = r.mlsInit.welcomeDeviceIds.any(
        (d) => deviceOwner[d] == m,
      );
      if (!welcomed) {
        throw const ValidationException('a member without a welcome');
      }
    }
    g.commits.add(
      FakeGroupCommit(1, 0, r.mlsInit.commit, uid, r.mlsInit.senderDeviceId),
    );
    _welcome(g, r.mlsInit, 0);
    groups[g.id] = g;
    _replays[r.idempotencyKey] = g.id;
    return _maybeLose(groupFor(g.id, uid));
  }

  pb.Group add(String uid, pb.AddGroupMembersRequest r) {
    final g = groups[r.groupId]!;
    if (_replays[r.idempotencyKey] != null) {
      return _maybeLose(groupFor(g.id, uid));
    }
    if (g.pending.isNotEmpty) _stale(g);
    final epoch = r.mlsEpoch.toInt();
    if (epoch != g.epoch) _stale(g);
    g.members.addAll(r.memberIds);
    _applyCommit(g, uid, r.mls, epoch, generation: r.mlsGeneration);
    _welcome(g, r.mls, epoch);
    _replays[r.idempotencyKey] = true;
    return _maybeLose(groupFor(g.id, uid));
  }

  pb.Group remove(String uid, pb.RemoveGroupMemberRequest r) {
    final g = groups[r.groupId]!;
    if (r.userId == uid) {
      g.pending = [...g.pending, ...?g.devices.remove(uid)];
    } else {
      _applyCommit(
        g,
        uid,
        r.mls,
        r.mlsEpoch.toInt(),
        generation: r.mlsGeneration,
      );
      g.devices.remove(r.userId);
    }
    g.members.remove(r.userId);
    g.admins.remove(r.userId);
    return groupFor(g.id, uid);
  }

  /// Runs once, after a send was stored and before its answer arrives.
  Future<void> Function()? onSent;

  /// Every send that reached the server, answered or not.
  final List<pb.SendGroupMessageRequest> sends = [];

  /// Thrown at the next sends, one each, before the server looks at them.
  final List<AppException> refuseSends = [];

  pb.GroupMessage send(String uid, pb.SendGroupMessageRequest r) {
    final g = groups[r.groupId]!;
    sends.add(r);
    if (refuseSends.isNotEmpty) throw refuseSends.removeAt(0);
    if (_replays[r.idempotencyKey] case final FakeGroupMsg m) {
      return _maybeLose(_msgFor(g, m, uid));
    }
    if (r.mlsEpoch.toInt() != g.epoch ||
        r.mlsGeneration.toInt() != g.generation ||
        g.pending.isNotEmpty) {
      _stale(g);
    }
    final id = expectedGroupMessageId(uid, g.id, r.idempotencyKey);
    final m = FakeGroupMsg(id, uid, _clock++, r)..changedAt = ++_change;
    g.messages.add(m);
    _replays[r.idempotencyKey] = m;
    return _maybeLose(_msgFor(g, m, uid));
  }

  /// Messages the group already holds, oldest first; their text is not here.
  void seed(
    String gid,
    List<({String id, String sender, DateTime at, bool control})> rows,
  ) {
    final g = groups[gid]!;
    for (final r in rows) {
      final seconds = r.at.millisecondsSinceEpoch ~/ 1000;
      if (seconds >= _clock) _clock = seconds + 1;
      g.messages.add(
        FakeGroupMsg(
          r.id,
          r.sender,
          seconds,
          pb.SendGroupMessageRequest(
            groupId: gid,
            ciphertext: const [1],
            mlsGeneration: Int64(g.generation),
            mlsEpoch: Int64(g.epoch),
            controlMessage: r.control,
          ),
        )..changedAt = ++_change,
      );
    }
  }

  pb.ListGroupMessagesResponse list(String uid, pb.ListGroupMessagesRequest r) {
    final g = groups[r.groupId]!;
    if (refuseLists.isNotEmpty) throw refuseLists.removeAt(0);
    if (r.sinceToken.isNotEmpty && refuseSince) {
      throw const ValidationException('expired', field: 'since_token');
    }
    if (!g.members.contains(uid)) throw const NotFoundException('group');
    final since = r.sinceToken.isEmpty ? 0 : int.parse(r.sinceToken);
    final rows = [
      for (final m in g.messages)
        if (m.changedAt > since && m.sender != hideSender) m,
    ]..sort((a, b) => a.changedAt.compareTo(b.changedAt));
    final out = [for (final m in rows) _msgFor(g, m, uid)];
    return pb.ListGroupMessagesResponse(
      messages: r.sinceToken.isEmpty ? out.reversed : out,
      sinceToken: '$_change',
    );
  }

  /// `CommitGroup` gets no answer.
  bool refuseCommits = false;

  pb.CommitGroupResponse commit(String uid, pb.CommitGroupRequest r) {
    if (refuseCommits) throw const NetworkException('offline');
    if (r.change.welcome.length > kGroupWireMax) {
      throw const ValidationException('welcome must be at most 65536 bytes');
    }
    final g = groups[r.groupId]!;
    final builtOn = g.epoch;
    _applyCommit(
      g,
      uid,
      r.change,
      r.mlsEpoch.toInt(),
      generation: r.mlsGeneration,
    );
    // As the server's applyGroupCommit: welcomed devices join their owner.
    if (r.change.welcomeDeviceIds.isNotEmpty) _welcome(g, r.change, builtOn);
    g.pending = [
      for (final d in g.pending)
        if (!r.removedDeviceIds.contains(d)) d,
    ];
    return pb.CommitGroupResponse(
      mlsGeneration: Int64(g.generation),
      mlsEpoch: Int64(g.epoch),
    );
  }

  /// As the server's RejoinGroup: a listed device becomes a pending removal;
  /// the device is listed for re-adding.
  pb.Group rejoin(String uid, pb.RejoinGroupRequest r) {
    final g = groups[r.groupId]!;
    if (!g.members.contains(uid)) throw const NotFoundException('group');
    if (deviceOwner[r.deviceId] != uid) {
      throw const ValidationException('device_id');
    }
    rejoinCalls++;
    if (r.badCommitGeneration > 0) {
      badCommits.add((
        r.deviceId,
        r.badCommitGeneration.toInt(),
        r.badCommitEpoch.toInt(),
      ));
    }
    if (g.devices[uid]?.remove(r.deviceId) ?? false) {
      if (!g.pending.contains(r.deviceId)) g.pending.add(r.deviceId);
    }
    final list = g.rejoin[uid] ??= [];
    if (!list.contains(r.deviceId)) list.add(r.deviceId);
    return groupFor(r.groupId, uid);
  }

  /// As the server's ResetGroupEncryption.
  pb.Group reset(String uid, pb.ResetGroupEncryptionRequest r) {
    resetCalls++;
    if (!resetOn) throw const FeatureDisabledException('groups_reset');
    final g = groups[r.groupId]!;
    if (_replays[r.idempotencyKey] != null) {
      return _maybeLose(groupFor(g.id, uid));
    }
    if (!g.admins.contains(uid)) {
      throw const ValidationException('only group admins can do this');
    }
    if (r.expectedGeneration.toInt() != g.generation) _stale(g);
    final had = {
      for (final m in g.members) m: {...?g.devices[m], ...?g.rejoin[m]},
    };
    g
      ..generation += 1
      ..epoch = 1
      ..pending = [];
    g.devices.clear();
    g.rejoin.clear();
    g.commits.add(
      FakeGroupCommit(
        g.generation,
        0,
        r.change.commit,
        uid,
        r.change.senderDeviceId,
      ),
    );
    _welcome(g, r.change, 0);
    for (final MapEntry(key: m, value: devices) in had.entries) {
      final left = devices.difference({...?g.devices[m]});
      if (left.isNotEmpty) g.rejoin[m] = [...left];
    }
    resetsBy.add(uid);
    _replays[r.idempotencyKey] = true;
    return _maybeLose(groupFor(g.id, uid));
  }

  /// Runs once, just before the server handles a reset (another admin's).
  Future<void> Function()? beforeReset;

  /// Who reset a group, in order (the system lines of the thread).
  final List<String> resetsBy = [];

  /// [uid]'s [device] sends [commit] as a commit of [gid]'s current epoch and
  /// the server takes it: what a faulty or hostile app can still do.
  void storeCommit(String gid, String uid, String device, List<int> commit) {
    final g = groups[gid]!;
    this.commit(
      uid,
      pb.CommitGroupRequest(
        groupId: gid,
        mlsGeneration: Int64(g.generation),
        mlsEpoch: Int64(g.epoch),
        change: pb.GroupMlsChange(commit: commit, senderDeviceId: device),
      ),
    );
  }

  /// Drops the commits up to [epoch] (commit retention).
  void expireCommits(String gid, int epoch) =>
      groups[gid]!.commits.removeWhere((c) => c.epoch <= epoch);

  pb.ListGroupCommitsResponse commits(pb.ListGroupCommitsRequest r) {
    final g = groups[r.groupId]!;
    return pb.ListGroupCommitsResponse(
      commits: [
        for (final c in g.commits)
          if (MlsPair(c.generation, c.epoch).compareTo(
                MlsPair(r.afterGeneration.toInt(), r.afterEpoch.toInt()),
              ) >
              0)
            pb.GroupCommit(
              mlsGeneration: Int64(c.generation),
              mlsEpoch: Int64(c.epoch),
              commit: c.data,
              senderId: c.sender,
              senderDeviceId: c.senderDevice,
              createdAt: _ts(),
            ),
      ],
    );
  }
}

class _Api implements GroupApi {
  _Api(this.s, this.uid, this.kill);

  final FakeGroupServer s;
  final String uid;
  final KillSwitch kill;

  Future<T> _run<T>(FutureOr<T> Function() call) => kill.around(() async {
    await s.arrive();
    return call();
  });

  @override
  Future<pb.Group> createGroup(pb.CreateGroupRequest request) =>
      _run(() => s.create(uid, request));

  @override
  Future<pb.Group> getGroup(String groupId) =>
      _run(() => s.groupFor(groupId, uid));

  @override
  Future<pb.Group> addMembers(pb.AddGroupMembersRequest request) =>
      _run(() => s.add(uid, request));

  @override
  Future<pb.Group> removeMember(pb.RemoveGroupMemberRequest request) =>
      _run(() => s.remove(uid, request));

  @override
  Future<pb.GroupMessage> send(pb.SendGroupMessageRequest request) =>
      _run(() async {
        final answer = s.send(uid, request);
        final hook = s.onSent;
        s.onSent = null;
        await hook?.call();
        return answer;
      });

  @override
  Future<pb.ListGroupMessagesResponse> listMessages(
    pb.ListGroupMessagesRequest request,
  ) => _run(() => s.list(uid, request));

  @override
  Future<pb.CommitGroupResponse> commit(pb.CommitGroupRequest request) =>
      _run(() => s.commit(uid, request));

  @override
  Future<pb.ListGroupCommitsResponse> listCommits(
    pb.ListGroupCommitsRequest request,
  ) => _run(() => s.commits(request));

  @override
  Future<pb.ListGroupWelcomesResponse> listWelcomes(String deviceId) => _run(
    () => pb.ListGroupWelcomesResponse(
      welcomes: s.welcomes[deviceId] ?? const [],
    ),
  );

  @override
  Future<void> ackWelcomes(pb.AckGroupWelcomesRequest request) async {
    s.ackKeys.add(request.idempotencyKey);
    if (s.ackError case final error?) throw error;
    s.welcomes[request.deviceId]?.removeWhere(
      (w) => request.ids.contains(w.id),
    );
  }

  @override
  Future<pb.Group> rejoin(pb.RejoinGroupRequest request) =>
      _run(() => s.rejoin(uid, request));

  @override
  Future<pb.Group> resetEncryption(
    pb.ResetGroupEncryptionRequest request,
  ) async {
    final before = s.beforeReset;
    s.beforeReset = null;
    await before?.call();
    return s.reset(uid, request);
  }
}
