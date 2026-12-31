import '../../domain/chat_settings_writer.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    show Timestamp;

import '../../../../core/network/app_exception.dart';
import '../../../../core/vault/secure_vault.dart'
    show MessageRowCache, StoredMessage, kVaultGroupChatPrefix;
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../domain/e2ee/conversation/thread_view.dart'
    show summarizeReactions;
import '../../domain/e2ee/pipeline/encrypted_messaging.dart'
    show
        ReactionSummary,
        SendProblem,
        SendProgress,
        UnsentDiscard,
        validReactionEmoji;
import '../../domain/e2ee/search/message_index.dart';
import '../../domain/e2ee/sender/message_content_codec.dart';
import '../../domain/chat_settings.dart';
import '../../domain/message_disclosure.dart';
import '../../domain/message_pins.dart';
import '../../domain/voice_transcript.dart';
import '../data/groups_repository.dart';
import 'group_crypto.dart';
import 'group_crypto_ports.dart';

/// What a group message reads as on this device.
enum GroupItemKind {
  /// A message whose text this device shows.
  text,

  /// A system line (created, renamed, added, removed, left, admin).
  system,

  /// Unsent by its sender.
  unsent,

  /// Encrypted and not readable on this device (sent before it joined, or
  /// its ciphertext expired, or it could not be opened).
  unreadable,

  /// Content of a type this build does not know.
  needsUpdate,

  /// Encrypted and not opened yet (the next sync opens it).
  waiting,
}

/// One row of a group thread: the server's row plus what this device knows.
class GroupThreadItem {
  const GroupThreadItem({
    required this.message,
    required this.kind,
    this.text = '',
    this.edited = false,
    this.unverified = false,
    this.replyToMessageId = '',
    this.reactions = const [],
    this.timerSeconds,
    this.expiresAt,
    this.attachment,
    this.forwarded = false,
  });

  final pb.GroupMessage message;
  final GroupItemKind kind;

  /// The message text ([GroupItemKind.text]) or the new name (a rename line).
  final String text;
  final bool edited;

  /// Encrypted, and its sender device or report commitment did not check out.
  final bool unverified;
  final String replyToMessageId;

  /// Reactions on this message (encrypted groups), most used first.
  final List<ReactionSummary> reactions;

  /// A disappearing-messages timer change line: the new timer (0: off).
  final int? timerSeconds;

  /// When this message disappears from this device (null: it stays).
  final DateTime? expiresAt;

  /// An encrypted image (phase 3.7), its key included; null for none.
  final pb.MessageAttachment? attachment;

  /// It came from another chat; which one, and who wrote it, is not known.
  final bool forwarded;

  String get id => message.id;
  bool get mine => message.fromSelf;

  /// This item with [reactions] instead (none on a placeholder).
  GroupThreadItem withReactions(List<ReactionSummary> reactions) =>
      _with(reactions: reactions);

  /// This item as an edit still in the outbox leaves it.
  GroupThreadItem withEdit(String text) => _with(text: text, edited: true);

  GroupThreadItem _with({
    List<ReactionSummary>? reactions,
    String? text,
    bool? edited,
  }) => GroupThreadItem(
    message: message,
    kind: kind,
    text: text ?? this.text,
    edited: edited ?? this.edited,
    unverified: unverified,
    replyToMessageId: replyToMessageId,
    reactions: kind == GroupItemKind.text
        ? reactions ?? this.reactions
        : const [],
    timerSeconds: timerSeconds,
    expiresAt: expiresAt,
    attachment: attachment,
    forwarded: forwarded,
  );
}

/// The reactions of a group from its reaction rows (any order), per target
/// message id. A reactor is a member: the caller for an own row, else the
/// member listing the row's sender device (the device id when none does). A
/// reactor holds at most one reaction per message: the newest wins and a
/// remove clears it.
Map<String, List<ReactionSummary>> groupReactionsOf(
  Iterable<GroupStoredMessage> rows,
  pb.Group group,
) {
  final ownerOf = <String, String>{
    for (final m in group.members)
      for (final d in m.deviceIds) d: m.user.userId,
  };
  final ordered =
      rows
          .where(
            (r) =>
                r.isReaction &&
                r.state == GroupMessageLocalState.visible &&
                r.content != null,
          )
          .toList()
        ..sort((a, b) => a.createdAtMicros.compareTo(b.createdAtMicros));
  // target -> reactor -> (emoji, mine)
  final current = <String, Map<String, ({String emoji, bool mine})>>{};
  for (final r in ordered) {
    final reaction = decodeMessageContentLenient(r.content!).reaction;
    if (reaction == null || reaction.targetMessageId.isEmpty) continue;
    final device = r.senderDeviceId == null
        ? ''
        : utf8.decode(r.senderDeviceId!, allowMalformed: true);
    final reactor = r.mine ? '\u0000me' : (ownerOf[device] ?? 'dev:$device');
    final byReactor = current.putIfAbsent(reaction.targetMessageId, () => {});
    if (reaction.remove) {
      byReactor.remove(reactor);
    } else if (validReactionEmoji(reaction.emoji)) {
      byReactor[reactor] = (emoji: reaction.emoji, mine: r.mine);
    }
  }
  return {
    for (final e in current.entries)
      if (e.value.isNotEmpty) e.key: summarizeReactions(e.value.values),
  };
}

/// The newest message of an encrypted group as this device holds it (the
/// decrypted text, or why there is none), for the inbox row.
class GroupLocalPreview {
  const GroupLocalPreview({
    required this.createdAt,
    required this.state,
    this.text = '',
    this.mine = false,
  });

  final DateTime createdAt;
  final GroupMessageLocalState state;

  /// The decrypted text; empty unless [state] is visible.
  final String text;
  final bool mine;
}

/// The server's limit of one since page (`groupSincePage`): a delta this
/// long may have more behind it, so the thread is reopened instead.
const int kGroupSincePage = 100;

/// Oldest first, then by id: the order of [GroupThread.items].
int compareGroupItems(GroupThreadItem a, GroupThreadItem b) {
  final t = a.message.createdAt.toDateTime().compareTo(
    b.message.createdAt.toDateTime(),
  );
  return t != 0 ? t : a.id.compareTo(b.id);
}

/// A page of older group messages, oldest first.
class GroupPage {
  const GroupPage({
    required this.items,
    this.nextPageToken = '',
    this.originals = const {},
  });

  final List<GroupThreadItem> items;

  /// "" once the oldest message is loaded.
  final String nextPageToken;

  /// As [GroupThread.originals], for the replies among [items].
  final Map<String, GroupThreadItem?> originals;
}

/// A message of an encrypted group that a search found. Holds text: no
/// `toString`.
class GroupSearchHit {
  const GroupSearchHit({
    required this.group,
    required this.messageId,
    required this.at,
    required this.mine,
    required this.text,
  });

  /// As this device has it stored.
  final pb.Group group;
  final String messageId;
  final DateTime at;
  final bool mine;
  final String text;
}

/// One open group: the group and its newest messages, oldest first.
class GroupThread {
  const GroupThread({
    required this.group,
    required this.items,
    this.trust,
    this.joined = true,
    this.repair,
    this.retryAfter,
    this.nextPageToken = '',
    this.sinceToken = '',
    this.queue = const GroupQueue(),
    this.stored = false,
    this.behind = false,
    this.source,
    this.originals = const {},
  });

  final pb.Group group;
  final List<GroupThreadItem> items;

  /// What replies here are about and [items] does not hold, by message id, from
  /// this device's own storage: the message, or null when it is gone. One that
  /// is not here is not known to be either; an older page may bring it.
  final Map<String, GroupThreadItem?> originals;

  /// What this device wrote and the server does not have yet.
  final GroupQueue queue;

  /// Drawn from this device's storage; the server has not been asked yet.
  final bool stored;

  /// The last sync left something for the next one.
  final bool behind;

  /// What [GroupChats.refresh] continues from; null for a thread it cannot
  /// keep up to date by itself.
  final GroupThreadSource? source;

  /// Nothing is left behind: a refresh only has to look for news.
  bool get settled =>
      !stored &&
      !behind &&
      retryAfter == null &&
      (!encrypted || (joined && repair == null)) &&
      !items.any((i) => i.kind == GroupItemKind.waiting);

