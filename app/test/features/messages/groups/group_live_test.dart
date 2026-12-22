import 'dart:convert';
import 'dart:typed_data';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/messages/domain/thread_poller.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:protobuf/protobuf.dart';

import 'fake_group_reads.dart';
import 'group_world.dart';

// An open encrypted group without any push (R4), drawn from the vault first
// (R6), and what it decrypts and asks (U5). The counts are limits: a change
// that makes a poll dearer, or decrypts what was decrypted, fails here.

/// Holds the poller's pull; the test decides when it is due.
class _Poller implements ThreadPoller {
  _Poller(this.pull, this.pushed);

  final Future<PollResult> Function() pull;
  final bool Function() pushed;
  final List<String> calls = [];

  @override
  bool isRunning = false;

  @override
  void start() => isRunning = true;
  @override
  void stop() => isRunning = false;
  @override
  void noteInput() => calls.add('input');
  @override
  void setVisible(bool visible) => calls.add('visible $visible');
  @override
  void onPush() => calls.add('push');
  @override
  void dispose() => calls.add('dispose');
}

void main() {
  late FakeGroupServer server;
  late GroupWorld world;
  late String gid;
  late GroupChats chats;
  late _Poller poller;

  GroupChats chatsOf(String name, String user) => GroupChats(
    repository: FakeGroupReads(server, user),
    crypto: world.crypto(name),
    canEncrypt: () => true,
    encryptionRequired: () => true,
    newKey: () async => 'unused',
  );

  GroupThreadCubit open() => GroupThreadCubit(
    chats,
    gid,
    now: () => world.clock,
    poller: (pull, {required pushed}) => poller = _Poller(pull, pushed),
  );

  setUp(() async {
    server = FakeGroupServer();
    world = GroupWorld(server, vault: true);
    await world.addDevice('alice', 'a1');
    await world.addDevice('bob', 'b1');
    gid =
        (await world.crypto('a1').createGroup(name: 'Trip', memberIds: ['bob']))
            .id;
    await world.crypto('b1').sync(gid);
    chats = chatsOf('a1', 'alice');
  });
  tearDown(() => world.close());

  Future<void> bob(String text) => world.crypto('b1').sendText(gid, text);
  List<String> texts(GroupThreadCubit c) => [
    for (final i in c.state.thread!.items) i.text,
  ];
  int decrypted() => world.ciphers['a1']!.messagesOpened;

  /// [n] messages and as many reactions, all read by Alice.
  Future<void> history(int n) async {
    for (var i = 0; i < n; i++) {
      await bob('message $i');
      final id = server.groups[gid]!.messages.last.id;
      await world.crypto('b1').sendReaction(gid, id, '👍');
    }
    await world.crypto('a1').sync(gid);
  }

  test(
    'with no push at all, polls bring messages, edits and reactions',
    () async {
      final cubit = open();
      await cubit.load();
      expect(poller.isRunning, isTrue);
      await bob('hello');
      expect((await poller.pull()).newMessages, isTrue);
      expect(texts(cubit), ['hello']);

      final id = server.groups[gid]!.messages.single.id;
      await world.crypto('b1').sendEdit(gid, id, 'hello all');
      await world.crypto('b1').sendReaction(gid, id, '👍');
      expect((await poller.pull()).newMessages, isFalse);
      final item = cubit.state.thread!.items.single;
      expect((item.text, item.edited), ('hello all', true));
      expect(item.reactions.single.emoji, '👍');
      server.unsend(gid, id);
      await poller.pull();
      expect(cubit.state.thread!.items.single.kind, GroupItemKind.unsent);
      await cubit.close();
      expect(poller.calls.last, 'dispose');
    },
  );

  test('a poll is ONE call, with news or without; a quiet one changes and '
      'decrypts nothing', () async {
    await history(3);
    final cubit = open();
    await cubit.load();
    final before = cubit.state;
    server.requests = 0;
    final rows = decrypted();
    for (var i = 1; i <= 5; i++) {
      expect((await poller.pull()).newMessages, isFalse);
      expect(server.requests, i);
    }
    expect(identical(cubit.state, before), isTrue, reason: 'no rebuild');
    expect(decrypted(), rows);

    await bob('news');
    server.requests = 0;
    await poller.pull();
    expect(texts(cubit).last, 'news');
    expect(server.requests, 1, reason: 'opened from what the poll answered');
    await cubit.close();
  });

  test('one new message decrypts one row, whatever is loaded', () async {
    await history(60);
    final cubit = open();
    await cubit.load();
    while (cubit.state.thread!.nextPageToken.isNotEmpty) {
      await cubit.loadOlder();
    }
    expect(cubit.state.thread!.items, hasLength(60));
    for (var i = 0; i < 3; i++) {
      await bob('new $i');
      final before = decrypted();
      await poller.pull();
      expect(texts(cubit).last, 'new $i');
      expect(decrypted() - before, 1);
    }
    await cubit.close();
  });

  test('new keys: the poll syncs, and everything is read', () async {
    final cubit = open();
    await cubit.load();
    await world.addDevice('carol', 'c1');
    server.groups[gid]!.admins.add('bob');
    await world.crypto('b1').addMembers(gid, ['carol']);
    await bob('welcome Carol');
    await poller.pull();
    expect(texts(cubit), ['welcome Carol']);
    expect(cubit.state.thread!.group.members, hasLength(3));
    expect(cubit.state.thread!.trust!.trusted, isTrue);
    await bob('and again');
    server.requests = 0;
    await poller.pull();
    expect(server.requests, 1, reason: 'settled again');
    await cubit.close();
  });

  test('opened again: drawn from the vault with no call, then brought up to '
      'date', () async {
    await history(5);
    await (open()..load()).stream.firstWhere(
      (s) => s.thread != null && !s.thread!.stored,
    );
    // Away for a while; one of the new messages came with a push.
    await bob('by push');
    await world.crypto('a1').sync(gid);
    await bob('not yet here');

    server.requests = 0;
    final stored = (await chats.openStored(gid))!;
    expect(server.requests, 0);
    expect(
      [for (final i in stored.items) i.text],
      [for (var i = 0; i < 5; i++) 'message $i', 'by push'],
    );
    expect(stored.items.first.reactions, hasLength(1));
    expect(stored.items.first.message.senderId, 'bob');

    final seen = <GroupThread>[];
    final cubit = open();
    cubit.stream.listen((s) => seen.add(s.thread!));
    await cubit.load();
    expect(seen.first.stored, isTrue);
    expect(cubit.state.thread!.stored, isFalse);
    expect(texts(cubit), [
      for (var i = 0; i < 5; i++) 'message $i',
      'by push',
      'not yet here',
    ]);
    expect(
      {for (final i in cubit.state.thread!.items) i.id},
      hasLength(7),
      reason: 'each once',
    );
    await cubit.close();
  });

  test('offline, on a new launch: the thread is there, and the first poll '
      'with a network completes it', () async {
    await history(2);
    await chats.open(gid);
    server.offline = true;
    await world.reopenVault('a1');
    chats = chatsOf('a1', 'alice');
    final cubit = open();
    await cubit.load();
    expect(texts(cubit), ['message 0', 'message 1']);
    expect(cubit.state.thread!.group.name, 'Trip');
    expect(cubit.state.error, isNull);

    server.offline = false;
    await bob('while you were away');
    world.clock = world.clock.add(kGroupBehindSyncEvery);
    expect((await poller.pull()).newMessages, isTrue);
    expect(texts(cubit).last, 'while you were away');
    expect(cubit.state.thread!.settled, isTrue);
    await cubit.close();
  });

  test('opening decrypts each row once: for the first look, not again when the '
      'server answered', () async {
    await history(20);
    await chats.open(gid);
    final before = decrypted();
    final cubit = open();
    await cubit.load();
    expect(cubit.state.thread!.stored, isFalse);
    expect(decrypted() - before, 40, reason: '20 messages and 20 reactions');
    await cubit.close();
  });

  test('someone blocked while away: their messages are gone once the server '
      'answered', () async {
    await history(2);
    await chats.open(gid);
    server.hideSender = 'bob';
    final cubit = open();
    await cubit.load();
    expect(cubit.state.thread!.items, isEmpty);
    await cubit.close();
  });

  test('a since token that is no longer taken, or a long absence: the thread '
      'is read anew', () async {
    await history(1);
    final cubit = open();
    await cubit.load();
    server.refuseSince = true;
    await bob('after');
    await poller.pull();
    expect(texts(cubit), ['message 0', 'after']);
    server.refuseSince = false;
    for (var i = 0; i < kGroupSincePage; i++) {
      await bob('many $i');
    }
    await poller.pull();
    expect(texts(cubit).last, 'many ${kGroupSincePage - 1}');
    // More than a page came at once: older pages load on from the new one.
    expect(cubit.state.thread!.items, hasLength(50));
    while (cubit.state.thread!.nextPageToken.isNotEmpty) {
      await cubit.loadOlder();
    }
    expect(texts(cubit), [
      'message 0',
      'after',
      for (var i = 0; i < kGroupSincePage; i++) 'many $i',
    ]);
    await cubit.close();
  });

  test(
    'a group this device waits to join is not synced at every poll',
    () async {
      await world.addDevice('alice', 'a2');
      chats = chatsOf('a2', 'alice');
      final cubit = open();
      await cubit.load();
      expect(cubit.state.thread!.joined, isFalse);
      server.requests = 0;
      for (var i = 0; i < 4; i++) {
        await poller.pull();
      }
      expect(server.requests, 0);
      world.clock = world.clock.add(kGroupBehindSyncEvery);
      await poller.pull();
      expect(server.requests, greaterThan(0));
      await cubit.close();
    },
  );

  test('a rate limit reaches the poller; a group this user left stops '
      'it', () async {
    final cubit = open();
    await cubit.load();
    server.refuseLists.add(const RateLimitedException('slow down'));
    await expectLater(poller.pull(), throwsA(isA<RateLimitedException>()));
    server.offline = true;
    expect((await poller.pull()).newMessages, isFalse);
    expect(poller.isRunning, isTrue);
    server.offline = false;
    server.groups[gid]!.members.remove('alice');
    await poller.pull();
    expect(poller.isRunning, isFalse);
    await cubit.close();
  });

  test('push covers a group that is loaded and not muted', () async {
    final cubit = open();
    expect(poller.pushed(), isFalse, reason: 'not known yet');
    await cubit.load();
    expect(poller.pushed(), isTrue);
    cubit.emit(
      cubit.state.copyWith(
        thread: cubit.state.thread!.withGroup(
          cubit.state.thread!.group.deepCopy()..callerMuted = true,
        ),
      ),
    );
    expect(poller.pushed(), isFalse);
    await cubit.close();
  });

  test(
    'what is kept of a page holds no message bytes, and is sealed',
    () async {
      await history(2);
      await chats.open(gid);
      final page = (await world.store('a1').page(gid))!;
      expect(page.messages, isNotEmpty);
      for (final m in page.messages) {
        expect(m.ciphertext, isEmpty);
        expect(m.reportCommitment, isEmpty);
        expect(m.text, isEmpty);
      }
      final rows = await world.databases['a1']!
          .customSelect('SELECT value FROM vault_settings')
          .get();
      for (final r in rows) {
        final raw = latin1.decode(r.read<Uint8List>('value'));
        expect(raw.contains('Trip'), isFalse);
      }
    },
  );
}
