import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart'
    show UnsentDiscard;
import 'package:dzeroth/features/messages/domain/message_disclosure.dart';
import 'package:dzeroth/features/messages/domain/chat_settings.dart';
import 'package:dzeroth/features/messages/domain/message_pins.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:fixnum/fixnum.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

const kOwnId = 'uid-1';
final kGroupId = 'ab12' * 8;

pb.GroupMember member(String uid, {bool admin = false, String? name}) =>
    pb.GroupMember(
      user: common.AuthorSnapshot(
        userId: uid,
        handle: uid,
        displayName: name ?? 'User $uid',
      ),
      admin: admin,
    );

pb.Group aGroup({
  String? id,
  String name = 'Trip',
  bool encrypted = false,
  bool admin = true,
  int unread = 0,
  String snippet = '',
  DateTime? lastAt,
}) => pb.Group(
  id: id ?? kGroupId,
  name: name,
  members: [
    member(kOwnId, admin: admin, name: 'Me'),
    member('u-ada', name: 'Ada'),
    member('u-sam', name: 'Sam'),
  ],
  memberCount: 3,
  callerIsAdmin: admin,
  unreadCount: Int64(unread),
  encryption: encrypted
      ? GroupEncryption.GROUP_ENCRYPTION_MLS
      : GroupEncryption.GROUP_ENCRYPTION_NONE,
  lastSnippet: snippet,
  lastSenderId: snippet.isEmpty ? '' : 'u-ada',
  lastEvent: GroupEventKind.GROUP_EVENT_KIND_TEXT,
  lastMessageAt: lastAt == null ? null : Timestamp.fromDateTime(lastAt),
  // A group always has a creation time: its row's time without messages.
  createdAt: Timestamp.fromDateTime(
    DateTime.now().toUtc().subtract(const Duration(days: 30)),
  ),
);

GroupThreadItem textItem(
  String id,
  String text, {
  String from = 'u-ada',
  DateTime? at,
}) => GroupThreadItem(
  message: pb.GroupMessage(
    id: id,
    groupId: kGroupId,
    senderId: from,
    fromSelf: from == kOwnId,
    text: text,
    createdAt: Timestamp.fromDateTime(at ?? DateTime.now()),
    event: GroupEventKind.GROUP_EVENT_KIND_TEXT,
  ),
  kind: GroupItemKind.text,
  text: text,
);

/// An in-memory [GroupChats] for screen tests: records each call.
class FakeGroupChats implements GroupChats {
  FakeGroupChats({this.encrypts = false, this.blocksCreate = false});

  bool encrypts;
  bool blocksCreate;
  final List<pb.Group> groups = [];
  GroupThread? thread;
  Object? failNext;
  final List<String> calls = [];

  /// Page size of [listGroups] (0: one page). The token is the next index.
  int pageSize = 0;

  /// Group id => this device's newest message ([localPreview]).
  final Map<String, GroupLocalPreview> locals = {};

  /// User id => a name this session saw ([knownName]).
  final Map<String, String> names = {};

  @override
  void clearSession() {
    calls.add('clearSession');
    names.clear();
  }

  Future<T> _do<T>(String call, T Function() answer) async {
    calls.add(call);
    final fail = failNext;
    if (fail != null) {
      failNext = null;
      throw fail;
    }
    return answer();
  }

  @override
  bool get createsEncrypted => encrypts;

  @override
  bool get createBlocked => blocksCreate;

  @override
  Stream<(String, pb.ChatSettings)> get settingsChanged => _settings.stream;
  final _settings = StreamController<(String, pb.ChatSettings)>.broadcast();

  @override
  Future<pb.ChatSettings> updateChatSettings(
    pb.Group group,
    ChatSettingsChange change,
  ) async {
    final before = group.settings;
    final after = change.applied(before);
    _settings.add((group.id, after));
    try {
      return await _do('settings ${group.id[0]}', () {
        final index = groups.indexWhere((g) => g.id == group.id);
        if (index >= 0) {
          groups[index] = groups[index].deepCopy()..settings = after;
        }
        return after;
      });
    } on Object {
      _settings.add((group.id, before));
      rethrow;
    }
  }