  /// [items] as the user left them: with the edits and reactions that are
  /// still in the [queue].
  List<GroupThreadItem> get shown =>
      queue.edits.isEmpty && queue.reactions.isEmpty
      ? items
      : [for (final i in items) queue.over(i)];

  /// Passed back to [GroupChats.refresh]: only what changed after it.
  final String sinceToken;

  /// The token of the next older page ("" once the oldest is loaded).
  final String nextPageToken;

  /// Encrypted groups: the tree checked against the member list.
  final GroupTrust? trust;

  /// Encrypted groups: false while this device waits to be welcomed.
  final bool joined;

  /// Encrypted groups: the commit this device could not apply. Until a
  /// member's app adds it again or an admin resets the encryption it reads
  /// the history but nothing new, and sends nothing ([joined] is false).
  final GroupRepair? repair;

  /// Something failed that may work later: [GroupChats.refresh] tries it
  /// again after this long.
  final Duration? retryAfter;

  bool get encrypted =>
      group.encryption == GroupEncryption.GROUP_ENCRYPTION_MLS;

  GroupThread _with({
    pb.Group? group,
    List<GroupThreadItem>? items,
    String? nextPageToken,
    GroupQueue? queue,
    Map<String, GroupThreadItem?>? originals,
  }) => GroupThread(
    group: group ?? this.group,
    items: items ?? this.items,
    trust: trust,
    joined: joined,
    repair: repair,
    retryAfter: retryAfter,
    nextPageToken: nextPageToken ?? this.nextPageToken,
    sinceToken: sinceToken,
    queue: queue ?? this.queue,
    stored: stored,
    behind: behind,
    source: source,
    originals: originals ?? this.originals,
  );

  /// This thread with [queue] instead, and [sent], messages that just left
  /// it, among the items.
  GroupThread withQueue(
    GroupQueue queue, {
    Iterable<GroupThreadItem> sent = const [],
  }) {
    final have = {for (final i in items) i.id};
    final add = [
      for (final i in sent)
        if (have.add(i.id)) i,
    ];
    return _with(
      queue: queue,
      items: add.isEmpty ? null : ([...items, ...add]..sort(compareGroupItems)),
    );
  }

  /// This thread with [items] instead ([nextPageToken]: and that older page),
  /// and what is known of the [originals] of their replies.
  GroupThread withItems(
    List<GroupThreadItem> items, {
    String? nextPageToken,
    Map<String, GroupThreadItem?>? originals,
  }) => _with(items: items, nextPageToken: nextPageToken, originals: originals);

  /// This thread with [group] replaced (a settings change answers the group).
  GroupThread withGroup(pb.Group group) => _with(group: group);
}

/// What an open group thread is read from. It outlives the [GroupThread]s made
/// from it, and is changed only by [GroupChats.refresh].
class GroupThreadSource {
  GroupThreadSource(this.page, [MessageRowCache? rows])
    : rows = rows ?? MessageRowCache();

  /// The newest page as the server gave it, with every change since merged in,
  /// without message bytes. Its since token is always the last one.
  final pb.ListGroupMessagesResponse page;

  /// The rows opened for this thread.
  final MessageRowCache rows;

  /// The rows of [changed] that are new or not as they were. A since page
  /// repeats the last two seconds, so most polls answer a known row.
  List<pb.GroupMessage> _news(List<pb.GroupMessage> changed) {
    final known = {for (final m in page.messages) m.id: m};
    return [
      for (final m in changed)
        if (known[m.id] != _bare(m)) m,
    ];
  }

  void _merge(List<pb.GroupMessage> news, String sinceToken, pb.Group group) {
    if (news.isNotEmpty) {
      final byId = {for (final m in page.messages) m.id: m};
      for (final m in news) {
        byId[m.id] = _bare(m);
      }
      final all = byId.values.toList()
        ..sort((a, b) {
          final t = b.createdAt.toDateTime().compareTo(
            a.createdAt.toDateTime(),
          );
          return t != 0 ? t : b.id.compareTo(a.id);
        });
      page.messages
        ..clear()
        ..addAll(all);
    }
    if (sinceToken.isNotEmpty) page.sinceToken = sinceToken;
    page.group = group;
  }

  static pb.GroupMessage _bare(pb.GroupMessage m) => m.deepCopy()
    ..clearCiphertext()
    ..clearReportCommitment();

  static GroupThreadSource _of(
    pb.ListGroupMessagesResponse first,
    MessageRowCache? rows,
  ) => GroupThreadSource(
    pb.ListGroupMessagesResponse(
      messages: first.messages.map(_bare),
      nextPageToken: first.nextPageToken,
      sinceToken: first.sinceToken,
      group: first.group,
    ),
    rows,
  );
}

/// A stored page holds this many rows at most: past it the thread is read
/// anew at the next start.
const int kGroupPageRowsKept = 200;

/// A message of this device that the server does not have yet.
class GroupOutgoing {
  const GroupOutgoing({
    required this.localId,
    required this.text,
    required this.at,
    required this.progress,
    this.problem = SendProblem.none,
    this.error,
    this.attachment,
    this.forwarded = false,
    this.replyToMessageId = '',
  });

  final String localId;
  final String text;
  final DateTime at;

  /// As a one-to-one message says it: sending, waiting or not sent.
  final SendProgress progress;
  final SendProblem problem;
  final AppException? error;
  final pb.MessageAttachment? attachment;

  /// It came from another chat; which one, and who wrote it, is not known.
  final bool forwarded;
  final String replyToMessageId;
}

/// The outbox of one group as its thread shows it.
class GroupQueue {
  const GroupQueue({
    this.messages = const [],
    this.edits = const {},
    this.reactions = const {},
    this.unreadable = const [],
  });

  /// Oldest first.
  final List<GroupOutgoing> messages;

  /// The new text of a sent message, by its id.
  final Map<String, String> edits;

  /// The caller's new reaction to a message, by its id; "" takes it back.
  final Map<String, String> reactions;

  /// Messages that do not open on this device any more, by an opaque handle.
  /// `aside`: it will never go out, and nothing waits for it.
  final List<({String handle, bool aside})> unreadable;

  GroupThreadItem over(GroupThreadItem item) {
    var out = item;
    if (edits[item.id] case final text? when item.kind == GroupItemKind.text) {
      out = out.withEdit(text);
    }
    if (reactions[item.id] case final emoji?) {
      out = out.withReactions(withOwnReaction(item.reactions, emoji));
    }
    return out;
  }
}

/// [all] with the caller's reaction being [emoji] ("": none).
List<ReactionSummary> withOwnReaction(
  List<ReactionSummary> all,
  String emoji,
) => summarizeReactions([
  for (final r in all)
    for (var i = r.mine ? 1 : 0; i < r.count; i++)
      (emoji: r.emoji, mine: false),
  if (emoji.isNotEmpty) (emoji: emoji, mine: true),
]);

/// Whether the caller may rename [group] or change its description: any
/// member, admins only while `info_admins_only` is on (the server's rule).
bool groupCanEditInfo(pb.Group group) =>
    !group.infoAdminsOnly || group.callerIsAdmin;

/// The messages deleted for this person only, by chat, on this device
/// (`MessagingRepository`).
abstract interface class HiddenMessages {
  Future<Set<String>> of(String chatId);
  Future<void> add(String chatId, String messageId);
}

/// The group chats feature as the screens use it: plaintext groups through
/// [GroupsRepository], encrypted ones through [GroupCrypto] as well. A new
/// group is encrypted whenever this device can encrypt ([canEncrypt]).
///
/// While [encryptionRequired] answers true (`e2ee_required`, read with the
/// fail-closed [e2eeRequiredOf]) nothing plaintext leaves this device: no
/// plaintext group is created, and a plaintext group takes no text, edit or
/// new member ([GroupCryptoFailure.encryptionRequired]). The server refuses
/// the same writes; this keeps the text from ever being sent.
class GroupChats {
  GroupChats({
    required GroupsRepository repository,
    required GroupCrypto? crypto,
    required bool Function() canEncrypt,
    required bool Function() encryptionRequired,
    required Future<String> Function() newKey,
    bool Function()? outboxOn,
    HiddenMessages? hidden,
    MessageIndex? index,
    Future<Set<String>> Function(Set<String> userIds, {required bool ask})?
    notBlocked,
    Future<Set<String>> Function(Set<String> userIds, {required bool ask})?
    blockedAmong,
    void Function(Object error, StackTrace stack)? onUnexpectedError,
  }) : _outboxOn = outboxOn ?? _off,
       _hidden = hidden,
       _index = index,
       _notBlocked = notBlocked,
       _blockedAmong = blockedAmong,
       _onUnexpectedError = onUnexpectedError,
       _repo = repository,
       _crypto = crypto,
       _canEncrypt = canEncrypt,
       _encryptionRequired = encryptionRequired,
       _newKey = newKey;

