import 'package:dzeroth/features/messages/domain/e2ee/search/message_index.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

import 'fake_group_reads.dart';
import 'group_world.dart';

// The server leaves the messages of someone the user blocked out of a group.
// This device still keeps those it received before: neither the search nor the
// thread drawn from storage may bring them back.

/// The group reads of one member, without the people they blocked.
class _Reads extends FakeGroupReads {
  _Reads(super.server, super.uid, this.blocked);

  final Set<String> blocked;

  @override
  Future<pb.ListGroupMessagesResponse> listMessages(
    pb.ListGroupMessagesRequest request,
  ) async {
    final page = await super.listMessages(request);
    return page..messages.removeWhere((m) => blocked.contains(m.senderId));
  }
}

void main() {
  late FakeGroupServer server;
  late GroupWorld world;
  late String gid;
  late GroupChats chats;

  /// Whom alice blocked, and what this session knows of it.
  late Set<String> blocked;
  late Set<String> known;
  late List<(Set<String>, bool)> asked;
  Object? failure;

  setUp(() async {
    server = FakeGroupServer();
    world = GroupWorld(server, vault: true);
    await world.addDevice('alice', 'a1');
    await world.addDevice('bob', 'b1');
    await world.addDevice('carol', 'c1');
    gid =
        (await world
                .crypto('a1')
                .createGroup(name: 'Trip', memberIds: ['bob', 'carol']))
            .id;
    await world.crypto('b1').sync(gid);
    await world.crypto('c1').sync(gid);
    blocked = {};
    known = {};
    asked = [];
    failure = null;
    chats = GroupChats(
      repository: _Reads(server, 'alice', blocked),
      crypto: world.crypto('a1'),
      canEncrypt: () => true,
      encryptionRequired: () => true,
      newKey: () async => 'unused',
      index: MessageIndex(world.session('a1')),
      blockedAmong: (ids, {required ask}) async {
        asked.add((ids, ask));
        if (failure case final f?) throw f;
        if (ask) known = {...blocked};
        return ids.intersection(known);
      },
    );
    for (final (device, text) in [
      ('a1', 'lunch, says alice'),
      ('b1', 'lunch, says bob'),
      ('c1', 'lunch, says carol'),
    ]) {
      await world.crypto(device).sendText(gid, text);
      await world.crypto('a1').sync(gid);
    }
    await chats.open(gid);
    asked.clear();
  });
  tearDown(() => world.close());

  Future<List<String>> found(String query) async => [
    for (final h in await chats.search(query)) h.text,
  ];
  Future<List<String>> stored() async => [
    for (final i in (await chats.openStored(gid))!.items) i.text,
  ];

  test('the search leaves out someone the user blocked', () async {
    expect(await found('lunch'), hasLength(3));
    blocked.add('bob');
    expect(await found('lunch'), ['lunch, says carol', 'lunch, says alice']);
    blocked.clear();
    expect(await found('lunch'), hasLength(3), reason: 'unblocked');
  });

  test(
    'who is asked about says nothing of what was searched or found',
    () async {
      await found('bob');
      await found('nothing at all');
      for (final (ids, ask) in asked) {
        expect(ids, {'alice', 'bob', 'carol'});
        expect(ask, isTrue);
      }
      expect(asked, hasLength(2));
    },
  );

  test('the search still answers when nothing is known', () async {
    failure = StateError('offline');
    expect(await found('lunch'), hasLength(3));
  });

  test('the stored thread leaves out someone blocked in this session, and '
      'asks nobody', () async {
    expect(await stored(), hasLength(3));
    known = {'bob'};
    asked.clear();
    expect(await stored(), ['lunch, says alice', 'lunch, says carol']);
    expect(asked.single.$2, isFalse);
  });

  test('nor does it bring back what the server left out of the stored page, '
      'on a launch that knows nothing yet', () async {
    blocked.add('bob');
    await chats.open(gid); // the page is kept without bob's message
    known = {};
    expect(await stored(), ['lunch, says alice', 'lunch, says carol']);
  });
}
