// Encrypted groups against the real API on the emulators (scripts/e2ee-smoke.sh): three people, four devices, the
// production group code over real vaults, with the fake MLS engine. A group survives a temporary engine failure, refuses
// an update the server can see is wrong, stops cleanly at one it cannot, names the device that sent it, and gets going
// again with an admin's reset that every device sees (audit R1, R2; P0 exit criterion 2).

import 'dart:convert';
import 'dart:typed_data';

import 'package:dzeroth/core/crypto/crypto_types.dart';
import 'package:dzeroth/core/feature_flags/service_feature_gate.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/messages/groups/data/groups_repository.dart';
import 'package:dzeroth/features/messages/groups/data/vault_group_state_store.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_copy.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/messages/groups/group_world.dart' show FlakyCryptoEngine;
import 'smoke_world.dart';

const _api = String.fromEnvironment('GROUPS_SMOKE_API');
const _authHost = String.fromEnvironment('GROUPS_SMOKE_AUTH');
const _project = String.fromEnvironment('GROUPS_SMOKE_PROJECT');
const _run = String.fromEnvironment('GROUPS_SMOKE_RUN');

void main() {
  group(
    'Groups smoke: three people, four devices, the real API',
    skip: _api.isEmpty
        ? 'GROUPS_SMOKE_API is empty: run through `make e2ee-smoke`'
        : null,
    _scenario,
  );
}

/// The device's line to the server, which can fail.
class _Line extends GroupsRepository {
  _Line({required super.apiClient, required super.gate});

  /// Airplane mode.
  bool down = false;

  /// How many sends the server gets and stores, but whose answer is lost.
  int loseAnswers = 0;

  /// Every send that left the device: its key and its bytes.
  final List<(String, List<int>)> sent = [];

  /// The reads made.
  int lists = 0;
  int groups = 0;

  void _up() {
    if (down) throw const NetworkException('airplane mode');
  }

  @override
  Future<pb.GroupMessage> send(pb.SendGroupMessageRequest request) async {
    _up();
    sent.add((request.idempotencyKey, request.ciphertext));
    final answer = await super.send(request);
    if (loseAnswers > 0) {
      loseAnswers--;
      throw const NetworkException('the answer was lost');
    }
    return answer;
  }

  @override
  Future<pb.Group> getGroup(String groupId) async {
    _up();
    groups++;
    return super.getGroup(groupId);
  }

  @override
  Future<pb.ListGroupMessagesResponse> listMessages(
    pb.ListGroupMessagesRequest request,
  ) async {
    _up();
    lists++;
    return super.listMessages(request);
  }
}

/// One device's group chats, wired as bootstrap wires them (groups_wiring.dart).
class _Groups {
  _Groups(this.world, this.device, {this.outbox = false}) {
    repository = _Line(
      apiClient: device.api,
      gate: ServiceFeatureGate(isEnabled: () => device.user.has('groups')),
    );
    store = VaultGroupStateStore(device.session);
    chats = GroupChats(
      repository: repository,
      crypto: GroupCrypto(
        store: store,
        engine: () => engine,
        api: repository,
        keys: KeysGroupClaims(device.keys),
        ownUserId: () => device.user.userId,
        newKey: () async => SmokeWorld.newKey(),
        now: world.clock.now,
      ),
      canEncrypt: () => true,
      encryptionRequired: () => false,
      newKey: () async => SmokeWorld.newKey(),
      outboxOn: () => outbox && device.user.has('groups_outbox'),
    );
  }

  /// Messages go through the outbox (flag `groups_outbox`).
  final bool outbox;
  final SmokeWorld world;
  final SmokeDevice device;
  final FlakyCryptoEngine engine = FlakyCryptoEngine();
  late final _Line repository;
  late final VaultGroupStateStore store;
  late final GroupChats chats;

  String get name => device.name;

  Future<String> deviceId() async =>
      utf8.decode((await device.vault.deviceId())!);