  final GroupsRepository _repo;

  /// Where "Delete for me" is kept: message ids only.
  final MessageIndex? _index;
  final HiddenMessages? _hidden;
  final GroupCrypto? _crypto;
  final bool Function() _canEncrypt;
  final bool Function() _encryptionRequired;
  final Future<String> Function() _newKey;

  /// Those of the given people the user is known not to have blocked ([ask]
  /// false: with no call). The server leaves the messages of the others out of a
  /// group, so nothing this device kept of them may be quoted. Null: of nobody
  /// is it known.
  final Future<Set<String>> Function(Set<String> userIds, {required bool ask})?
  _notBlocked;

  /// Those of the given people the user is known to have blocked ([ask] false:
  /// with no call). For what must not vanish while nothing is known, such as
  /// the search without a network; a quote asks [_notBlocked]. Null: of nobody.
  final Future<Set<String>> Function(Set<String> userIds, {required bool ask})?
  _blockedAmong;

  /// The flag `groups_outbox`: whether a message to an encrypted group is
  /// stored before it is sent. Off, what is still stored goes out all the
  /// same, and new messages go behind it until it is empty.
  final bool Function() _outboxOn;
  static bool _off() => false;
  final void Function(Object error, StackTrace stack)? _onUnexpectedError;

  /// Whether a group created now would be end-to-end encrypted.
  bool get createsEncrypted => _crypto != null && _canEncrypt();

  /// Whether creating a group is refused now: it could only be plaintext
  /// while encryption is required.
  bool get createBlocked => !createsEncrypted && _encryptionRequired();

  /// Throws before any plaintext write while encryption is required.
  void _refusePlaintext(GroupCryptoFailure failure) {
    if (_encryptionRequired()) throw GroupCryptoException(failure);
  }

  Future<pb.ListGroupsResponse> listGroups({
    String pageToken = '',
    bool archivedOnly = false,
  }) => _repo.listGroups(pageToken: pageToken, archivedOnly: archivedOnly);

  final _settingsChanged =
      StreamController<(String groupId, pb.ChatSettings settings)>.broadcast();

  /// A group's own settings for this person changed here
  /// ([updateChatSettings]): every list that shows the group follows.
  Stream<(String groupId, pb.ChatSettings settings)> get settingsChanged =>
      _settingsChanged.stream;

  /// Pins, archives or mutes [group] for the caller alone (`inbox_organize`).
  /// Shown at once; a refusal puts it back and is rethrown.
  Future<pb.ChatSettings> updateChatSettings(
    pb.Group group,
    ChatSettingsChange change,
  ) async {
    void show(pb.ChatSettings settings) {
      _settingsChanged.add((group.id, settings));
    }

    return _chatSettings.write(
      id: group.id,
      before: group.settings,
      change: change,
      show: show,
      send: () async => _repo.updateChatSettings(
        change.request(idempotencyKey: await _newKey(), groupId: group.id),
      ),
    );
  }

  final _chatSettings = ChatSettingsWriter();

  /// The encrypted groups this device has opened, the newest activity first:
  /// for an inbox started without a network.
  Future<List<pb.Group>> storedGroups() async {
    try {
      return (await _crypto?.pagedGroups() ?? const <pb.Group>[]).toList()
        ..sort(
          (a, b) => b.lastMessageAt.toDateTime().compareTo(
            a.lastMessageAt.toDateTime(),
          ),
        );
    } on Object {
      return const []; // the vault is not open
    }
  }

  /// The newest [limit] messages of the encrypted groups on this device, or of
  /// [groupId] alone, that contain [query], newest first; none of someone the
  /// user blocked, as in the thread. On this device only: the server is asked
  /// for nothing but whom of the members the user blocked. Empty while the
  /// vault is closed.
  Future<List<GroupSearchHit>> search(
    String query, {
    String? groupId,
    int limit = 100,
  }) async {
    final index = _index;
    final needle = query.trim().toLowerCase();
    if (index == null || needle.isEmpty) return const [];
    final groups = {
      for (final g in await storedGroups())
        if (groupId == null || g.id == groupId)
          '$kVaultGroupChatPrefix${g.id}': g,
    };
    if (groups.isEmpty) return const [];
    // Of every member, whatever was searched: who is asked about says nothing
    // of the words or of what they found.
    final blocked = await _knownBlocked(groups.values, ask: true);
    GroupSearchHit? hitOf(StoredMessage m, Uint8List? transcript) {
      final group = groups[m.conversationId]!;
      if (!m.mine &&
          blocked.isNotEmpty &&
          blocked.contains(_senderIn(group, m.senderDeviceId))) {
        return null;
      }
      final typed = MessageIndex.textOf(m);
      final text = typed == null
          ? null
          : textWith(needle, typed: typed, transcript: transcript);
      final expires = m.expiresAtMicros;
      if (text == null ||
          (expires != null &&
              expires <= DateTime.now().microsecondsSinceEpoch)) {
        return null;
      }
      return GroupSearchHit(
        group: group,
        messageId: m.messageId,
        at: DateTime.fromMicrosecondsSinceEpoch(m.createdAtMicros, isUtc: true),
        mine: m.mine,
        text: text,
      );
    }

    try {
      return await index.find(groups.keys, needle, limit: limit, hitOf: hitOf);
    } on Object catch (e, s) {
      // Never the error itself: it may carry the query or a text.
      if (e is Error && e is! StateError) {
        _onUnexpectedError?.call(StateError('groupSearch'), s);
      }
      return const [];
    }
  }

  /// The members of [groups] the user is known to have blocked. When that
  /// cannot be told, nobody: the messages of the others must not vanish.
  Future<Set<String>> _knownBlocked(
    Iterable<pb.Group> groups, {
    required bool ask,
  }) async {
    final members = {
      for (final g in groups)
        for (final m in g.members)
          if (m.user.userId.isNotEmpty) m.user.userId,
    };
    if (members.isEmpty) return const {};
    try {
      return await _blockedAmong?.call(members, ask: ask) ?? const {};
    } on Object {
      return const {};
    }
  }

  Future<pb.Group> getGroup(String groupId) async =>
      _remember(await _repo.getGroup(groupId));

  static const int _maxCachedNames = 500;

  /// Display names of group members seen this session (from [getGroup] and
  /// [open], which already carry the member list): 0 extra reads. The inbox
  /// uses them for the "Alex: ..." prefix of a group row.
  final Map<String, String> _names = {};

  int _session = 0;

  /// Clears in-memory session caches on account switch or sign-out.
  void clearSession() {
    _session++;
    _syncRunning.clear();
    _syncQueued.clear();
    _names.clear();
    for (final t in _drainTimers.values) {
      t.cancel();
    }
    _drainTimers.clear();
    _drainTries.clear();
    _handleOf.clear();
    _keyOf.clear();
    _crypto?.clearSession();
  }

  /// A member's display name seen this session, or null.
  String? knownName(String userId) {
    final name = _names.remove(userId);
    if (name != null) _names[userId] = name;
    return name;
  }

  pb.Group _remember(pb.Group group) {
    for (final m in group.members) {
      final u = m.user;
      if (u.userId.isEmpty) continue;
      final name = u.displayName.isNotEmpty
          ? u.displayName
          : (u.handle.isNotEmpty ? '@${u.handle}' : '');
      if (name.isNotEmpty) {
        _names.remove(u.userId);
        _names[u.userId] = name;
        while (_names.length > _maxCachedNames) {
          _names.remove(_names.keys.first);
        }
      }
    }
    return group;
  }

