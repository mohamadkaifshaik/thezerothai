import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_group_reads.dart';
import 'group_world.dart';

// What a reply in a group shows of a message no loaded page holds (messages
// plan P1.1b): this device's own copy, never of someone the user blocked.

void main() {
  late FakeGroupServer server;
  late GroupWorld world;
  late String gid;
  late GroupChats chats;
  late Set<String> notBlocked;
  late List<(Set<String>, bool)> asked;
  Object? failure;

  setUp(() async {
    server = FakeGroupServer();
    world = GroupWorld(server, vault: true);
    await world.addDevice('alice', 'a1');
    await world.addDevice('bob', 'b1');
    gid =
        (await world.crypto('a1').createGroup(name: 'Trip', memberIds: ['bob']))
            .id;
    await world.crypto('b1').sync(gid);
    notBlocked = {'bob'};
    asked = [];
    failure = null;
    chats = GroupChats(
      repository: FakeGroupReads(server, 'alice'),
      crypto: world.crypto('a1'),
      canEncrypt: () => true,
      encryptionRequired: () => true,
      newKey: () async => 'unused',
      notBlocked: (ids, {required ask}) async {
        asked.add((ids, ask));
        if (failure case final f?) throw f;
        return ids.intersection(notBlocked);
      },
    );
  });
  tearDown(() => world.close());

  Future<String> say(String device, String text, {String replyTo = ''}) async {
    await world.crypto(device).sendText(gid, text, replyTo: replyTo);
    return server.groups[gid]!.messages.last.id;
  }

  /// [from]'s question, then a full page and more, then [replies] to it.
  Future<String> question({String from = 'b1', int replies = 1}) async {
    final id = await say(from, 'the question');
    for (var i = 0; i < 52; i++) {
      await say('b1', 'message $i');
    }
    for (var i = 0; i < replies; i++) {
      await say('b1', 'answer $i', replyTo: id);
    }
    await world.crypto('a1').sync(gid);
    return id;
  }

  test('its text and author; many replies to one message open it once, and '
      'polls do not open it again', () async {
    final id = await question(replies: 20);
    final cubit = GroupThreadCubit(chats, gid);
    final before = world.ciphers['a1']!.messagesOpened;
    await cubit.load();
    final original = cubit.state.thread!.originals[id]!;
    expect(original.text, 'the question');
    expect(original.message.senderId, 'bob');
    // The page, as it was drawn from storage and then read, and one more.
    expect(
      world.ciphers['a1']!.messagesOpened - before,
      cubit.state.thread!.items.length + 1,
    );

    final opened = world.ciphers['a1']!.messagesOpened;
    await say('b1', 'one more', replyTo: id);
    await cubit.refresh();
    expect(cubit.state.thread!.originals[id]!.text, 'the question');
    expect(world.ciphers['a1']!.messagesOpened - opened, 1);
    await cubit.close();
  });

  test('someone blocked, or not known to be not: as if this device had '
      'nothing', () async {
    final id = await question();
    notBlocked = {};
    expect((await chats.open(gid)).originals, isEmpty);
    failure = StateError('offline');
    final thread = await chats.open(gid);
    expect(thread.originals, isEmpty);
    expect(thread.items, isNotEmpty);
    expect(asked.map((a) => a.$1), everyElement({'bob'}));

    final unwired = GroupChats(
      repository: FakeGroupReads(server, 'alice'),
      crypto: world.crypto('a1'),
      canEncrypt: () => true,
      encryptionRequired: () => true,
      newKey: () async => 'unused',
    );
    expect((await unwired.open(gid)).originals.containsKey(id), isFalse);
  });

  test("one's own message needs no asking", () async {
    final id = await question(from: 'a1');
    final original = (await chats.open(gid)).originals[id]!;
    expect((original.text, original.mine), ('the question', true));
    expect(asked, isEmpty);
  });

  test('from storage alone nobody is asked over the network', () async {
    final id = await question();
    await chats.open(gid);
    asked.clear();
    final stored = (await chats.openStored(gid))!;
    expect(asked.single.$1, {'bob'});
    expect(asked.single.$2, isFalse);
    expect(stored.originals[id]!.text, 'the question');
  });

  test('deleted for everyone: gone, also when it happened while the thread was '
      'open', () async {
    final id = await question();
    final cubit = GroupThreadCubit(chats, gid);
    await cubit.load();
    server.unsend(gid, id);
    await cubit.refresh();
    final now = cubit.state.thread!;
    final shown =
        now.items.where((i) => i.id == id).firstOrNull ?? now.originals[id];
    expect(shown?.kind, isNot(GroupItemKind.text));
    await cubit.close();

    // The fake lists by change; the server by time: it is far up.
    server.groups[gid]!.messages.firstWhere((m) => m.id == id).changedAt = 0;
    final again = await chats.open(gid);
    expect(again.originals.containsKey(id), isTrue);
    expect(again.originals[id], isNull);
  });

  test('an author who left: their device belongs to nobody, so nothing is '
      'quoted', () async {
    await world.addDevice('carol', 'c1');
    await world.crypto('a1').addMembers(gid, ['carol']);
    await world.crypto('b1').sync(gid);
    await world.crypto('c1').sync(gid);
    notBlocked = {'bob', 'carol'};
    final id = await say('c1', 'the question');
    await world.crypto('a1').sync(gid);
    await world.crypto('b1').sync(gid);
    for (var i = 0; i < 52; i++) {
      await say('b1', 'message $i');
    }
    await say('b1', 'answer', replyTo: id);
    await world.crypto('a1').sync(gid);
    expect((await chats.open(gid)).originals[id]!.message.senderId, 'carol');

    await world.crypto('a1').removeMember(gid, 'carol');
    await world.crypto('a1').sync(gid);
    expect((await chats.open(gid)).originals.containsKey(id), isFalse);
  });

  test('older pages bring the originals of their own replies, and then the '
      'original itself', () async {
    final id = await say('b1', 'the question');
    for (var i = 0; i < 55; i++) {
      await say('b1', 'message $i');
    }
    await say('b1', 'answer', replyTo: id);
    for (var i = 0; i < 52; i++) {
      await say('b1', 'later $i');
    }
    await world.crypto('a1').sync(gid);
    final cubit = GroupThreadCubit(chats, gid);
    await cubit.load();
    expect(cubit.state.thread!.originals, isEmpty);
    await cubit.loadOlder();
    expect(cubit.state.thread!.originals[id]!.text, 'the question');
    await cubit.loadOlder();
    expect(cubit.state.thread!.items.map((i) => i.id), contains(id));
    await cubit.close();
  });
}
