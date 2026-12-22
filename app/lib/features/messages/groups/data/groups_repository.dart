import '../../../../core/feature_flags/service_feature_gate.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/keys/v1/keys.pb.dart' as kpb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../keys/data/keys_repository.dart';
import '../../data/messaging_repository.dart' show kMlsRpcTimeout;
import '../domain/group_crypto_ports.dart';

/// The group RPCs of `MessagingService`, through the `groups` flag's gate
/// ([ServiceFeatureGate]: no call while the flag is off, FEATURE_DISABLED
/// remembered). Every call waits at most [kMlsRpcTimeout]; a timeout is a
/// [NetworkException] and the outcome is unknown (replay with the same key).
/// Nothing here logs message text, names or ids.
class GroupsRepository implements GroupApi {
  GroupsRepository({
    required ApiClient apiClient,
    required ServiceFeatureGate gate,
  }) : _api = apiClient,
       _gate = gate;

  final ApiClient _api;
  final ServiceFeatureGate _gate;

  Future<T> _call<T>(Future<T> Function() call) => _gate.run(
    () => call().timeout(
      kMlsRpcTimeout,
      onTimeout: () => throw const NetworkException('timed out'),
    ),
  );

  // Reads ------------------------------------------------------------------

  Future<pb.ListGroupsResponse> listGroups({
    String pageToken = '',
    int pageSize = 30,
    bool archivedOnly = false,
  }) => _call(
    () => _api.messaging.listGroups(
      pb.ListGroupsRequest(
        pageToken: pageToken,
        pageSize: pageSize,
        archivedOnly: archivedOnly,
      ),
    ),
  );

  Future<pb.ChatSettings> updateChatSettings(
    pb.UpdateChatSettingsRequest request,
  ) => _call(
    () async => (await _api.messaging.updateChatSettings(request)).settings,
  );

  @override
  Future<pb.Group> getGroup(String groupId) => _call(
    () async =>
        (await _api.messaging.getGroup(pb.GetGroupRequest(groupId: groupId)))
            .group,
  );

  @override
  Future<pb.ListGroupMessagesResponse> listMessages(
    pb.ListGroupMessagesRequest request,
  ) => _call(() => _api.messaging.listGroupMessages(request));

  @override
  Future<pb.ListGroupCommitsResponse> listCommits(
    pb.ListGroupCommitsRequest request,
  ) => _call(() => _api.messaging.listGroupCommits(request));

  @override
  Future<pb.ListGroupWelcomesResponse> listWelcomes(String deviceId) => _call(
    () => _api.messaging.listGroupWelcomes(
      pb.ListGroupWelcomesRequest(deviceId: deviceId),
    ),
  );

  // Writes -----------------------------------------------------------------

  @override
  Future<pb.Group> createGroup(pb.CreateGroupRequest request) =>
      _call(() async => (await _api.messaging.createGroup(request)).group);

  Future<pb.Group> renameGroup({
    required String idempotencyKey,
    required String groupId,
    required String name,
  }) => _call(
    () async => (await _api.messaging.renameGroup(
      pb.RenameGroupRequest(
        idempotencyKey: idempotencyKey,
        groupId: groupId,
        name: name,
      ),
    )).group,
  );

  Future<pb.Group> updateSettings(pb.UpdateGroupSettingsRequest request) =>
      _call(
        () async => (await _api.messaging.updateGroupSettings(request)).group,
      );

  @override
  Future<pb.Group> addMembers(pb.AddGroupMembersRequest request) =>
      _call(() async => (await _api.messaging.addGroupMembers(request)).group);

  @override
  Future<pb.Group> removeMember(pb.RemoveGroupMemberRequest request) => _call(
    () async => (await _api.messaging.removeGroupMember(request)).group,
  );

  Future<pb.Group> setAdmin({
    required String idempotencyKey,
    required String groupId,
    required String userId,
    required bool admin,
  }) => _call(
    () async => (await _api.messaging.setGroupAdmin(
      pb.SetGroupAdminRequest(
        idempotencyKey: idempotencyKey,
        groupId: groupId,
        userId: userId,
        admin: admin,
      ),
    )).group,
  );

  @override
  Future<pb.GroupMessage> send(pb.SendGroupMessageRequest request) => _call(
    () async => (await _api.messaging.sendGroupMessage(request)).message,
  );

  /// A plaintext group's message.
  Future<pb.GroupMessage> sendPlain({
    required String idempotencyKey,
    required String groupId,
    required String text,
  }) => send(
    pb.SendGroupMessageRequest(
      idempotencyKey: idempotencyKey,
      groupId: groupId,
      text: text,
    ),
  );

  Future<void> markRead(String groupId) => _call(
    () =>
        _api.messaging.markGroupRead(pb.MarkGroupReadRequest(groupId: groupId)),
  );

  /// A plaintext group's edit (an encrypted group edits through an
  /// encrypted control message).
  Future<pb.GroupMessage> editPlain({
    required String idempotencyKey,
    required String groupId,
    required String messageId,
    required String text,
  }) => _call(
    () async => (await _api.messaging.editGroupMessage(
      pb.EditGroupMessageRequest(
        idempotencyKey: idempotencyKey,
        groupId: groupId,
        messageId: messageId,
        text: text,
      ),
    )).message,
  );

  /// Unsend: the server deletes the text (or ciphertext) for everyone.
  Future<pb.GroupMessage> unsend({
    required String idempotencyKey,
    required String groupId,
    required String messageId,
  }) => _call(
    () async => (await _api.messaging.unsendGroupMessage(
      pb.UnsendGroupMessageRequest(
        idempotencyKey: idempotencyKey,
        groupId: groupId,
        messageId: messageId,
      ),
    )).message,
  );

  @override
  Future<pb.CommitGroupResponse> commit(pb.CommitGroupRequest request) =>
      _call(() => _api.messaging.commitGroup(request));

  @override
  Future<void> ackWelcomes(pb.AckGroupWelcomesRequest request) =>
      _call(() => _api.messaging.ackGroupWelcomes(request));

  @override
  Future<pb.Group> rejoin(pb.RejoinGroupRequest request) =>
      _call(() async => (await _api.messaging.rejoinGroup(request)).group);

  /// Behind its own flag too: a FEATURE_DISABLED here is about the reset, so it
  /// must not turn the group chats off ([ServiceFeatureGate.runUnrecorded]).
  @override
  Future<pb.Group> resetEncryption(pb.ResetGroupEncryptionRequest request) =>
      _gate.runUnrecorded(
        () async =>
            (await _api.messaging
                    .resetGroupEncryption(request)
                    .timeout(
                      kMlsRpcTimeout,
                      onTimeout: () =>
                          throw const NetworkException('timed out'),
                    ))
                .group,
      );
}

/// [GroupKeyClaims] over [KeysRepository].
class KeysGroupClaims implements GroupKeyClaims {
  const KeysGroupClaims(this._keys);

  final KeysRepository _keys;

  @override
  Future<kpb.ClaimKeyPackagesResponse> claim({
    required String userId,
    String excludeDeviceId = '',
    required String idempotencyKey,
    String groupId = '',
  }) => _keys.claimForGroup(
    userId: userId,
    excludeDeviceId: excludeDeviceId,
    idempotencyKey: idempotencyKey,
    groupId: groupId,
  );

  @override
  Future<kpb.GetKeyDevicesResponse> devices({
    required List<String> userIds,
    String groupId = '',
  }) => groupId.isEmpty
      ? _keys.getDevices(userIds)
      : _keys.getDevicesForGroup(userIds, groupId: groupId);
}