  /// The newest message of [groupId] this device holds, for the inbox row of
  /// an encrypted group: read from the local (vault) store only, never the
  /// network. Null when there is none, the group is not encrypted on this
  /// device, or the store is not available.
  Future<GroupLocalPreview?> localPreview(String groupId) async {
    final crypto = _crypto;
    if (crypto == null) return null;
    try {
      final newest = await crypto.messages(groupId, limit: 1);
      if (newest.isEmpty) return null;
      final m = newest.first;
      final d = m.state == GroupMessageLocalState.visible && m.content != null
          ? decodeMessageContentLenient(m.content!)
          : null;
      final typed = d?.text ?? '';
      final text = attachmentLine(d?.attachment, typed);
      return GroupLocalPreview(
        createdAt: DateTime.fromMicrosecondsSinceEpoch(
          m.createdAtMicros,
          isUtc: true,
        ),
        state: m.state,
        text: text,
        mine: m.mine,
      );
    } on Object {
      // A locked or unavailable vault: the row falls back to its placeholder.
      return null;
    }
  }

  /// Opens [groupId]: syncs an encrypted group first, then reads the newest
  /// page and joins it with this device's decrypted copies. [openStored]
  /// answers sooner; [after]: the thread shown now, whose opened rows are not
  /// opened again.
  Future<GroupThread> open(String groupId, {GroupThread? after}) async {
    final crypto = _crypto;
    var joined = true;
    GroupRepair? repair;
    Duration? retryAfter;
    var behind = false;
    final first = await _repo.listMessages(
      pb.ListGroupMessagesRequest(groupId: groupId, pageSize: 50),
    );
    var group = first.hasGroup() ? first.group : await getGroup(groupId);
    _remember(group);
    final encrypted = group.encryption == GroupEncryption.GROUP_ENCRYPTION_MLS;
    GroupTrust? trust;
    if (encrypted && crypto != null) {
      final report = await _sync(crypto, groupId);
      joined = report.joined;
      repair = report.repair;
      retryAfter = report.retryAfter;
      behind = !report.complete;
      group = report.group ?? group;
      _remember(group);
      if (joined) {
        trust = await crypto.verify(group);
        _upkeep(crypto, group, trust);
      }
    }
    final source = GroupThreadSource._of(
      first..group = group,
      after?.source?.rows,
    );
    final items = await _items(groupId, first.messages, encrypted, source.rows);
    final reactions = await _reactions(group, encrypted, source);
    if (encrypted) await _keepPage(source);
    final queue = encrypted
        ? await _queueAndDrain(groupId)
        : const GroupQueue();
    return GroupThread(
      items: _withReactions(items, reactions),
      queue: queue,
      originals: await _originals(
        group,
        items,
        source.rows,
        queue: queue,
        complete: first.nextPageToken.isEmpty,
      ),
      group: group,
      trust: trust,
      joined: !encrypted || joined,
      repair: repair,
      retryAfter: retryAfter,
      nextPageToken: first.nextPageToken,
      sinceToken: first.sinceToken,
      behind: behind,
      source: source,
    );
  }

  /// Device upkeep of a group just opened (audit PRs 1.4 and 1.5): the
  /// caller's devices the group does not have yet join it, then members'
  /// devices that lost their state and asked to rejoin are added back, then
  /// the leaf renewal when due (audit PR 3.6), only in a group whose tree
  /// matches its members. Never holds the thread up; a failure (offline, a
  /// race) is tried again on the next open.
  void _upkeep(GroupCrypto crypto, pb.Group group, GroupTrust trust) {
    final groupId = group.id;
    unawaited(
      crypto
          .addOwnDevices(groupId, group)
          // No room for them: the rest of the upkeep still goes on.
          .onError<GroupCryptoException>(
            (_, _) => 0,
            test: (e) => e.failure == GroupCryptoFailure.groupFull,
          )
          .then((_) => crypto.addRejoinDevices(groupId, group))
          .then((_) => trust.trusted ? crypto.selfUpdateIfDue(groupId) : false)
          .then((_) {}, onError: (Object _) {}),
    );
  }

  /// The thread of [groupId] from this device's storage alone, with no call to
  /// the server: the page it last read, what arrived since (a push), and what
  /// waits to go out. Null when the group was never opened here, or the vault
  /// is not open. It is only for the first look: [open] follows, because what
  /// the server shows may have changed in ways no list of changes tells (a
  /// member was blocked meanwhile).
  Future<GroupThread?> openStored(String groupId) async {
    final crypto = _crypto;
    if (crypto == null) return null;
    final pb.ListGroupMessagesResponse? page;
    try {
      page = await crypto.page(groupId);
    } on Object {
      return null;
    }
    if (page == null) return null;
    final group = page.group;
    _remember(group);
    final source = GroupThreadSource(page);
    final listed = {for (final m in page.messages) m.id};
    int? at(pb.GroupMessage? m) =>
        m?.createdAt.toDateTime().microsecondsSinceEpoch;
    final oldest = at(page.messages.lastOrNull);
    final newest = at(page.messages.firstOrNull);
    // What came since the page was kept. Between its rows this device holds
    // another's message the page does not only where the server left it out:
    // the user blocked its author.
    bool since(GroupStoredMessage m) =>
        !listed.contains(m.messageId) &&
        (m.mine
            ? oldest == null || m.createdAtMicros >= oldest
            : newest == null || m.createdAtMicros > newest);
    final blocked = await _knownBlocked([group], ask: false);
    final items = await _items(
      groupId,
      [
        for (final m in [
          ...page.messages,
          for (final m in await crypto.messages(groupId, cache: source.rows))
            if (since(m)) _ofStored(group, m),
        ])
          if (m.fromSelf ||
              m.event != GroupEventKind.GROUP_EVENT_KIND_TEXT ||
              !blocked.contains(m.senderId))
            m,
      ],
      true,
      source.rows,
    );
    final queue = await _queueAndDrain(groupId);
    return GroupThread(
      group: group,
      items: _withReactions(
        items..sort(compareGroupItems),
        await _reactions(group, true, source),
      ),
      queue: queue,
      originals: await _originals(
        group,
        items,
        source.rows,
        queue: queue,
        complete: page.nextPageToken.isEmpty,
        ask: false,
      ),
      joined: await crypto.isJoined(groupId),
      repair: await crypto.repairOf(groupId),
      retryAfter: kGroupOutboxRetry,
      nextPageToken: page.nextPageToken,
      sinceToken: page.sinceToken,
      stored: true,
      source: source,
    );
  }