  @override
  Future<pb.ListGroupsResponse> listGroups({
    String pageToken = '',
    bool archivedOnly = false,
  }) => _do(pageToken.isEmpty ? 'list' : 'list $pageToken', () {
    if (archivedOnly) {
      return pb.ListGroupsResponse(
        groups: groups.where((g) => g.settings.archived),
      );
    }
    if (pageSize <= 0) return pb.ListGroupsResponse(groups: groups);
    final from = pageToken.isEmpty ? 0 : int.parse(pageToken);
    final to = (from + pageSize).clamp(0, groups.length);
    return pb.ListGroupsResponse(
      groups: groups.sublist(from, to),
      nextPageToken: to < groups.length ? '$to' : '',
    );
  });

  @override
  Future<void> sendMedia(
    String groupId,
    String localId,
    pb.MessageAttachment attachment, {
    bool forwarded = false,
    String caption = '',
    String replyTo = '',
  }) => _do('sendMedia $localId $caption', () {});

  /// What a search answers, by query.
  Map<String, List<GroupSearchHit>> found = {};

  @override
  Future<List<GroupSearchHit>> search(
    String query, {
    String? groupId,
    int limit = 100,
  }) async {
    calls.add('search $query $groupId');
    return [
      for (final h in found[query] ?? const <GroupSearchHit>[])
        if (groupId == null || h.group.id == groupId) h,
    ];
  }

  /// Group messages deleted for this person only.
  final Set<String> hidden = {};

  @override
  Future<Set<String>> hiddenMessages(String groupId) async => {...hidden};

  @override
  Future<void> deleteForMe(pb.Group group, String messageId) =>
      _do('deleteForMe $messageId', () => hidden.add(messageId));

  /// What [openStored] answers.
  GroupThread? storedThread;

  @override
  Future<GroupThread?> openStored(String groupId) async => storedThread;

  /// What [storedGroups] answers.
  List<pb.Group> stored = const [];

  @override
  Future<List<pb.Group>> storedGroups() async => stored;

  @override
  String? knownName(String userId) => names[userId];

  @override
  Future<GroupLocalPreview?> localPreview(String groupId) async =>
      locals[groupId];

  @override
  Future<pb.Group> getGroup(String groupId) =>
      _do('get $groupId', () => thread!.group);

  @override
  Future<GroupThread> open(String groupId, {GroupThread? after}) =>
      _do('open $groupId', () => thread!);

  /// What [refresh] answers next (null: reopen).
  GroupThread? refreshed;

  @override
  Future<GroupThread?> refresh(GroupThread current) =>
      _do('refresh', () => refreshed);

  /// Token => the older page [older] answers.
  final Map<String, GroupPage> olderPages = {};

  @override
  Future<GroupPage> older(
    pb.Group group,
    String pageToken, {
    GroupThreadSource? source,
  }) => _do('older $pageToken', () => olderPages[pageToken]!);

  /// What a send, an edit, a reaction and a timer change answer: whether they
  /// were only stored to go out.
  bool queues = false;

  /// What [queue] answers; [outbox] tells a thread to read it.
  GroupQueue waiting = const GroupQueue();
  final StreamController<GroupOutboxEvent> outbox =
      StreamController.broadcast();

  @override
  Stream<GroupOutboxEvent> get outboxEvents => outbox.stream;

  @override
  Future<GroupQueue> queue(String groupId) async => waiting;

  @override
  Future<GroupThreadItem?> itemOf(pb.GroupMessage sent) async =>
      GroupThreadItem(message: sent, kind: GroupItemKind.text, text: sent.text);

  @override
  Future<void> retryQueued(String groupId, String localId) =>
      _do('retry $localId', () {});

  UnsentDiscard discard = UnsentDiscard.discarded;

  @override
  Future<UnsentDiscard> discardQueued(String groupId, String localId) =>
      _do('discard $localId', () => discard);

  @override
  Future<bool> deleteUnreadable(String groupId, String handle) =>
      _do('deleteUnreadable $handle', () => true);

  @override
  Future<void> drain(String groupId) => _do('drain $groupId', () {});

  @override
  Future<void> drainAll() => _do('drainAll', () {});

  @override
  Future<bool> send(
    pb.Group group,
    String text, {
    String replyTo = '',
    pb.MessageMedia? media,
  }) => _do(
    'send${media == null ? '' : ' photo:${media.objectId}'} $text'
    '${replyTo.isEmpty ? '' : ' reply:$replyTo'}',
    () => queues,
  );

