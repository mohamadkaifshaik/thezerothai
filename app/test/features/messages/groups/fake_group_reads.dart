import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/messages/groups/data/groups_repository.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;

import 'group_world.dart';

/// The group reads of one member, a page at a time as the server answers.
class FakeGroupReads implements GroupsRepository {
  FakeGroupReads(this.server, this.uid);

  final FakeGroupServer server;
  final String uid;

  @override
  Future<pb.ListGroupMessagesResponse> listMessages(
    pb.ListGroupMessagesRequest request,
  ) async {
    await server.arrive();
    final all = server.list(uid, request);
    if (request.sinceToken.isNotEmpty) return all;
    final from = request.pageToken.isEmpty ? 0 : int.parse(request.pageToken);
    final to = (from + 50).clamp(0, all.messages.length);
    return pb.ListGroupMessagesResponse(
      messages: all.messages.sublist(from, to),
      sinceToken: all.sinceToken,
      nextPageToken: to < all.messages.length ? '$to' : '',
      group: server.groupFor(request.groupId, uid),
    );
  }

  @override
  Future<pb.Group> getGroup(String groupId) async {
    await server.arrive();
    return server.groupFor(groupId, uid);
  }

  int reads = 0;

  @override
  Future<void> markRead(String groupId) async => reads++;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw const NetworkException('not in this fake');
}