  /// [current] brought up to date without reopening it: only the messages that
  /// changed since it was read are listed and merged (new, edited, unsent).
  /// While nothing is left behind ([GroupThread.settled]) that one call is all
  /// a poll makes; new messages of the group's current keys are opened from
  /// what it answered. Otherwise an encrypted group syncs too (coalesced with
  /// a push's sync). The member list is read again only when a system line
  /// arrived (or the sync brought it).
  ///
  /// Answers [current] itself when nothing changed, and null when a full
  /// [open] is needed: a [GroupThread.stored] one, no token or one the server no longer takes, or more
  /// changes than one since page holds (a gap).
  Future<GroupThread?> refresh(GroupThread current) async {
    final source = current.source;
    final since = source?.page.sinceToken ?? current.sinceToken;
    if (since.isEmpty || current.stored) return null;
    final groupId = current.group.id;
    final encrypted = current.encrypted;
    final crypto = encrypted ? _crypto : null;
    final pb.ListGroupMessagesResponse delta;
    try {
      delta = await _repo.listMessages(
        pb.ListGroupMessagesRequest(groupId: groupId, sinceToken: since),
      );
    } on ValidationException {
      return null; // too old, or of another key
    }
    if (delta.messages.length >= kGroupSincePage) return null;
    final news = source?._news(delta.messages) ?? delta.messages;
    final settled = current.settled;
    if (settled && news.isEmpty && source != null) {
      source._merge(const [], delta.sinceToken, current.group);
      return current;
    }
    var group = current.group;
    var joined = current.joined;
    var trust = current.trust;
    var groupFresh = false;
    GroupRepair? repair;
    Duration? retryAfter;
    var behind = false;
    if (crypto != null) {
      final report =
          (settled
              ? await crypto.openListed(
                  groupId,
                  known: group,
                  rows: news,
                  sinceToken: delta.sinceToken,
                )
              : null) ??
          await _sync(crypto, groupId);
      joined = report.joined;
      repair = report.repair;
      retryAfter = report.retryAfter;
      behind = !report.complete;
      final synced = report.group;
      if (synced != null) {
        group = _remember(synced);
        groupFresh = true;
      }
    }
    final membership = news.any(
      (m) => m.event != GroupEventKind.GROUP_EVENT_KIND_TEXT,
    );
    if (membership && !groupFresh) {
      group = await getGroup(groupId);
      groupFresh = true;
    }
    if (crypto != null && joined && (groupFresh || !current.joined)) {
      trust = await crypto.verify(group);
    }
    final byId = <String, GroupThreadItem>{
      for (final i in current.items) i.id: i,
    };
    // What changed, what could not be read before, and the messages an edit
    // among the news is for.
    final edited = crypto == null
        ? const <String>{}
        : await crypto.editTargets(groupId, [
            for (final m in news)
              if (m.controlMessage) m.id,
          ]);
    final again = {
      for (final i in current.items)
        if (i.kind == GroupItemKind.waiting || edited.contains(i.id))
          i.id: i.message,
      for (final m in news) m.id: m,
    };
    again.keys.forEach(byId.remove);
    for (final item in await _items(
      groupId,
      again.values,
      encrypted,
      source?.rows,
    )) {
      byId[item.id] = item;
    }
    final items = _withReactions(
      byId.values.toList()..sort(compareGroupItems),
      await _reactions(group, encrypted, source, [
        ...byId.keys,
        // What is quoted stays open too.
        for (final i in byId.values)
          if (i.replyToMessageId.isNotEmpty) i.replyToMessageId,
      ]),
    );
    if (source != null) {
      source._merge(news, delta.sinceToken, group);
      if (encrypted) await _keepPage(source);
    }
    final queue = encrypted
        ? await _queueAndDrain(groupId)
        : const GroupQueue();
    return GroupThread(
      group: group,
      items: items,
      queue: queue,
      originals: await _originals(
        group,
        items,
        source?.rows,
        queue: queue,
        complete: current.nextPageToken.isEmpty,
      ),
      trust: trust,
      joined: !encrypted || joined,
      repair: repair,
      retryAfter: retryAfter,
      nextPageToken: current.nextPageToken,
      sinceToken: delta.sinceToken.isEmpty
          ? current.sinceToken
          : delta.sinceToken,
      behind: behind,
      source: source,
    );
  }

  /// Keeps the page of [source] for the next start. A thread that has grown
  /// past [kGroupPageRowsKept] keeps the page it has.
  Future<void> _keepPage(GroupThreadSource source) async {
    if (source.page.messages.length > kGroupPageRowsKept) return;
    try {
      await _crypto?.keepPage(source.page);
    } on Object {
      // The vault closed: the page it has stays.
    }
  }

  /// The reactions of an encrypted [group] on this device (none for a
  /// plaintext group, or when the store can't be read).
  Future<Map<String, List<ReactionSummary>>> _reactions(
    pb.Group group,
    bool encrypted, [
    GroupThreadSource? source,
    Iterable<String>? shown,
  ]) async {
    final crypto = _crypto;
    if (!encrypted || crypto == null) return const {};
    try {
      final rows = await crypto.reactions(group.id, cache: source?.rows);
      if (shown != null) {
        // Nothing the thread no longer shows stays decrypted.
        source?.rows.retain({...shown, for (final r in rows) r.messageId});
      }
      return groupReactionsOf(rows, group);
    } on Object {
      return const {};
    }
  }

  static List<GroupThreadItem> _withReactions(
    List<GroupThreadItem> items,
    Map<String, List<ReactionSummary>> reactions,
  ) => [for (final i in items) i.withReactions(reactions[i.id] ?? const [])];

  /// Reacts to [messageId] in an encrypted [group] with [emoji], or takes
  /// the caller's reaction back with [remove]. Plaintext groups have no
  /// reactions.
  ///
  /// This, [send], [edit] and [setDisappearingTimer] answer true when the
  /// message was stored to go out ([outboxEvents] tells the rest), false when
  /// the server has it.
  Future<bool> react(
    pb.Group group,
    String messageId,
    String emoji, {
    bool remove = false,
  }) async {
    if (group.encryption != GroupEncryption.GROUP_ENCRYPTION_MLS) return false;
    if (!remove && !validReactionEmoji(emoji)) return false;
    if (await _queues(group.id)) {
      return _queue(
        group.id,
        (crypto, id) => crypto.queueReaction(
          group.id,
          id,
          messageId,
          emoji,
          remove: remove,
        ),
      );
    }
    await _requireCrypto().sendReaction(
      group.id,
      messageId,
      emoji,
      remove: remove,
    );
    return false;
  }

  /// The pinned messages of the encrypted [group] that this device can still
  /// show, the one pinned last first, at most [kMaxPinsShown]. While only
  /// admins may change the group's info, only what admins pinned counts. Never
  /// throws.
  Future<List<PinnedMessage>> pinned(pb.Group group) async {
    final crypto = _crypto;
    if (crypto == null ||
        group.encryption != GroupEncryption.GROUP_ENCRYPTION_MLS) {
      return const [];
    }
    try {
      final changes = await crypto.pins(group.id);
      if (changes.isEmpty) return const [];
      final admins = {
        for (final m in group.members)
          if (m.admin) ...m.deviceIds,
      };
      final ids = pinnedAfter([
        for (final c in changes)
          if (!group.infoAdminsOnly ||
              (c.mine
                  ? group.callerIsAdmin
                  : admins.contains(
                      utf8.decode(
                        c.senderDeviceId ?? const [],
                        allowMalformed: true,
                      ),
                    )))
            (atMicros: c.createdAtMicros, id: c.messageId, content: c.content),
      ]);
      if (ids.isEmpty) return const [];
      final rows = await crypto.feedRows(group.id, ids);
      final now = DateTime.now();
      final items = [
        for (final id in ids)
          if (rows[id] case final row?)
            if (_item(_ofStored(group, row), row) case final item?
                when item.kind == GroupItemKind.text &&
                    !(item.expiresAt?.isBefore(now) ?? false))
              item,
      ];
      // As with quotes: another person's words only while they are a member
      // the user is known not to have blocked.
      final authors = {
        for (final i in items)
          if (!i.mine && i.message.senderId.isNotEmpty) i.message.senderId,
      };
      final ok = authors.isEmpty
          ? const <String>{}
          : await _notBlocked?.call(authors, ask: true) ?? const <String>{};
      return [
        for (final i
            in items
                .where((i) => i.mine || ok.contains(i.message.senderId))
                .take(kMaxPinsShown))
          PinnedMessage(
            messageId: i.id,
            line: attachmentLine(i.attachment, i.text.split('\n').first),
          ),
      ];
    } on Object {
      return const []; // no vault
    }
  }

  /// Whether the caller may pin in [group].
  static bool mayPin(pb.Group group) =>
      group.encryption == GroupEncryption.GROUP_ENCRYPTION_MLS &&
      (!group.infoAdminsOnly || group.callerIsAdmin);

  /// Pins [messageId] for everyone in the encrypted [group], or unpins it.
  /// Through the outbox, whatever its flag says.
  Future<bool> pin(pb.Group group, String messageId, {required bool pinned}) =>
      _queue(
        group.id,
        (crypto, id) =>
            crypto.queuePin(group.id, id, messageId, pinned: pinned),
      );

  /// Sends the text of a message of another chat to the encrypted group
  /// [groupId], marked as forwarded. Always through the outbox.
  Future<void> forwardText(String groupId, String text) => _queue(
    groupId,
    (crypto, id) => crypto.queueText(groupId, id, text, forwarded: true),
  );

