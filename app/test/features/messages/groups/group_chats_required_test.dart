import 'package:dzeroth/features/messages/groups/data/groups_repository.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_copy.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

/// Records the plaintext writes [GroupChats] makes; anything else is unused.
class _PlainRepo implements GroupsRepository {
  final List<String> calls = [];

  @override
  Future<pb.Group> createGroup(pb.CreateGroupRequest request) async {
    calls.add('create');
    return pb.Group(id: 'g1', name: request.name);
  }

  @override
  Future<pb.GroupMessage> sendPlain({
    required String idempotencyKey,
    required String groupId,
    required String text,
  }) async {
    calls.add('send');
    return pb.GroupMessage(id: 'm1', text: text);
  }

  @override
  Future<pb.GroupMessage> editPlain({
    required String idempotencyKey,
    required String groupId,
    required String messageId,
    required String text,
  }) async {
    calls.add('edit');
    return pb.GroupMessage(id: messageId, text: text);
  }

  @override
  Future<pb.Group> addMembers(pb.AddGroupMembersRequest request) async {
    calls.add('add');
    return pb.Group(id: request.groupId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  late _PlainRepo repo;
  late bool required;
  late bool canEncrypt;
  late GroupChats chats;
  final plainGroup = pb.Group(id: 'g1', name: 'Trip');

  setUp(() {
    repo = _PlainRepo();
    required = false;
    canEncrypt = false;
    chats = GroupChats(
      repository: repo,
      crypto: null,
      canEncrypt: () => canEncrypt,
      encryptionRequired: () => required,
      newKey: () async => 'key',
    );
  });

  Matcher refusedWith(GroupCryptoFailure f) => throwsA(
    isA<GroupCryptoException>().having((e) => e.failure, 'failure', f),
  );

  test('without e2ee_required plaintext groups work as before', () async {
    expect(chats.createBlocked, isFalse);
    await chats.create(name: 'Trip', memberIds: ['b']);
    await chats.send(plainGroup, 'hi');
    await chats.edit(plainGroup, 'm1', 'hey');
    await chats.addMembers(plainGroup, ['c']);
    expect(repo.calls, ['create', 'send', 'edit', 'add']);
  });

  test('with e2ee_required nothing plaintext is sent', () async {
    required = true;
    expect(chats.createBlocked, isTrue);
    await expectLater(
      chats.create(name: 'Trip', memberIds: ['b']),
      refusedWith(GroupCryptoFailure.unavailable),
    );
    await expectLater(
      chats.send(plainGroup, 'hi'),
      refusedWith(GroupCryptoFailure.encryptionRequired),
    );
    await expectLater(
      chats.edit(plainGroup, 'm1', 'hey'),
      refusedWith(GroupCryptoFailure.encryptionRequired),
    );
    await expectLater(
      chats.addMembers(plainGroup, ['c']),
      refusedWith(GroupCryptoFailure.encryptionRequired),
    );
    expect(repo.calls, isEmpty);
  });

  test('the refusal reads the policy at each call', () async {
    await chats.send(plainGroup, 'one');
    required = true;
    await expectLater(chats.send(plainGroup, 'two'), throwsA(anything));
    required = false;
    await chats.send(plainGroup, 'three');
    expect(repo.calls, ['send', 'send']);
  });

  test('the refusal has its own copy', () {
    expect(
      groupErrorMessage(
        const GroupCryptoException(GroupCryptoFailure.encryptionRequired),
      ),
      kGroupPlainRefused,
    );
  });
}
