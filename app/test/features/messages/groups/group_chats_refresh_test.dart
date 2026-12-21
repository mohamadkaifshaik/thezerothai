import 'dart:async';

import 'package:dzeroth/features/messages/groups/data/groups_repository.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import 'fake_group_chats.dart';

/// Answers each `listMessages` with the next queued response; counts
/// `getGroup` reads.
class _Repo implements GroupsRepository {
  final List<pb.ListGroupMessagesResponse> pages = [];
  final List<pb.ListGroupMessagesRequest> requests = [];
  int groupReads = 0;
  pb.Group group = aGroup();

  @override
  Future<pb.ListGroupMessagesResponse> listMessages(
    pb.ListGroupMessagesRequest request,
  ) async {
    requests.add(request);
    return pages.removeAt(0);
  }

  @override
  Future<pb.Group> getGroup(String groupId) async {
    groupReads++;
    return group;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

pb.GroupMessage msg(
  String id,
  DateTime at, {
  String text = 'x',
  GroupEventKind event = GroupEventKind.GROUP_EVENT_KIND_TEXT,
  bool unsent = false,
}) => pb.GroupMessage(
  id: id,
  groupId: kGroupId,
  senderId: 'u-ada',
  text: text,
  event: event,
  unsent: unsent,
  createdAt: Timestamp.fromDateTime(at),
);

class _PushCrypto extends Fake implements GroupCrypto {
  bool committed = false;
  int syncs = 0;
  @override
  Future<List<String>> joinFromWelcomes() async => gate?.future ?? ['another'];
  Completer<List<String>>? gate;
  @override
  void clearSession() {}
  @override
  Future<bool> isJoined(String groupId) async => committed;
  @override
  Future<GroupSyncReport> sync(String groupId) async {
    syncs++;
    return const GroupSyncReport(joined: true);
  }
}

void main() {
  late _Repo repo;
  late GroupChats chats;
  final t = DateTime.now().toUtc().subtract(const Duration(days: 2));

  setUp(() {
    repo = _Repo();
    chats = GroupChats(
      repository: repo,
      crypto: null,
      canEncrypt: () => false,
      encryptionRequired: () => false,
      newKey: () async => 'k',
    );
  });

  test('a welcome finishing after session reset cannot sync', () async {
    final crypto = _PushCrypto()
      ..committed = true
      ..gate = Completer<List<String>>();
    final service = GroupChats(
      repository: repo,
      crypto: crypto,
      canEncrypt: () => true,
      encryptionRequired: () => true,
      newKey: () async => 'k',
    );
    final push = service.onPush(kGroupId);
    service.clearSession();
    crypto.gate!.complete([]);
    await push;
    expect(crypto.syncs, 0);
  });
  test('a push syncs only the committed target once', () async {
    final crypto = _PushCrypto();
    final service = GroupChats(
      repository: repo,
      crypto: crypto,
      canEncrypt: () => true,
      encryptionRequired: () => true,
      newKey: () async => 'k',
    );
    await service.onPush(kGroupId);
    expect(crypto.syncs, 0);
    crypto.committed = true;
    await service.onPush(kGroupId);
    expect(crypto.syncs, 1);
  });

  Future<GroupThread> opened() async {
    repo.pages.add(
      pb.ListGroupMessagesResponse(
        messages: [msg('m2', t.add(const Duration(minutes: 1))), msg('m1', t)],
        group: repo.group,
        sinceToken: 's1',
      ),
    );
    return chats.open(kGroupId);
  }

  // Edits and reactions travel as control messages: applied to their
  // target, never a row of their own (they showed as "Decrypting…").
  test('control messages are not feed rows', () async {
    repo.pages.add(
      pb.ListGroupMessagesResponse(
        messages: [
          msg('c1', t.add(const Duration(minutes: 2)))
            ..encrypted = true
            ..controlMessage = true,
          msg('m1', t),
        ],
        group: repo.group,
      ),
    );
    final thread = await chats.open(kGroupId);
    expect([for (final i in thread.items) i.id], ['m1']);
  });

  test('open keeps the since token; refresh reads only the delta', () async {
    final thread = await opened();
    expect(thread.sinceToken, 's1');
    repo.pages.add(
      pb.ListGroupMessagesResponse(
        messages: [
          msg('m1', t, unsent: true),
          msg('m3', t.add(const Duration(minutes: 2)), text: 'new'),
        ],
        sinceToken: 's2',
      ),
    );
    final next = await chats.refresh(thread);
    expect(repo.requests.last.sinceToken, 's1');
    expect(repo.requests.last.pageToken, isEmpty);
    expect(repo.groupReads, 0);
    expect([for (final i in next!.items) i.id], ['m1', 'm2', 'm3']);
    expect(next.items.first.kind, GroupItemKind.unsent);
    expect(next.items.last.text, 'new');
    expect(next.sinceToken, 's2');
  });

  test('a system line in the delta reads the member list again', () async {
    final thread = await opened();
    repo.pages.add(
      pb.ListGroupMessagesResponse(
        messages: [
          msg(
            'm3',
            t.add(const Duration(minutes: 2)),
            event: GroupEventKind.GROUP_EVENT_KIND_MEMBERS_ADDED,
          ),
        ],
        sinceToken: 's2',
      ),
    );
    repo.group = aGroup(name: 'Renamed');
    final next = await chats.refresh(thread);
    expect(repo.groupReads, 1);
    expect(next!.group.name, 'Renamed');
  });

  test('a full since page or no token asks for a reopen', () async {
    final thread = await opened();
    repo.pages.add(
      pb.ListGroupMessagesResponse(
        messages: [
          for (var i = 0; i < kGroupSincePage; i++)
            msg('n$i', t.add(Duration(minutes: i + 5))),
        ],
        sinceToken: 's2',
      ),
    );
    expect(await chats.refresh(thread), isNull);
    expect(
      await chats.refresh(GroupThread(group: thread.group, items: const [])),
      isNull,
    );
  });
}