  /// One sync of [groupId] at a time; a call while one runs waits for it and
  /// then runs one more (shared by every caller that came meanwhile), so a
  /// push's sync and an open screen's refresh do not each pull the same
  /// commits and messages.
  Future<GroupSyncReport> _sync(GroupCrypto crypto, String groupId) {
    final queued = _syncQueued[groupId];
    if (queued != null) return queued;
    final running = _syncRunning[groupId];
    if (running == null) return _startSync(crypto, groupId);
    final session = _session;
    final next = running.then<void>((_) {}, onError: (Object _) {}).then((_) {
      if (session != _session) {
        throw const GroupCryptoException(GroupCryptoFailure.unavailable);
      }
      _syncQueued.remove(groupId);
      return _startSync(crypto, groupId);
    });
    _syncQueued[groupId] = next;
    return next;
  }

  Future<GroupSyncReport> _startSync(GroupCrypto crypto, String groupId) {
    final f = crypto.sync(groupId);
    _syncRunning[groupId] = f;
    f.then<void>((_) {}, onError: (Object _) {}).whenComplete(() {
      if (identical(_syncRunning[groupId], f)) _syncRunning.remove(groupId);
    });
    return f;
  }

  final Map<String, Future<GroupSyncReport>> _syncRunning = {};
  final Map<String, Future<GroupSyncReport>> _syncQueued = {};

  /// The page of [group]'s messages older than [pageToken], oldest first,
  /// joined with this device's decrypted copies (no sync: the newer page
  /// already ran one).
  Future<GroupPage> older(
    pb.Group group,
    String pageToken, {
    GroupThreadSource? source,
  }) async {
    final page = await _repo.listMessages(
      pb.ListGroupMessagesRequest(
        groupId: group.id,
        pageSize: 50,
        pageToken: pageToken,
      ),
    );
    final encrypted = group.encryption == GroupEncryption.GROUP_ENCRYPTION_MLS;
    final items = await _items(
      group.id,
      page.messages,
      encrypted,
      source?.rows,
    );
    return GroupPage(
      items: _withReactions(items, await _reactions(group, encrypted, source)),
      nextPageToken: page.nextPageToken,
      originals: await _originals(
        group,
        items,
        source?.rows,
        complete: page.nextPageToken.isEmpty,
      ),
    );
  }

  /// [GroupThread.originals] of the replies among [items] and in the [queue]
  /// of an encrypted [group], in one read: a message many replies are about is
  /// opened once. [complete]: there is no older page to look in.
  ///
  /// Another person's message is given only while they are a member the user is
  /// known not to have blocked ([_notBlocked]); else it is left out, as one this
  /// device does not hold. Never throws.
  Future<Map<String, GroupThreadItem?>> _originals(
    pb.Group group,
    List<GroupThreadItem> items,
    MessageRowCache? cache, {
    GroupQueue queue = const GroupQueue(),
    required bool complete,
    bool ask = true,
  }) async {
    final crypto = _crypto;
    if (crypto == null) return const {};
    final here = {for (final i in items) i.id};
    final wanted = {
      for (final i in items) i.replyToMessageId,
      for (final m in queue.messages) m.replyToMessageId,
    }.where((id) => id.isNotEmpty && !here.contains(id)).toSet();
    if (wanted.isEmpty) return const {};
    try {
      final rows = await crypto.feedRows(group.id, wanted, cache: cache);
      final found = {
        for (final m in rows.values) m.messageId: _item(_ofStored(group, m), m),
      };
      final authors = {
        for (final i in found.values)
          if (i != null && !i.mine && i.message.senderId.isNotEmpty)
            i.message.senderId,
      };
      final ok = authors.isEmpty
          ? const <String>{}
          : await _notBlocked?.call(authors, ask: ask) ?? const <String>{};
      return {
        for (final id in wanted)
          if (!found.containsKey(id)) ...{
            if (complete) id: null,
          } else if (found[id] case final i?
              when i.kind == GroupItemKind.text ||
                  i.kind == GroupItemKind.needsUpdate) ...{
            if (i.mine || ok.contains(i.message.senderId)) id: i,
          } else
            id: null,
      };
    } on Object {
      return const {}; // no vault, or no answer: as if nothing were known
    }
  }

  /// The member of [group] whose device [deviceId] is; null for one who left.
  static String? _senderIn(pb.Group group, Uint8List? deviceId) {
    if (deviceId == null) return null;
    final device = utf8.decode(deviceId, allowMalformed: true);
    return group.members
        .where((member) => member.deviceIds.contains(device))
        .map((member) => member.user.userId)
        .firstOrNull;
  }

  /// The feed message of [m], a row this device holds and no page brought. Its
  /// sender is '' when their device belongs to no member (any more).
  static pb.GroupMessage _ofStored(pb.Group group, GroupStoredMessage m) {
    return pb.GroupMessage(
      id: m.messageId,
      groupId: group.id,
      fromSelf: m.mine,
      senderId: _senderIn(group, m.senderDeviceId),
      createdAt: Timestamp.fromDateTime(
        DateTime.fromMicrosecondsSinceEpoch(m.createdAtMicros, isUtc: true),
      ),
      event: GroupEventKind.GROUP_EVENT_KIND_TEXT,
      encrypted: true,
      controlMessage: m.isTimer,
    );
  }

  /// The feed rows of [messages], in the order given and without the ones the
  /// feed leaves out, joined with this device's decrypted copies (one read).
  Future<List<GroupThreadItem>> _items(
    String groupId,
    Iterable<pb.GroupMessage> messages,
    bool encrypted,
    MessageRowCache? cache,
  ) async {
    final crypto = _crypto;
    final stored = !encrypted || crypto == null
        ? const <String, GroupStoredMessage>{}
        : await crypto.feedRows(groupId, [
            for (final m in messages)
              if (m.encrypted) m.id,
          ], cache: cache);
    return [for (final m in messages) ?_item(m, stored[m.id])]
      ..sort(compareGroupItems);
  }

  /// The feed row of [m]; null when the feed leaves it out: a control
  /// message (an edit or a reaction, applied to its target) and a message
  /// whose disappearing timer ran out on this device.
  static GroupThreadItem? _item(pb.GroupMessage m, GroupStoredMessage? stored) {
    if (m.encrypted && m.controlMessage) {
      final content = stored?.content;
      if (stored == null || !stored.isTimer || content == null) return null;
      return GroupThreadItem(
        message: m,
        kind: GroupItemKind.system,
        timerSeconds: groupTimerChangeOf(content) ?? 0,
      );
    }
    if (m.event != GroupEventKind.GROUP_EVENT_KIND_TEXT) {
      return GroupThreadItem(
        message: m,
        kind: GroupItemKind.system,
        text: m.eventText,
      );
    }
    if (m.unsent) {
      return GroupThreadItem(message: m, kind: GroupItemKind.unsent);
    }
    if (!m.encrypted) {
      return GroupThreadItem(
        message: m,
        kind: GroupItemKind.text,
        text: m.text,
        edited: m.hasEditedAt(),
      );
    }
    if (stored == null) {
      return GroupThreadItem(
        message: m,
        kind: m.ciphertextRemoved
            ? GroupItemKind.unreadable
            : GroupItemKind.waiting,
      );
    }
    if (stored.expired) return null;
    switch (stored.state) {
      case GroupMessageLocalState.removed:
        return GroupThreadItem(message: m, kind: GroupItemKind.unsent);
      case GroupMessageLocalState.undecryptable:
        return GroupThreadItem(message: m, kind: GroupItemKind.unreadable);
      case GroupMessageLocalState.visible:
        final d = decodeMessageContentLenient(stored.content!);
        return GroupThreadItem(
          message: m,
          kind: d.unknownType ? GroupItemKind.needsUpdate : GroupItemKind.text,
          text: d.text,
          edited: stored.editedAtMicros != null,
          unverified: stored.check != 'ok',
          replyToMessageId: d.replyToMessageId,
          attachment: d.attachment,
          forwarded: d.forwarded,
          expiresAt: stored.expiresAtMicros == null
              ? null
              : DateTime.fromMicrosecondsSinceEpoch(
                  stored.expiresAtMicros!,
                  isUtc: true,
                ),
        );
    }
  }

