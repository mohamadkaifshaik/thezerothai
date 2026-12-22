import 'package:dzeroth/features/messages/domain/e2ee/sender/message_attachment.dart';
import 'package:fixnum/fixnum.dart' show Int64;

import 'dart:async' show unawaited;
import 'dart:typed_data';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/messages/data/message_outbox.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart'
    show SendProblem, SendProgress, UnsentDiscard;
import 'package:dzeroth/features/messages/groups/data/groups_repository.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

import 'group_world.dart';

// The outbox through the facade the screens use, over the group server fake
// and real vaults: the flag, what a thread shows, and an app started offline.

class _Repo implements GroupsRepository {
  _Repo(this.server, this.uid);

  final FakeGroupServer server;
  final String uid;

  T _online<T>(T Function() call) {
    if (server.offline) throw const NetworkException('offline');
    return call();
  }

  @override
  Future<pb.ListGroupMessagesResponse> listMessages(
    pb.ListGroupMessagesRequest request,
  ) async => _online(() => server.list(uid, request));

  @override
  Future<pb.Group> getGroup(String groupId) async =>
      _online(() => server.groupFor(groupId, uid));

  @override
  Future<pb.ListGroupsResponse> listGroups({
    String pageToken = '',
    int pageSize = 0,
    bool archivedOnly = false,
  }) async => _online(
    () => pb.ListGroupsResponse(
      groups: [for (final id in server.groups.keys) server.groupFor(id, uid)],
    ),
  );

  @override
  Future<void> markRead(String groupId) async => _online(() {});

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  late FakeGroupServer server;
  late GroupWorld world;
  late String gid;
  late bool flag;
  late Set<String> blocked;
  var localIds = 0;

  setUp(() async {
    flag = true;
    blocked = {};
    server = FakeGroupServer();
    world = GroupWorld(server, vault: true);
    await world.addDevice('alice', 'a1');
    await world.addDevice('bob', 'b1');
    gid =
        (await world.crypto('a1').createGroup(name: 'Trip', memberIds: ['bob']))
            .id;
    await world.crypto('b1').sync(gid);
  });
  tearDown(() => world.close());

  GroupChats chatsOf(String name, String user) => GroupChats(
    repository: _Repo(server, user),
    crypto: world.crypto(name),
    canEncrypt: () => true,
    encryptionRequired: () => true,
    newKey: () async => 'local-${localIds++}',
    outboxOn: () => flag,
    notBlocked: (ids, {required ask}) async => ids.difference(blocked),
  );