  Future<List<String>> texts(String gid) async => [
    for (final i in (await chats.open(gid)).items)
      if (i.kind == GroupItemKind.text) i.text,
  ];
}

void _scenario() {
  SmokeWorld? world;
  late SmokeWorld w;
  late SmokeUser alice, bob, carol;
  late _Groups a1, a2, b1, c1;
  late List<_Groups> all;
  late String gid;
  final before = 'before $_run';
  final after = 'after $_run';

  Future<_Groups> start(String name, SmokeUser user) async {
    final device = await w.newDevice(name, user);
    await device.launch();
    return _Groups(w, device);
  }

  /// A commit from [from]'s device through the raw RPC, as a faulty app would send it.
  Future<void> rawCommit(_Groups from, Uint8List commit) async {
    final group = await from.repository.getGroup(gid);
    await from.repository.commit(
      pb.CommitGroupRequest(
        idempotencyKey: SmokeWorld.newKey(),
        groupId: gid,
        mlsGeneration: group.mlsGeneration,
        mlsEpoch: group.mlsEpoch,
        change: pb.GroupMlsChange(
          commit: commit,
          senderDeviceId: await from.deviceId(),
        ),
      ),
    );
  }

  /// A real next commit of [from]'s state.
  Future<Uint8List> nextCommit(_Groups from) async {
    final device = (await from.store.device())!;
    final local = (await from.store.group(gid))!;
    return (await from.engine.selfUpdate(device.state, local.state)).commit;
  }

  setUpAll(() async {
    if (_api.isEmpty) return;
    if (_run.isEmpty) {
      fail('GROUPS_SMOKE_RUN is empty: scripts/e2ee-smoke.sh passes it');
    }
    w = world = SmokeWorld(
      apiBase: _api,
      auth: SmokeAuth(host: _authHost, project: _project),
      run: _run,
    );
    alice = await w.newUser('ga');
    bob = await w.newUser('gb');
    carol = await w.newUser('gc');
    for (final (who, whom) in [
      (alice, bob),
      (bob, alice),
      (alice, carol),
      (carol, alice),
    ]) {
      await w.follow(who, whom);
    }
    a1 = await start('GA1', alice);
    a2 = await start('GA2', alice);
    b1 = await start('GB1', bob);
    c1 = await start('GC1', carol);
    all = [a1, a2, b1, c1];
  });

  tearDownAll(() async => world?.close());

  test(
    'a group keeps going through failures, a bad update and a reset',
    () async {
      expect(alice.has('groups'), isTrue, reason: 'FEATURE_GROUPS is on');
      expect(
        alice.has('groups_reset'),
        isTrue,
        reason: 'FEATURE_GROUPS_RESET is on',
      );

      // 1. Four devices in one encrypted group.
      gid = (await a1.chats.create(
        name: 'Smoke',
        memberIds: [bob.userId, carol.userId],
      )).id;
      await a1.chats.send((await a1.chats.open(gid)).group, before);
      for (final d in all) {
        final thread = await d.chats.open(gid);
        expect(thread.joined, isTrue, reason: d.name);
        expect(await d.texts(gid), [before], reason: d.name);
      }

      // 2. A temporary engine failure on one device costs it nothing.
      const hiccup = 'sent during a hiccup';
      b1.engine.fail = MlsErrorCode.internal;
      await a1.chats.send((await a1.chats.open(gid)).group, hiccup);
      final waiting = await b1.chats.open(gid);
      expect(waiting.items.last.kind, GroupItemKind.waiting);
      expect(waiting.retryAfter, kGroupRetrySpacing);
      b1.engine.fail = null;
      w.clock.advance(kGroupRetrySpacing);
      expect(await b1.texts(gid), [before, hiccup]);

      // 3. The server refuses what it can see is not this group's next commit.
      final good = await nextCommit(c1);
      final refused = <String, Uint8List>{
        'junk': Uint8List.fromList(utf8.encode('not a commit')),
        'another epoch': Uint8List.fromList(good)..[4 + 1 + 32 + 7] = 99,
        'another group': Uint8List.fromList(good)..[4 + 1] ^= 0xff,
        'not a commit': Uint8List.fromList(good)..[4 + 1 + 32 + 8] = 1,
      };
      for (final MapEntry(key: what, value: bytes) in refused.entries) {
        await expectLater(
          rawCommit(c1, bytes),
          throwsA(isA<ValidationException>()),
          reason: what,
        );
      }
      await b1.chats.send((await b1.chats.open(gid)).group, 'still fine');
      expect(await a1.texts(gid), [before, hiccup, 'still fine']);

      // 4. One it cannot see through: the header is right, the inside is not. Every device stops, keeps its history,
      // and names Carol's device.
      final broken = Uint8List.fromList(await nextCommit(c1));
      broken[broken.length - 1] ^= 1;
      await rawCommit(c1, broken);
      for (final d in [a1, a2, b1]) {
        for (var i = 0; i < 2; i++) {
          final thread = await d.chats.open(gid);
          expect(thread.joined, isFalse, reason: d.name);
          final repair = thread.repair!;
          expect(repair.senderId, carol.userId, reason: d.name);
          expect(repair.senderDeviceId, await c1.deviceId(), reason: d.name);
          expect((await d.store.repair(gid))!.reported, isTrue, reason: d.name);
          expect(
            groupRepairCause(
              thread.group,
              repair,
              ownUserId: d.device.user.userId,
            ),
            endsWith('\'s device couldn\'t be applied.'),
            reason: d.name,
          );
        }
        expect(await d.texts(gid), [
          before,
          hiccup,
          'still fine',
        ], reason: d.name);
      }
      await expectLater(
        b1.chats.send((await b1.chats.open(gid)).group, 'lost?'),
        throwsA(isA<GroupCryptoException>()),
      );
      expect(
        (await c1.chats.open(gid)).joined,
        isFalse,
        reason: 'the sender too',
      );

      // 5. A member cannot reset; an admin can, once.
      final stopped = (await a1.chats.open(gid)).group;
      await expectLater(
        b1.chats.resetEncryption((await b1.chats.open(gid)).group),
        throwsA(isA<AppException>()),
      );
      expect((await a1.repository.getGroup(gid)).mlsGeneration, Int64(1));
      await a1.chats.resetEncryption(stopped);
      await a2.chats.resetEncryption(
        stopped,
      ); // the same banner, a moment later
      expect((await a1.repository.getGroup(gid)).mlsGeneration, Int64(2));

      // 6. Every device is back, with its history, the new message and one permanent line saying who reset it.
      await a1.chats.send((await a1.chats.open(gid)).group, after);
      for (final d in all) {
        final thread = await d.chats.open(gid);
        expect(thread.joined, isTrue, reason: d.name);
        expect(thread.repair, isNull, reason: d.name);
        expect(thread.trust!.trusted, isTrue, reason: d.name);
        expect(await d.texts(gid), [
          before,
          hiccup,
          'still fine',
          after,
        ], reason: d.name);
        final resets = [
          for (final i in thread.items)
            if (i.message.event ==
                GroupEventKind.GROUP_EVENT_KIND_ENCRYPTION_RESET)
              i,
        ];
        expect(resets, hasLength(1), reason: d.name);
        expect(resets.single.message.senderId, alice.userId, reason: d.name);
        expect(
          groupSystemLine(
            thread.group,
            resets.single.message,
            ownUserId: d.device.user.userId,
          ),
          endsWith(
            'reset this group\'s encryption. New messages use new keys.',
          ),
          reason: d.name,
        );
      }
      // And it goes on: the device it came from sends, and everyone reads it.
      await c1.chats.send((await c1.chats.open(gid)).group, 'carol is back');
      for (final d in all) {
        expect(await d.texts(gid), contains('carol is back'), reason: d.name);
      }
      for (final d in all) {
        expect(d.device.reported, isEmpty, reason: d.name);
      }
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test('the outbox: written in airplane mode, the app killed, the answer lost; '
      'everyone reads it once', () async {
    expect(bob.has('groups_outbox'), isTrue, reason: 'the flag is on');
    Future<void> settled(_Groups d) async {
      for (var i = 0; i < 600; i++) {
        if ((await d.store.outbox(gid)).rows.isEmpty) return;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      fail('still waiting: ${await d.chats.queue(gid)}');
    }

    var line = _Groups(w, b1.device, outbox: true);
    final group = (await line.chats.open(gid)).group;
    // 1. In airplane mode: written, and shown as waiting.
    line.repository.down = true;
    expect(await line.chats.send(group, 'plane 1 $_run'), isTrue);
    expect(await line.chats.send(group, 'plane 2 $_run'), isTrue);
    await line.chats.drain(gid);
    expect(line.repository.sent, isEmpty);
    line.chats.clearSession();

    // 2. The app is killed and starts again, still in airplane mode.
    await b1.device.shutdown();
    await b1.device.launch();
    line = _Groups(w, b1.device, outbox: true)..repository.down = true;
    final offline = (await line.chats.openStored(gid))!;
    expect(offline.group.name, 'Smoke');
    expect(offline.items, isNotEmpty);
    expect(offline.queue.messages.map((m) => m.text), [
      'plane 1 $_run',
      'plane 2 $_run',
    ]);

    // 3. Back online, and every answer is lost: the server has the
    // message, the device does not know it. Killed again there.
    line.repository
      ..down = false
      ..loseAnswers = 1000;
    await line.chats.drain(gid);
    final tries = [...line.repository.sent];
    expect(tries.length, greaterThanOrEqualTo(3));
    expect({for (final t in tries) t.$1}, hasLength(1));
    for (final t in tries) {
      expect(t.$2, tries.first.$2, reason: 'the same bytes, every time');
    }
    line.chats.clearSession();
    await b1.device.shutdown();
    await b1.device.launch();

    // 4. The next launch finishes it.
    line = _Groups(w, b1.device, outbox: true);
    await line.chats.drainAll();
    await settled(line);
    final sent = line.repository.sent;
    expect(
      sent
          .where((t) => t.$1 == tries.first.$1)
          .every((t) => '${t.$2}' == '${tries.first.$2}'),
      isTrue,
    );
    for (final d in [a1, a2, line, c1]) {
      final texts = await d.texts(gid);
      expect(
        [
          for (final t in texts)
            if (t.startsWith('plane')) t,
        ],
        ['plane 1 $_run', 'plane 2 $_run'],
        reason: '${d.name}: each once, in order',
      );
    }
    expect(b1.device.reported, isEmpty);
    line.chats.clearSession();
  }, timeout: const Timeout(Duration(minutes: 3)));

  test(
    'with no push: an open group is drawn from the vault, and one-call polls '
    'bring what the others write',
    () async {
      final line = _Groups(w, c1.device);
      await line.chats.open(gid);
      final stored = (await line.chats.openStored(gid))!;
      expect(stored.items, isNotEmpty);
      var thread = await line.chats.open(gid);
      expect(
        [for (final i in stored.items) i.id],
        [for (final i in thread.items) i.id],
      );
      expect(thread.settled, isTrue);

      line.repository.lists = 0;
      expect(await line.chats.refresh(thread), same(thread), reason: 'quiet');
      expect(line.repository.lists, 1);

      for (var i = 0; i < 3; i++) {
        final text = 'poll $i $_run';
        await a1.chats.send((await a1.chats.open(gid)).group, text);
        line.repository
          ..lists = 0
          ..groups = 0;
        thread = (await line.chats.refresh(thread))!;
        expect(thread.items.last.text, text);
        expect(thread.items.last.unverified, isFalse);
        expect((line.repository.lists, line.repository.groups), (1, 0));
      }
      expect(c1.device.reported, isEmpty);
      line.chats.clearSession();
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