  /// Sends [text] to [group] (encrypted when the group is).
  Future<bool> send(pb.Group group, String text, {String replyTo = ''}) async {
    if (group.encryption == GroupEncryption.GROUP_ENCRYPTION_MLS) {
      if (await _queues(group.id)) {
        return _queue(
          group.id,
          (crypto, id) =>
              crypto.queueText(group.id, id, text, replyTo: replyTo),
        );
      }
      final crypto = _requireCrypto();
      await crypto.sendText(group.id, text, replyTo: replyTo);
      // After a send, as one-to-one chats: the leaf renewal when due.
      unawaited(
        crypto.selfUpdateIfDue(group.id).then((_) {}, onError: (Object _) {}),
      );
      return false;
    }
    _refusePlaintext(GroupCryptoFailure.encryptionRequired);
    await _repo.sendPlain(
      idempotencyKey: await _newKey(),
      groupId: group.id,
      text: text,
    );
    return false;
  }

  Future<bool> edit(pb.Group group, String messageId, String text) async {
    if (group.encryption == GroupEncryption.GROUP_ENCRYPTION_MLS) {
      if (await _queues(group.id)) {
        return _queue(
          group.id,
          (crypto, id) => crypto.queueEdit(group.id, id, messageId, text),
        );
      }
      await _requireCrypto().sendEdit(group.id, messageId, text);
      return false;
    }
    _refusePlaintext(GroupCryptoFailure.encryptionRequired);
    await _repo.editPlain(
      idempotencyKey: await _newKey(),
      groupId: group.id,
      messageId: messageId,
      text: text,
    );
    return false;
  }

  Future<void> unsend(pb.Group group, String messageId) async => _repo.unsend(
    idempotencyKey: await _newKey(),
    groupId: group.id,
    messageId: messageId,
  );

  /// Messages of [groupId] deleted for this person only, on this device.
  Future<Set<String>> hiddenMessages(String groupId) async =>
      await _hidden?.of(groupId) ?? const {};

  /// "Delete for me": hidden on this device for good, also when a refresh
  /// brings it back, and the text an encrypted group's message has here is
  /// wiped. No server call.
  Future<void> deleteForMe(pb.Group group, String messageId) async {
    await _hidden?.add(group.id, messageId);
    if (group.encryption == GroupEncryption.GROUP_ENCRYPTION_MLS) {
      await _crypto?.deleteForMe(group.id, messageId);
    }
  }

  Future<void> markRead(String groupId) => _repo.markRead(groupId);

  /// The exact decrypted bytes of [messageId] in an encrypted [group], for a
  /// report the sender's commitment can verify: as first received, with every
  /// edit beside them. Null for a plaintext group
  /// (the server holds the text itself), without the vault, or when this
  /// device holds no readable copy. Read from the local store only.
  Future<MessageDisclosure?> reportPayload(
    pb.Group group,
    String messageId,
  ) async {
    final crypto = _crypto;
    if (group.encryption != GroupEncryption.GROUP_ENCRYPTION_MLS ||
        crypto == null) {
      return null;
    }
    final stored = await crypto.stored(group.id, messageId);
    final content = stored?.originalContent ?? stored?.content;
    if (stored == null ||
        stored.state != GroupMessageLocalState.visible ||
        content == null ||
        content.isEmpty ||
        content.length > kMaxDisclosedBytes) {
      return null;
    }
    return MessageDisclosure(
      content,
      edits: [
        for (final e in await crypto.edits(group.id, messageId))
          DisclosedEdit(e.messageId, e.content),
      ],
    );
  }

  /// The group's disappearing-messages timer on this device (encrypted
  /// groups; 0 for a plaintext one).
  Future<int> disappearingTimer(pb.Group group) async =>
      group.encryption == GroupEncryption.GROUP_ENCRYPTION_MLS
      ? await _requireCrypto().timerWithQueued(group.id)
      : 0;

  /// Sets the timer for everyone (encrypted groups only: the timer travels
  /// inside the encryption).
  Future<bool> setDisappearingTimer(pb.Group group, int ttlSeconds) async {
    if (group.encryption != GroupEncryption.GROUP_ENCRYPTION_MLS) {
      throw const GroupCryptoException(GroupCryptoFailure.unavailable);
    }
    if (await _queues(group.id)) {
      return _queue(
        group.id,
        (crypto, id) => crypto.queueTimer(group.id, id, ttlSeconds),
      );
    }
    await _requireCrypto().setDisappearingTimer(group.id, ttlSeconds);
    return false;
  }

  // ---------------------------------------------------------------- outbox

  Future<bool> _queues(String groupId) async {
    final crypto = _requireCrypto();
    if (_outboxOn()) return true;
    try {
      return (await crypto.outbox(groupId)).rows.isNotEmpty;
    } on Object {
      return false; // no vault: the send itself says so
    }
  }

  /// Saves an uploaded photo's message in the outbox of the encrypted group
  /// [groupId] under [localId] and sends what waits there. Always through the
  /// outbox: the write that puts it there ends the photo's own send, so it
  /// goes out once whatever stops in between.
  Future<void> sendMedia(
    String groupId,
    String localId,
    pb.MessageAttachment attachment, {
    bool forwarded = false,
    String caption = '',
    String replyTo = '',
  }) => _queue(
    groupId,
    (crypto, id) => crypto.queueText(
      groupId,
      id,
      caption,
      replyTo: replyTo,
      attachment: attachment,
      forwarded: forwarded,
    ),
    localId: localId,
  );

  Future<bool> _queue(
    String groupId,
    Future<void> Function(GroupCrypto crypto, String localId) store, {
    String? localId,
  }) async {
    try {
      await store(_requireCrypto(), localId ?? await _newKey());
    } on StateError {
      throw const GroupCryptoException(GroupCryptoFailure.unavailable);
    }
    _drainTries.remove(groupId);
    unawaited(drain(groupId));
    return true;
  }

  /// Every change of an outbox ([queue] reads it).
  Stream<GroupOutboxEvent> get outboxEvents =>
      _crypto?.outboxEvents ?? const Stream.empty();

  /// What waits in [groupId]. Empty when the vault cannot be read.
  Future<GroupQueue> queue(String groupId) async {
    final crypto = _crypto;
    if (crypto == null) return const GroupQueue();
    final GroupOutboxRead read;
    try {
      read = await crypto.outbox(groupId);
    } on Object {
      return const GroupQueue();
    }
    final messages = <GroupOutgoing>[];
    final edits = <String, String>{};
    final reactions = <String, String>{};
    final draining = crypto.isDraining(groupId);
    var held = read.held;
    for (final r in read.rows) {
      final d = decodeMessageContentLenient(r.content);
      if (d.edit case final edit?) {
        edits[edit.targetMessageId] = edit.newText;
      } else if (d.reaction case final reaction?) {
        reactions[reaction.targetMessageId] = reaction.remove
            ? ''
            : reaction.emoji;
      } else if (d.pin == null && groupTimerChangeOf(r.content) == null) {
        final failed = r.lastError != null;
        // Gone or not a member: there is nobody left to send it to.
        final final_ = r.lastError == 'NotFoundException';
        messages.add(
          GroupOutgoing(
            localId: r.localId,
            text: d.text,
            attachment: d.attachment,
            forwarded: d.forwarded,
            replyToMessageId: d.replyToMessageId,
            at: DateTime.fromMicrosecondsSinceEpoch(
              r.createdAtMicros,
              isUtc: true,
            ),
            progress: failed
                ? SendProgress.notSent
                : draining && !held
                ? SendProgress.sending
                : SendProgress.waiting,
            problem: !failed
                ? SendProblem.none
                : final_
                ? SendProblem.refused
                : SendProblem.retryable,
            error: crypto.sendErrorOf(r.localId),
          ),
        );
        held = held || failed;
      }
    }
    return GroupQueue(
      messages: messages,
      edits: edits,
      reactions: reactions,
      unreadable: [
        for (final r in read.unreadable)
          (handle: _handle(r.key), aside: r.aside),
      ],
    );
  }

  /// A row's key is what the server knows it by: screens hold a handle.
  final Map<String, String> _handleOf = {};
  final Map<String, String> _keyOf = {};
  String _handle(String key) => _handleOf.putIfAbsent(key, () {
    final handle = 'unreadable-${_handleOf.length}';
    _keyOf[handle] = key;
    return handle;
  });