  Future<void> until(Future<bool> Function() done) async {
    for (var i = 0; i < 400; i++) {
      if (await done()) return;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail('never happened');
  }

  Future<bool> empty() async =>
      (await world.crypto('a1').outboxGroups()).isEmpty &&
      !world.crypto('a1').isDraining(gid);

  Future<List<String>> atBob() async {
    await world.crypto('b1').sync(gid);
    return (await world.texts('b1', gid)).reversed.toList();
  }

  test('with the flag off a message goes straight out, and is not stored '
      'first', () async {
    flag = false;
    final chats = chatsOf('a1', 'alice');
    final group = (await chats.open(gid)).group;
    expect(await chats.send(group, 'hello'), isFalse);
    expect(await atBob(), ['hello']);
    server.offline = true;
    await expectLater(
      chats.send(group, 'lost'),
      throwsA(isA<NetworkException>()),
    );
    expect(await world.crypto('a1').outboxGroups(), isEmpty);
    // Nor does the group open without the network, as before.
    await expectLater(chats.open(gid), throwsA(isA<NetworkException>()));
  });

  test('a photo always goes through the outbox, whatever the flag says, under '
      'the id it had on its way; twice is once', () async {
    flag = false;
    final chats = chatsOf('a1', 'alice');
    final media = pb.MessageMedia(
      objectId: 'g/$gid/abc123',
      mediaKey: Uint8List(32),
      mimeType: 'image/jpeg',
      sizeBytes: Int64(5028),
    );
    server.offline = true;
    for (var i = 0; i < 2; i++) {
      await chats.sendMedia(
        gid,
        'photo-1',
        imageAttachment(media),
        caption: 'look',
      );
    }
    await until(() async => !world.crypto('a1').isDraining(gid));
    final waiting = await world.crypto('a1').outbox(gid);
    expect(waiting.rows.single.localId, 'photo-1');
    server.offline = false;
    await chats.drainAll();
    await until(empty);
    expect(await atBob(), ['look']);
  });

  test('turned off with messages waiting: they go out, new ones go behind '
      'them, and then it is as if there were no outbox', () async {
    final chats = chatsOf('a1', 'alice');
    final group = (await chats.open(gid)).group;
    server.offline = true;
    expect(await chats.send(group, 'one'), isTrue);
    await until(() async => !world.crypto('a1').isDraining(gid));
    flag = false;
    expect(await chats.send(group, 'two'), isTrue);
    server.offline = false;
    await chats.drainAll();
    await until(empty);
    expect(await atBob(), ['one', 'two']);
    expect(await chats.send(group, 'three'), isFalse);
    expect(await atBob(), ['one', 'two', 'three']);
  });

  test('an app started offline shows the group, what it can read and what '
      'waits; the message goes out once when the network is back', () async {
    var chats = chatsOf('a1', 'alice');
    final group = (await chats.open(gid)).group;
    await chats.send(group, 'before');
    await until(empty);
    server.offline = true;
    await chats.send(group, 'on the plane');
    await until(() async => !world.crypto('a1').isDraining(gid));
    chats.clearSession();

    await world.reopenVault('a1');
    chats = chatsOf('a1', 'alice');
    final inbox = GroupListCubit(chats);
    await inbox.load();
    expect(inbox.state.groups.single.name, 'Trip');
    expect(inbox.state.error, isNotNull);
    await inbox.close();
    final thread = (await chats.openStored(gid))!;
    expect(thread.group.name, 'Trip');
    expect(thread.items.map((i) => (i.text, i.mine)), [('before', true)]);
    final waiting = thread.queue.messages.single;
    expect(waiting.text, 'on the plane');
    expect(waiting.progress, isNot(SendProgress.notSent));
    expect(thread.retryAfter, isNotNull);

    server.offline = false;
    await chats.drainAll();
    await until(empty);
    expect(await atBob(), ['before', 'on the plane']);
    final now = await chats.open(gid);
    expect(now.items.map((i) => i.text), ['before', 'on the plane']);
    expect(now.queue.messages, isEmpty);
    chats.clearSession();
  });

  test('an edit and a reaction show at once, on the message they are '
      'for', () async {
    final chats = chatsOf('a1', 'alice');
    final group = (await chats.open(gid)).group;
    await chats.send(group, 'helo');
    await until(empty);
    final id = server.groups[gid]!.messages.single.id;
    server.offline = true;
    // Its time is the fake server's: the clock says it was just sent.
    world.clock = DateTime.fromMillisecondsSinceEpoch(1000000 * 1000);
    await chats.edit(group, id, 'hello');
    await chats.react(group, id, '👍');
    final queue = await chats.queue(gid);
    expect(queue.edits, {id: 'hello'});
    expect(queue.reactions, {id: '👍'});
    server.offline = false;
    final thread = (await chats.open(gid));
    final shown = thread.withQueue(queue).shown.single;
    expect((shown.text, shown.edited), ('hello', true));
    expect(shown.reactions.single.mine, isTrue);
    await chats.drain(gid);
    await until(empty);
    chats.clearSession();
  });

  test('a refused message says so; it can be sent again or deleted', () async {
    final chats = chatsOf('a1', 'alice');
    final group = (await chats.open(gid)).group;
    server.refuseSends.add(const RateLimitedException('slow down'));
    await chats.send(group, 'one');
    await until(() async => !world.crypto('a1').isDraining(gid));
    await chats.send(group, 'two');
    await until(() async => !world.crypto('a1').isDraining(gid));
    final queue = await chats.queue(gid);
    expect(queue.messages.map((m) => (m.text, m.progress, m.problem)), [
      ('one', SendProgress.notSent, SendProblem.retryable),
      ('two', SendProgress.waiting, SendProblem.none),
    ]);
    expect(
      await chats.discardQueued(gid, queue.messages.first.localId),
      UnsentDiscard.discarded,
    );
    await until(empty);
    expect(await atBob(), ['two']);
  });

  test('a group that keeps moving on is tried a few times, then '
      'later', () async {
    final crypto = world.crypto('a1');
    await crypto.sync(gid);
    server.refuseSends.addAll(
      List.filled(
        50,
        const StaleEpochException('moved', generation: 1, epoch: 9),
      ),
    );
    await crypto.queueText(gid, 'l1', 'hello');
    final done = await crypto.drain(gid);
    expect((done.sent, done.retryAfter), (0, kGroupOutboxRetry));
    expect(server.sends, hasLength(kGroupStaleRetries));
    expect(
      {for (final s in server.sends) s.idempotencyKey},
      hasLength(kGroupStaleRetries),
      reason: 'other bytes, other key',
    );
    server.refuseSends.clear();
    await crypto.drain(gid);
    expect(await atBob(), ['hello']);
  });

  test('a group this user left is not offered offline', () async {
    final chats = chatsOf('a1', 'alice');
    await chats.open(gid);
    expect(await chats.storedGroups(), hasLength(1));
    server.groups[gid]!
      ..members.remove('alice')
      ..devices.remove('alice');
    await world.crypto('a1').sync(gid);
    expect(await chats.storedGroups(), isEmpty);
  });

  test('signed out: a drain stops where it is', () async {
    final chats = chatsOf('a1', 'alice');
    final group = (await chats.open(gid)).group;
    server.onSent = () async => chats.clearSession();
    await chats.send(group, 'one');
    await until(() async => server.sends.isNotEmpty);
    await pumpEventQueue(times: 100);
    expect(server.sends, hasLength(1));
    // The next launch of the same account finishes it.
    world.restart('a1');
    await chatsOf('a1', 'alice').drainAll();
    expect(server.groups[gid]!.messages, hasLength(1));
    expect(await atBob(), ['one']);
  });

  group('an open thread', () {
    test('shows a message at once, then as sent, without it ever leaving the '
        'thread', () async {
      final chats = chatsOf('a1', 'alice');
      final cubit = GroupThreadCubit(chats, gid);
      await cubit.load();
      final seen = <List<String>>[];
      final sub = cubit.stream.listen((s) {
        final t = s.thread!;
        seen.add([
          for (final i in t.items) i.text,
          for (final m in t.queue.messages) '(${m.text})',
        ]);
      });
      expect(await cubit.send('hello'), isTrue);
      await until(empty);
      await until(() async => cubit.state.thread!.items.isNotEmpty);
      await cubit.refresh();
      expect(seen, contains(equals(['(hello)'])));
      final from = seen.indexWhere((s) => s.isNotEmpty);
      for (final s in seen.skip(from)) {
        expect(s, hasLength(1), reason: '$seen');
      }
      expect(cubit.state.thread!.items.single.text, 'hello');
      await sub.cancel();
      await cubit.close();
    });

    test('keeps the draft of its field', () async {
      final outbox = MessageOutbox();
      final chats = chatsOf('a1', 'alice');
      final cubit = GroupThreadCubit(chats, gid, drafts: outbox.lease());
      cubit.saveDraft('half a mess');
      await cubit.close();
      final again = GroupThreadCubit(chats, gid, drafts: outbox.lease());
      expect(again.draft, 'half a mess');
      await again.close();
    });
  });

  group('pins (messages plan P2.5)', () {
    test('one pins, all see it; whoever unpins later wins', () async {
      final alice = chatsOf('a1', 'alice');
      final bob = chatsOf('b1', 'bob');
      final id = (await world.crypto('a1').sendText(gid, 'at eight')).id;
      await atBob();
      final g = await bob.getGroup(gid);
      await bob.pin(g, id, pinned: true);
      expect((await bob.queue(gid)).messages, isEmpty, reason: 'no message');
      await until(() async => (await bob.pinned(g)).isNotEmpty);
      await world.crypto('a1').sync(gid);
      final seen = await alice.pinned(g);
      expect([for (final p in seen) (p.messageId, p.line)], [(id, 'at eight')]);
      expect(await atBob(), ['at eight'], reason: 'no line of the thread');

      await alice.pin(g, id, pinned: false);
      await until(() async => (await alice.pinned(g)).isEmpty);
      await world.crypto('b1').sync(gid);
      expect(await bob.pinned(g), isEmpty);
    });

    test("in a group whose info only admins change, others' pins do not "
        'count', () async {
      final alice = chatsOf('a1', 'alice');
      final bob = chatsOf('b1', 'bob');
      final id = (await world.crypto('a1').sendText(gid, 'at eight')).id;
      await atBob();
      final open = await bob.getGroup(gid);
      await bob.pin(open, id, pinned: true);
      await until(() async => (await bob.pinned(open)).isNotEmpty);
      await world.crypto('a1').sync(gid);
      final mine = (await alice.getGroup(gid)).deepCopy()
        ..infoAdminsOnly = true;
      final his = (await bob.getGroup(gid)).deepCopy()..infoAdminsOnly = true;
      expect(await alice.pinned(mine), isEmpty);
      expect(await bob.pinned(his), isEmpty);
      expect((GroupChats.mayPin(mine), GroupChats.mayPin(his)), (true, false));

      await alice.pin(mine, id, pinned: true);
      await until(() async => (await alice.pinned(mine)).isNotEmpty);
      await world.crypto('b1').sync(gid);
      expect((await bob.pinned(his)).single.messageId, id);
    });

    test(
      'nothing a blocked person wrote is shown, whoever pinned it',
      () async {
        final alice = chatsOf('a1', 'alice');
        final his = (await world.crypto('b1').sendText(gid, 'from bob')).id;
        final mine = (await world.crypto('a1').sendText(gid, 'from me')).id;
        await world.crypto('a1').sync(gid);
        final g = await alice.getGroup(gid);
        await alice.pin(g, his, pinned: true);
        await alice.pin(g, mine, pinned: true);
        await until(() async => (await alice.pinned(g)).length == 2);
        blocked = {'bob'};
        expect((await alice.pinned(g)).single.messageId, mine);
      },
    );

    test('a pinned message deleted for me is not shown to me', () async {
      final alice = chatsOf('a1', 'alice');
      final id = (await world.crypto('a1').sendText(gid, 'at eight')).id;
      final g = await alice.getGroup(gid);
      await alice.pin(g, id, pinned: true);
      await until(() async => (await alice.pinned(g)).isNotEmpty);
      await alice.deleteForMe(g, id);
      expect(await alice.pinned(g), isEmpty);
    });
  });

  test(
    'a forwarded text goes through the outbox and says it was forwarded',
    () async {
      flag = false;
      final chats = chatsOf('a1', 'alice');
      server.offline = true;
      await chats.forwardText(gid, 'news');
      expect((await chats.queue(gid)).messages.single.forwarded, isTrue);
      server.offline = false;
      unawaited(chats.drain(gid));
      await until(empty);
      await world.crypto('b1').sync(gid);
      final thread = await chatsOf('b1', 'bob').open(gid);
      final item = thread.items.lastWhere((i) => i.text == 'news');
      expect(item.forwarded, isTrue);
    },
  );
}