  @override
  Future<bool> edit(pb.Group group, String messageId, String text) =>
      _do('edit $messageId $text', () => queues);

  @override
  Future<void> unsend(pb.Group group, String messageId) =>
      _do('unsend $messageId', () {});

  /// What is pinned, whatever the group.
  List<PinnedMessage> pins = const [];

  @override
  Future<List<PinnedMessage>> pinned(pb.Group group) async => pins;

  @override
  Future<bool> pin(pb.Group group, String messageId, {required bool pinned}) =>
      _do('${pinned ? 'pin' : 'unpin'} $messageId', () => true);

  @override
  Future<void> forwardText(String groupId, String text) =>
      _do('forward $groupId $text', () {});

  @override
  Future<bool> react(
    pb.Group group,
    String messageId,
    String emoji, {
    bool remove = false,
  }) => _do('react $messageId ${remove ? '-' : emoji}', () => queues);

  @override
  Future<void> markRead(String groupId) => _do('read $groupId', () {});

  /// What [reportPayload] answers (null: none on this device).
  Uint8List? payload;

  /// The edits it answers beside [payload].
  List<DisclosedEdit> payloadEdits = const [];

  @override
  Future<MessageDisclosure?> reportPayload(pb.Group group, String messageId) =>
      _do(
        'payload $messageId',
        () => switch (payload) {
          null => null,
          final p => MessageDisclosure(p, edits: payloadEdits),
        },
      );

  @override
  Future<pb.Group> create({
    required String name,
    required List<String> memberIds,
    String beaconId = '',
  }) => _do(
    'create $name ${memberIds.join(',')}'
    '${beaconId.isEmpty ? '' : ' plan $beaconId'}',
    () => aGroup(name: name, encrypted: encrypts),
  );

  @override
  Future<pb.Group> addMembers(pb.Group g, List<String> userIds) =>
      _do('add ${userIds.join(',')}', () => g);

  @override
  Future<pb.Group> removeMember(pb.Group g, String userId) =>
      _do('remove $userId', () => g);

  @override
  Future<void> leave(pb.Group g, {required String ownUserId}) =>
      _do('leave $ownUserId', () {});

  @override
  Future<pb.Group> rename(pb.Group g, String name) =>
      _do('rename $name', () => g);

  @override
  Future<pb.Group> updateSettings(
    pb.Group group, {
    String? description,
    bool? infoAdminsOnly,
    bool? muted,
    String? beaconId,
    String? avatarMediaId,
  }) => _do('settings${description == null ? '' : ' description=$description'}'
      '${infoAdminsOnly == null ? '' : ' adminsOnly=$infoAdminsOnly'}'
      '${muted == null ? '' : ' muted=$muted'}'
      '${beaconId == null ? '' : ' plan=$beaconId'}'
      '${avatarMediaId == null ? '' : ' photo=$avatarMediaId'}', () {
    final g = group.deepCopy();
    if (description != null) g.description = description;
    if (infoAdminsOnly != null) g.infoAdminsOnly = infoAdminsOnly;
    if (muted != null) g.callerMuted = muted;
    if (beaconId != null) g.beaconId = beaconId;
    if (avatarMediaId != null) {
      final url = avatarMediaId.isEmpty ? '' : 'https://x.test/$avatarMediaId';
      g
        ..avatarUrl = url
        ..avatarThumbUrl = url;
    }
    thread = thread?.withGroup(g);
    return g;
  });

  /// What [disappearingTimer] answers.
  int timer = 0;

  @override
  Future<int> disappearingTimer(pb.Group group) async => timer;

  @override
  Future<bool> setDisappearingTimer(pb.Group group, int ttlSeconds) =>
      _do('timer $ttlSeconds', () {
        timer = ttlSeconds;
        return queues;
      });

  @override
  Future<void> resetEncryption(pb.Group group) =>
      _do('reset ${group.id} ${group.mlsGeneration}', () {});

  @override
  Future<pb.Group> setAdmin(pb.Group g, String userId, {required bool admin}) =>
      _do('admin $userId $admin', () => g);

  @override
  Future<void> onPush(String groupId) => _do('push $groupId', () {});
}

GroupTrust untrusted() =>
    const GroupTrust(unknownDevices: ['dev-x'], membersWithoutDevice: []);