  /// [sent] as a row of the thread, or null when the feed leaves it out.
  Future<GroupThreadItem?> itemOf(pb.GroupMessage sent) async =>
      (await _items(sent.groupId, [sent], true, null)).firstOrNull;

  Future<void> retryQueued(String groupId, String localId) async {
    await _requireCrypto().retryQueued(groupId, localId);
    _drainTries.remove(groupId);
    unawaited(drain(groupId));
  }

  Future<UnsentDiscard> discardQueued(String groupId, String localId) async {
    final done = await _requireCrypto().discardQueued(groupId, localId);
    // What it held goes out.
    if (done == UnsentDiscard.discarded) unawaited(drain(groupId));
    return done;
  }

  Future<bool> deleteUnreadable(String groupId, String handle) async {
    final key = _keyOf[handle];
    if (key == null) return false;
    final done = await _requireCrypto().deleteUnreadableQueued(groupId, key);
    if (done) unawaited(drain(groupId));
    return done;
  }

  final Map<String, Timer> _drainTimers = {};
  final Map<String, int> _drainTries = {};

  /// Sends what waits in every group: the vault opened, the network or the
  /// app came back.
  Future<void> drainAll() async {
    final crypto = _crypto;
    if (crypto == null) return;
    _drainTries.clear();
    final List<String> groups;
    try {
      groups = await crypto.outboxGroups();
    } on Object {
      return; // the vault is not open: its next open calls this again
    }
    for (final id in groups) {
      await drain(id);
    }
  }

  /// Sends what waits in [groupId], and again later while something is left
  /// that may still go: when the server said so, else after 30 s and then
  /// twice as long each time, up to 16 minutes. Never throws.
  Future<void> drain(String groupId) async {
    final crypto = _crypto;
    if (crypto == null) return;
    if (crypto.isDraining(groupId)) {
      // It takes the newest rows along, and its caller sees to the rest.
      await crypto.drain(groupId).then((_) {}, onError: (Object _) {});
      return;
    }
    _drainTimers.remove(groupId)?.cancel();
    final session = _session;
    Duration? wait;
    try {
      final done = await crypto.drain(groupId);
      if (session != _session) return;
      if (done.sent > 0) {
        _drainTries.remove(groupId);
        // After a send, as one-to-one chats: the leaf renewal when due.
        unawaited(
          crypto.selfUpdateIfDue(groupId).then((_) {}, onError: (Object _) {}),
        );
      }
      wait = done.retryAfter;
    } on StateError {
      return; // the vault closed: its next open drains
    } on Object catch (e, s) {
      if (session != _session) return;
      _onUnexpectedError?.call(StateError('groupOutbox'), s);
      wait = kGroupOutboxRetry;
    }
    if (wait == null) {
      _drainTries.remove(groupId);
      return;
    }
    var tries = 0;
    if (wait == kGroupOutboxRetry) {
      tries = _drainTries[groupId] ?? 0;
      _drainTries[groupId] = tries < 5 ? tries + 1 : tries;
    }
    _drainTimers.remove(groupId)?.cancel();
    _drainTimers[groupId] = Timer(
      wait * (1 << tries),
      () => unawaited(drain(groupId)),
    );
  }

  /// [queue], and a drain when something waits that no drain or timer has in
  /// hand (a group joined again, a vault that was closed).
  Future<GroupQueue> _queueAndDrain(String groupId) async {
    final now = await queue(groupId);
    if ((now.messages.isNotEmpty ||
            now.edits.isNotEmpty ||
            now.reactions.isNotEmpty) &&
        !(_crypto?.isDraining(groupId) ?? true) &&
        !_drainTimers.containsKey(groupId)) {
      unawaited(drain(groupId));
    }
    return now;
  }

  /// Starts the encryption of [group] again with new keys (admins, flag
  /// `groups_reset`): see [GroupReset.resetEncryption]. A group another admin
  /// reset meanwhile is not reset twice.
  Future<void> resetEncryption(pb.Group group) => _requireCrypto()
      .resetEncryption(group.id, generation: group.mlsGeneration.toInt());

  /// Creates a group of [memberIds] named [name], about the plan [beaconId]
  /// when it has one; encrypted when [createsEncrypted].
  Future<pb.Group> create({
    required String name,
    required List<String> memberIds,
    String beaconId = '',
  }) async {
    final crypto = _crypto;
    if (crypto != null && _canEncrypt()) {
      return crypto.createGroup(
        name: name,
        memberIds: memberIds,
        beaconId: beaconId,
      );
    }
    _refusePlaintext(GroupCryptoFailure.unavailable);
    return _repo.createGroup(
      pb.CreateGroupRequest(
        idempotencyKey: await _newKey(),
        name: name,
        memberIds: memberIds,
        beaconId: beaconId,
      ),
    );
  }

  Future<pb.Group> addMembers(pb.Group group, List<String> userIds) async {
    if (group.encryption == GroupEncryption.GROUP_ENCRYPTION_MLS) {
      return _requireCrypto().addMembers(group.id, userIds);
    }
    _refusePlaintext(GroupCryptoFailure.encryptionRequired);
    return _repo.addMembers(
      pb.AddGroupMembersRequest(
        idempotencyKey: await _newKey(),
        groupId: group.id,
        memberIds: userIds,
      ),
    );
  }

  Future<pb.Group> removeMember(pb.Group group, String userId) async {
    if (group.encryption == GroupEncryption.GROUP_ENCRYPTION_MLS) {
      return _requireCrypto().removeMember(group.id, userId);
    }
    return _repo.removeMember(
      pb.RemoveGroupMemberRequest(
        idempotencyKey: await _newKey(),
        groupId: group.id,
        userId: userId,
      ),
    );
  }

  Future<void> leave(pb.Group group, {required String ownUserId}) async {
    final crypto = _crypto;
    if (group.encryption == GroupEncryption.GROUP_ENCRYPTION_MLS &&
        crypto != null) {
      await crypto.leave(group.id);
      return;
    }
    await _repo.removeMember(
      pb.RemoveGroupMemberRequest(
        idempotencyKey: await _newKey(),
        groupId: group.id,
        userId: ownUserId,
      ),
    );
  }

  Future<pb.Group> rename(pb.Group group, String name) async =>
      _repo.renameGroup(
        idempotencyKey: await _newKey(),
        groupId: group.id,
        name: name,
      );

  /// Changes the group's settings; a null field is kept. [muted] is the
  /// caller's own setting.
  Future<pb.Group> updateSettings(
    pb.Group group, {
    String? description,
    bool? infoAdminsOnly,
    bool? muted,
    String? beaconId,
    String? avatarMediaId,
  }) async {
    final request = pb.UpdateGroupSettingsRequest(
      idempotencyKey: await _newKey(),
      groupId: group.id,
    );
    if (description != null) request.description = description;
    if (infoAdminsOnly != null) request.infoAdminsOnly = infoAdminsOnly;
    if (muted != null) request.muted = muted;
    if (beaconId != null) request.beaconId = beaconId;
    if (avatarMediaId != null) request.avatarMediaId = avatarMediaId;
    return _repo.updateSettings(request);
  }

  Future<pb.Group> setAdmin(
    pb.Group group,
    String userId, {
    required bool admin,
  }) async => _repo.setAdmin(
    idempotencyKey: await _newKey(),
    groupId: group.id,
    userId: userId,
    admin: admin,
  );

  /// Syncs an encrypted group after a push (welcomes first). Plaintext groups
  /// need nothing: the screen reloads.
  Future<void> onPush(String groupId) async {
    final crypto = _crypto;
    if (crypto == null) return;
    try {
      final session = _session;
      await crypto.joinFromWelcomes();
      if (session != _session || !await crypto.isJoined(groupId)) return;
      if (session == _session) await _sync(crypto, groupId);
      if (session == _session) await _queueAndDrain(groupId);
    } on GroupCryptoException {
      // Not joined or not ready: the next open tries again.
    } on AppException {
      // Offline or refused: the next open tries again.
    }
  }

  GroupCrypto _requireCrypto() {
    final crypto = _crypto;
    if (crypto == null) {
      throw const GroupCryptoException(GroupCryptoFailure.unavailable);
    }
    return crypto;
  }
}
