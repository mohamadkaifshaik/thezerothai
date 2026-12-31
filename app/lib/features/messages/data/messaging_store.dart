import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:fixnum/fixnum.dart' show Int64;

import '../../../core/storage/app_database.dart';
import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../domain/conversation_id.dart';

/// Messages kept per conversation ("the last 200 messages per conversation in drift per uid").
const kMessagesPerConversation = 200;

/// State-table key prefix of a message hidden on this device ("Delete for
/// me"): `hide:<conversationId>:<messageId>`, ids only.
const kHiddenMessageStatePrefix = 'hide:';

/// Whether [m] is a plaintext message whose disappearing time has passed at
/// [now]: it is no longer shown or kept, whatever the server last sent.
bool messageDisappeared(pb.Message m, DateTime now) =>
    m.hasExpiresAt() && !m.expiresAt.toDateTime().isAfter(now);

/// The cached conversations of one folder, newest activity first.
class ConversationsSnapshot {
  const ConversationsSnapshot({
    this.conversations = const [],
    this.sinceToken = '',
    this.olderPageToken = '',
    this.requestCount,
    this.archivedCount = 0,
  });

  final List<pb.Conversation> conversations;
  final String sinceToken;
  final String olderPageToken;

  /// Last known pending message-request count (INBOX only; null = unknown).
  final int? requestCount;

  /// Archived conversations, as last heard (INBOX only).
  final int archivedCount;

  bool get hasMore => olderPageToken.isNotEmpty;
}

/// The cached thread of one conversation: messages newest first, and the
/// conversation header when one was cached.
class ThreadSnapshot {
  const ThreadSnapshot({
    this.messages = const [],
    this.conversation,
    this.sinceToken = '',
    this.olderPageToken = '',
    this.firstPageHeader = false,
  });

  final List<pb.Message> messages;
  final pb.Conversation? conversation;
  final String sinceToken;
  final String olderPageToken;

  /// True only for the snapshot a refresh returns after it APPLIED a first
  /// ListMessages page (a cold open): the header's `unread_count` and `silent`
  /// are then the server's, 0 included. False for a cache read, a
  /// `since` refresh and an older page, whose cached count may be stale.
  final bool firstPageHeader;

  bool get hasMore => olderPageToken.isNotEmpty;

  /// This snapshot, marked as the result of an applied first page.
  ThreadSnapshot asFirstPage() => ThreadSnapshot(
    messages: messages,
    conversation: conversation,
    sinceToken: sinceToken,
    olderPageToken: olderPageToken,
    firstPageHeader: true,
  );
}

/// The cached rows on-device search reads (see [MessagingStore.readSearchCorpus]).
class SearchCorpus {
  const SearchCorpus({this.conversations = const [], this.messages = const {}});

  final List<pb.Conversation> conversations;

  /// Messages per conversation id, newest first.
  final Map<String, List<pb.Message>> messages;
}

/// Sort key of a conversation: zero-padded `updated_at` microseconds, then
/// the id (a total order, newest first when sorted descending).
String conversationSortKey(pb.Conversation c) {
  final micros = c.hasUpdatedAt()
      ? c.updatedAt.toDateTime().microsecondsSinceEpoch
      : 0;
  return '${micros.toString().padLeft(20, '0')}|${c.id}';
}

/// The conversation a thread cold open stores: the ListMessages header
/// [fresh] merged into the cached row [cached] instead of overwriting it.
///
/// ListMessages carries identity, peer, state, folder and `can_reply`; it does
/// not carry the caller's `last_message` or `updated_at`, which
/// ListConversations owns. So the header wins for what it carries, and the
/// cached entry is kept for what it omits. The sort key follows `updated_at`,
/// so keeping it keeps the row where the Inbox put it.
///
/// `unread_count` and `silent` depend on the page kind. The
/// FIRST page ([firstPage] true) carries the caller's entry, so both are taken
/// as they are, including 0 and false: a 0 means the thread was read on
/// another device. A `since` or older page leaves them unset, and a proto3
/// scalar cannot say "omitted" apart from zero, so with [firstPage] false the
/// cached values stay exactly as before (a header count above 0 or `silent`
/// true still wins). The caller says which page it applied; it is never guessed
/// from the value.
pb.Conversation mergeThreadHeader(
  pb.Conversation? cached,
  pb.Conversation fresh, {
  required bool firstPage,
}) {
  final merged = fresh.deepCopy();
  if (cached == null) return merged;
  if (merged.kind == ConversationKind.CONVERSATION_KIND_UNSPECIFIED) {
    merged.kind = cached.kind;
  }
  if (merged.state == ConversationState.CONVERSATION_STATE_UNSPECIFIED) {
    merged.state = cached.state;
  }
  if (merged.folder == Folder.FOLDER_UNSPECIFIED) merged.folder = cached.folder;
  if (!merged.hasLastMessage() && cached.hasLastMessage()) {
    merged.lastMessage = cached.lastMessage;
  }
  // Known window (#459 review): a first-page 0 is authoritative EXCEPT within
  // 60 s of an Accept on another server instance. There the instance's cached
  // conversation copy can still point at the requests folder, the entry read
  // misses and the server answers 0. Effect: the Messages badge can drop for
  // one conversation that is still unread and the mark-read is skipped. It
  // self-corrects at the next GetMe or Inbox first page. No client heuristic
  // on purpose: 0 is taken as it is.
  if (!firstPage) {
    if (merged.unreadCount == Int64.ZERO) {
      merged.unreadCount = cached.unreadCount;
    }
    if (!merged.silent && cached.silent) merged.silent = true;
  }
  if (!merged.hasUpdatedAt() && cached.hasUpdatedAt()) {
    merged.updatedAt = cached.updatedAt;
  }
  if (!merged.hasSettings() && cached.hasSettings()) {
    merged.settings = cached.settings;
  }
  return merged;
}

/// Sort key of a message: zero-padded `created_at` microseconds, then the id.
String messageSortKey(pb.Message m) {
  final micros = m.hasCreatedAt()
      ? m.createdAt.toDateTime().microsecondsSinceEpoch
      : 0;
  return '${micros.toString().padLeft(20, '0')}|${m.id}';
}

String _folderStateKey(Folder folder) => switch (folder) {
  Folder.FOLDER_REQUESTS => 'requests',
  Folder.FOLDER_ARCHIVED => 'archived',
  _ => 'inbox',
};

String _threadStateKey(String conversationId) => 'thread:$conversationId';

/// Persists the direct-message inbox, requests and threads in drift and
/// implements every merge rule in one place (one transaction per method).
/// Mirrors `NotificationsStore`: every write takes the session it started
/// under and is dropped when the epoch ended since, so an in-flight response
/// of a signed-out user never lands in the next user's cache (the
/// privacy rule). Nothing here logs; message text never leaves the
/// database.
class MessagingStore {
  MessagingStore(this._db);

  final AppDatabase _db;

  int get session => _db.sessionEpoch.cacheValue;

  Future<T?> _tx<T>(int session, Future<T> Function() body) {
    return _db.transaction<T?>(() async {
      if (!_db.sessionEpoch.allowsCache(session)) return null;
      return body();
    });
  }

  // --- conversations -------------------------------------------------------

  /// The rows of [folder], newest first. An archived conversation is an INBOX
  /// row with `settings.archived`: the archive is those rows, and the inbox
  /// still has them (the encryption work reads every chat there); the list
  /// leaves them out.
  Future<ConversationsSnapshot> readConversations(Folder folder) async {
    final archive = folder == Folder.FOLDER_ARCHIVED;
    final stored = archive ? Folder.FOLDER_INBOX : folder;
    final rows =
        await (_db.select(_db.conversationEntries)
              ..where((t) => t.folder.equals(stored.value))
              ..orderBy([(t) => OrderingTerm.desc(t.sortKey)]))
            .get();
    final items = <pb.Conversation>[];
    final undecodable = <String>[];
    final everEncrypted = await _everEncryptedIds();
    for (final row in rows) {
      try {
        final c = pb.Conversation.fromBuffer(row.payload);
        if (archive && !c.settings.archived) continue;
        items.add(everEncrypted.contains(c.id) ? _asEncrypted(c) : c);
      } catch (_) {
        undecodable.add(row.conversationId);
      }
    }
    if (undecodable.isNotEmpty) {
      await (_db.delete(
        _db.conversationEntries,
      )..where((t) => t.conversationId.isIn(undecodable))).go();
    }
    final state = await _state(_folderStateKey(folder));
    return ConversationsSnapshot(
      conversations: items,
      sinceToken: state?.sinceToken ?? '',
      olderPageToken: state?.olderPageToken ?? '',
      requestCount: folder == Folder.FOLDER_INBOX ? state?.requestCount : null,
      archivedCount: folder == Folder.FOLDER_INBOX
          ? (await _state(_folderStateKey(Folder.FOLDER_ARCHIVED)))
                    ?.requestCount ??
                0
          : 0,
    );
  }

  /// Whether any conversation, in either folder, is cached (a LIMIT 1
  /// query; the cache is the signed-in user's own, see
  /// `AppDatabase.claimCacheFor`).
  Future<bool> hasConversations() async {
    final row = await (_db.select(
      _db.conversationEntries,
    )..limit(1)).getSingleOrNull();
    return row != null;
  }

  /// The cached conversation [id], whichever folder it is in.
  Future<pb.Conversation?> conversation(String id) async {
    final row = await (_db.select(
      _db.conversationEntries,
    )..where((t) => t.conversationId.equals(id))).getSingleOrNull();
    if (row == null) return null;
    pb.Conversation c;
    try {
      c = pb.Conversation.fromBuffer(row.payload);
    } catch (_) {
      return null;
    }
    return await isEverEncrypted(id) ? _asEncrypted(c) : c;
  }

  // --- the ever-encrypted set ----------------------------------------------
  //
  // One small row per conversation id in the state table, keyed
  // `enc:<conversationId>`: ids only, never content (R14), and only ids of
  // the conversation-id shape ([isConversationId]), so a server cannot fill
  // the table with rows of its choosing. It is the authority for "this
  // conversation was ever encrypted": no server answer removes it (not a cold
  // open, a since refresh, a NONE row, an accept NOT_FOUND), and neither does
  // the user's delete-for-me (D2, owner approved 2026-11-20: the
  // conversation id is fixed per pair, and the vault keeps its own record
  // through delete-for-me, so the two must agree). Only the account-wide
  // cache clear (`AppDatabase.clearAll`, sign-out) removes it.
  //
  // Read overlay: [conversation], [conversationWithPeer] and
  // [readConversations] show a marked conversation's row with
  // `lastMessage.encrypted` set and an empty snippet. The stored row is not
  // rewritten by a read; but the read-modify-write helpers
  // ([markConversationRead], [markConversationAccepted],
  // [markConversationReadOnly]) read through [conversation] and write the
  // overlaid copy back, which only ever moves a row toward encrypted.
  //
  // Known window (D9): a list refresh in flight that read the mark before a
  // sign-out-time clear ([AppDatabase.clearAll]) can write it back with its
  // own write (that write is guarded by the session it started under, like
  // every write here). Since delete-for-me keeps the mark (D2), this no
  // longer concerns delete-for-me.

  String _everEncryptedKey(String id) => '$kEverEncryptedStatePrefix$id';

  /// Whether [id] was ever recorded as encrypted on this device.
  Future<bool> isEverEncrypted(String id) async =>
      isConversationId(id) && await _state(_everEncryptedKey(id)) != null;

  Future<Set<String>> _everEncryptedIds() async {
    final rows = await (_db.select(
      _db.messagingStateEntries,
    )..where((t) => t.stateKey.like('$kEverEncryptedStatePrefix%'))).get();
    return {
      for (final r in rows)
        r.stateKey.substring(kEverEncryptedStatePrefix.length),
    };
  }

  /// Which of [ids] are in the ever-encrypted set: ONE select, whatever the
  /// number of ids (none for an empty [ids]).
  Future<Set<String>> everEncryptedAmong(Iterable<String> ids) async {
    final keys = {
      for (final id in ids)
        if (isConversationId(id)) _everEncryptedKey(id),
    };
    if (keys.isEmpty) return const {};
    final rows = await (_db.select(
      _db.messagingStateEntries,
    )..where((t) => t.stateKey.isIn(keys))).get();
    return {
      for (final r in rows)
        r.stateKey.substring(kEverEncryptedStatePrefix.length),
    };
  }

  /// The cached rows of [ids] AS STORED (no ever-encrypted overlay), by id:
  /// ONE select, whatever the number of ids (none for an empty [ids]). An
  /// undecodable row is left out (the next read of its folder drops it).
  Future<Map<String, pb.Conversation>> storedConversations(
    Iterable<String> ids,
  ) async {
    final wanted = {
      for (final id in ids)
        if (id.isNotEmpty) id,
    };
    if (wanted.isEmpty) return const {};
    final rows = await (_db.select(
      _db.conversationEntries,
    )..where((t) => t.conversationId.isIn(wanted))).get();
    final out = <String, pb.Conversation>{};
    for (final row in rows) {
      try {
        out[row.conversationId] = pb.Conversation.fromBuffer(row.payload);
      } catch (_) {
        // Dropped by the next read of its folder.
      }
    }
    return out;
  }

  /// Records [ids] as ever encrypted (idempotent); an id that is not of the
  /// conversation-id shape is ignored. Returns the ids of [ids] that are now
  /// in the set; empty when the write was dropped because [session] ended,
  /// like every cache write.
  Future<Set<String>> markEverEncrypted(
    Iterable<String> ids, {
    required int session,
  }) async {
    return await _tx(session, () => _putEverEncrypted(ids)) ?? const {};
  }

  Future<Set<String>> _putEverEncrypted(Iterable<String> ids) async {
    final recorded = <String>{};
    for (final id in ids) {
      if (!isConversationId(id) || !recorded.add(id)) continue;
      await _db
          .into(_db.messagingStateEntries)
          .insert(
            MessagingStateEntriesCompanion.insert(
              stateKey: _everEncryptedKey(id),
              updatedAt: DateTime.now(),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
    return recorded;
  }

  /// [c] as an encrypted conversation's row: the marker set and the snippet
  /// empty (a copy; the preview's other fields stay; the stored row is not
  /// touched).
  pb.Conversation _asEncrypted(pb.Conversation c) {
    if (c.lastMessage.encrypted && c.lastMessage.snippet.isEmpty) return c;
    return c.deepCopy()
      ..lastMessage = (c.lastMessage.deepCopy()
        ..encrypted = true
        ..snippet = '');
  }

  /// Replaces [folder] with a first page (no tokens sent).
  /// The cached conversation with [peerUserId], whichever folder it is in
  /// ("open the existing one, never a duplicate"). The cache is the
  /// inbox and requests pages only, so this is a scan of at most a few dozen
  /// rows; the newest activity wins if two entries ever named the same peer.
  Future<pb.Conversation?> conversationWithPeer(String peerUserId) async {
    if (peerUserId.isEmpty) return null;
    final rows = await (_db.select(
      _db.conversationEntries,
    )..orderBy([(t) => OrderingTerm.desc(t.sortKey)])).get();
    for (final row in rows) {
      pb.Conversation c;
      try {
        c = pb.Conversation.fromBuffer(row.payload);
      } catch (_) {
        // An undecodable row is dropped by the next read of its folder.
        continue;
      }
      if (c.peer.userId != peerUserId) continue;
      // The same overlay as [conversation]: a marked conversation reads as
      // encrypted whatever the stored row says.
      return await isEverEncrypted(c.id) ? _asEncrypted(c) : c;
    }
    return null;
  }

  Future<void> applyConversationsColdOpen(
    Folder folder, {
    required List<pb.Conversation> items,
    required String sinceToken,
    required String nextPageToken,
    required int session,
    int? requestCount,
    Iterable<String> encryptedIds = const [],
  }) {
    return _tx(session, () async {
      await _putEverEncrypted(encryptedIds);
      await (_db.delete(
        _db.conversationEntries,
      )..where((t) => t.folder.equals(folder.value))).go();
      await _upsertConversations(_validConversations(items), folder);
      await _saveState(
        _folderStateKey(folder),
        sinceToken: sinceToken,
        olderPageToken: nextPageToken,
        replaceOlder: true,
        requestCount: requestCount,
      );
    });
  }

  /// Bumped by every local request-count change, so a refresh that was sent
  /// before it does not write its older count over it.
  int _requestCountGeneration = 0;

  int get requestCountGeneration => _requestCountGeneration;

  /// Merges a `since_token` refresh by conversation id (a conversation that
  /// moved folder is rewritten in place).
  Future<void> applyConversationsRefresh(
    Folder folder, {
    required List<pb.Conversation> items,
    required String sinceToken,
    required int session,
    int? requestCount,
    int? requestCountGeneration,
    Iterable<String> encryptedIds = const [],
  }) {
    return _tx(session, () async {
      await _putEverEncrypted(encryptedIds);
      await _upsertConversations(_validConversations(items), folder);
      // An Accept or Delete since the refresh was sent already moved the local
      // count; the answer predates it, so keep the local value (rows and token
      // are still applied).
      final stale =
          requestCountGeneration != null &&
          requestCountGeneration != _requestCountGeneration;
      await _saveState(
        _folderStateKey(folder),
        sinceToken: sinceToken,
        requestCount: stale ? null : requestCount,
      );
    });
  }

  /// Merges a scroll-down page into the tail of [folder].
  Future<void> applyConversationsOlder(
    Folder folder, {
    required List<pb.Conversation> items,
    required String nextPageToken,
    required int session,
    Iterable<String> encryptedIds = const [],
  }) {
    return _tx(session, () async {
      await _putEverEncrypted(encryptedIds);
      await _upsertConversations(_validConversations(items), folder);
      await _saveState(
        _folderStateKey(folder),
        olderPageToken: nextPageToken,
        replaceOlder: true,
      );
    });
  }

  /// Drops the stored `since_token` of [folder] (the server rejected it).
  Future<void> clearConversationsSince(Folder folder, {required int session}) =>
      _tx(
        session,
        () => _saveState(
          _folderStateKey(folder),
          sinceToken: '',
          replaceSince: true,
        ),
      );

  /// Adds [delta] to the stored request count, floor 0 (an accepted or
  /// deleted request). No-op while the count is unknown (null).
  Future<void> adjustRequestCount(int delta, {required int session}) {
    _requestCountGeneration++;
    return _tx(session, () async {
      final old = (await _state('inbox'))?.requestCount;
      if (old == null) return;
      await _saveState('inbox', requestCount: math.max(0, old + delta));
    });
  }

  /// Sets the caller's unread count of [id] to 0 (after MarkConversationRead).
  Future<void> markConversationRead(String id, {required int session}) {
    return _tx(session, () async {
      final c = await conversation(id);
      if (c == null || c.unreadCount == 0) return;
      await _putConversation(c.deepCopy()..unreadCount = Int64.ZERO);
    });
  }

  /// How many conversations the server says are archived.
  Future<void> setArchivedCount(int count, {required int session}) => _tx(
    session,
    () => _saveState(
      _folderStateKey(Folder.FOLDER_ARCHIVED),
      requestCount: math.max(0, count),
    ),
  );

  /// Stores the caller's own [settings] of the cached conversation [id], and
  /// counts it in or out of the archive.
  Future<void> setChatSettings(
    String id,
    pb.ChatSettings settings, {
    required int session,
  }) {
    return _tx(session, () async {
      final c = await conversation(id);
      if (c == null) return;
      if (c.settings.archived != settings.archived) {
        final key = _folderStateKey(Folder.FOLDER_ARCHIVED);
        final count = (await _state(key))?.requestCount ?? 0;
        await _saveState(
          key,
          requestCount: math.max(0, count + (settings.archived ? 1 : -1)),
        );
      }
      await _putConversation(c.deepCopy()..settings = settings);
    });
  }

  /// Moves [id] to the inbox as ACCEPTED (after AcceptMessageRequest).
  Future<void> markConversationAccepted(String id, {required int session}) {
    return _tx(session, () async {
      final c = await conversation(id);
      if (c == null) return;
      await _putConversation(
        c.deepCopy()
          ..state = ConversationState.CONVERSATION_STATE_ACCEPTED
          ..folder = Folder.FOLDER_INBOX,
      );
    });
  }

  /// Removes only [id]'s row from the cached lists; its messages and thread
  /// state stay (a blocked requester's open thread keeps working).
  /// Unguarded on purpose: removing rows can never leak data.
  Future<void> removeConversationEntry(String id) {
    return (_db.delete(
      _db.conversationEntries,
    )..where((t) => t.conversationId.equals(id))).go();
  }

  /// Removes [id] and everything cached for it (after DeleteConversation, or
  /// an Accept NOT_FOUND) EXCEPT its ever-encrypted mark, which only the
  /// account-wide clear removes (D2, owner approved 2026-11-20).
  /// Unguarded on purpose: removing rows can never leak data.
  Future<void> removeConversation(String id) {
    return _db.transaction(() async {
      await (_db.delete(
        _db.conversationEntries,
      )..where((t) => t.conversationId.equals(id))).go();
      await (_db.delete(
        _db.messageEntries,
      )..where((t) => t.conversationId.equals(id))).go();
      await (_db.delete(
        _db.messagingStateEntries,
      )..where((t) => t.stateKey.equals(_threadStateKey(id)))).go();
    });
  }

  // --- message controls ----------------------------------------------------

  String _hiddenKey(String conversationId, String messageId) =>
      '$kHiddenMessageStatePrefix$conversationId:$messageId';

  /// Delete-for-me of one cached message: a marker row (ids only) that
  /// [readThread] honours, so a refresh that brings the message back never
  /// shows it again. Dropped when the session ended, like every cache write.
  Future<void> hideMessage(
    String conversationId,
    String messageId, {
    required int session,
  }) => _tx(session, () async {
    await _db
        .into(_db.messagingStateEntries)
        .insert(
          MessagingStateEntriesCompanion.insert(
            stateKey: _hiddenKey(conversationId, messageId),
            updatedAt: DateTime.now(),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    await (_db.delete(_db.messageEntries)..where(
          (t) =>
              t.conversationId.equals(conversationId) &
              t.messageId.equals(messageId),
        ))
        .go();
  });

  Future<Set<String>> hiddenMessages(String chatId) => _hiddenIds(chatId);

  Future<Set<String>> _hiddenIds(String conversationId) async {
    final skip = _hiddenKey(conversationId, '').length;
    return {
      for (final key in await _hiddenKeys(conversationId)) key.substring(skip),
    };
  }

  /// The [_hiddenKey] of every message hidden for me in [conversationId], or
  /// in every conversation.
  Future<Set<String>> _hiddenKeys(String? conversationId) async {
    final prefix = conversationId == null
        ? kHiddenMessageStatePrefix
        : _hiddenKey(conversationId, '');
    final rows = await (_db.select(
      _db.messagingStateEntries,
    )..where((t) => t.stateKey.like('$prefix%'))).get();
    return {for (final r in rows) r.stateKey};
  }

  /// Writes the disappearing-messages timer onto the cached header of
  /// [conversationId] (no row: nothing to update).
  Future<void> setConversationTimer(
    String conversationId,
    int ttlSeconds, {
    required int session,
  }) => _tx(session, () async {
    final cached = await conversation(conversationId);
    if (cached == null) return;
    await _putConversation(
      cached.deepCopy()..messageTtlSeconds = Int64(ttlSeconds),
    );
  });

  // --- threads -------------------------------------------------------------

  /// The cached thread, newest first, without the messages hidden for me and
  /// without those whose disappearing time ([pb.Message.expiresAt]) passed:
  /// those rows are deleted from the cache as they are read.
  Future<ThreadSnapshot> readThread(String conversationId) async {
    final rows =
        await (_db.select(_db.messageEntries)
              ..where((t) => t.conversationId.equals(conversationId))
              ..orderBy([(t) => OrderingTerm.desc(t.sortKey)]))
            .get();
    final messages = <pb.Message>[];
    final dropped = <String>[];
    final hidden = await _hiddenIds(conversationId);
    final now = DateTime.now().toUtc();
    for (final row in rows) {
      if (hidden.contains(row.messageId)) continue;
      try {
        final m = pb.Message.fromBuffer(row.payload);
        if (messageDisappeared(m, now)) {
          dropped.add(row.messageId);
          continue;
        }
        messages.add(m);
      } catch (_) {
        dropped.add(row.messageId);
      }
    }
    if (dropped.isNotEmpty) {
      await (_db.delete(_db.messageEntries)..where(
            (t) =>
                t.conversationId.equals(conversationId) &
                t.messageId.isIn(dropped),
          ))
          .go();
    }
    final state = await _state(_threadStateKey(conversationId));
    return ThreadSnapshot(
      messages: messages,
      conversation: await conversation(conversationId),
      sinceToken: state?.sinceToken ?? '',
      olderPageToken: state?.olderPageToken ?? '',
    );
  }

  /// Replaces the thread with a first page. Returns how many of [items] were
  /// not cached before; null when the write was dropped (session ended).
  Future<int?> applyThreadColdOpen(
    String conversationId, {
    required List<pb.Message> items,
    required pb.Conversation? conversation,
    required String sinceToken,
    required String nextPageToken,
    required int session,
    Iterable<String> encryptedIds = const [],
  }) {
    return _tx(session, () async {
      await _putEverEncrypted(encryptedIds);
      // Read before the delete below: the cached text of a purged row must
      // survive the replace.
      final valid = await _keepCachedText(
        conversationId,
        _validMessages(items),
      );
      final known = await _knownIds(conversationId);
      await (_db.delete(
        _db.messageEntries,
      )..where((t) => t.conversationId.equals(conversationId))).go();
      await _upsertMessages(conversationId, valid);
      if (valid.isNotEmpty && nextPageToken.isNotEmpty) {
        await _setPageToken(conversationId, valid.last.id, nextPageToken);
      }
      if (conversation != null && conversation.id.isNotEmpty) {
        // Merged, not overwritten: the header omits the preview and sort key,
        // which the cached Inbox row holds. This is always a first page, so
        // its unread_count and silent are the server's, 0 included.
        await _putConversation(
          mergeThreadHeader(
            await this.conversation(conversation.id),
            conversation,
            firstPage: true,
          ),
        );
      }
      await _saveState(
        _threadStateKey(conversationId),
        sinceToken: sinceToken,
        olderPageToken: nextPageToken,
        replaceOlder: true,
      );
      await _trim(conversationId);
      return valid.where((m) => !known.contains(m.id)).length;
    });
  }

  /// Merges a `since_token` refresh (and the pages that filled its gap) by
  /// message id: a duplicate id replaces the old row, never adds a second.
  /// Returns how many ids were not cached before; null when dropped.
  Future<int?> applyThreadRefresh(
    String conversationId, {
    required List<pb.Message> items,
    required String sinceToken,
    required int session,
    Iterable<String> encryptedIds = const [],
  }) {
    return _tx(session, () async {
      await _putEverEncrypted(encryptedIds);
      final valid = await _keepCachedText(
        conversationId,
        _validMessages(items),
      );
      final known = await _knownIds(conversationId);
      await _upsertMessages(conversationId, valid);
      await _saveState(_threadStateKey(conversationId), sinceToken: sinceToken);
      await _trim(conversationId);
      return valid.where((m) => !known.contains(m.id)).length;
    });
  }

  /// Merges a scroll-down page into the tail of the thread.
  Future<void> applyThreadOlder(
    String conversationId, {
    required List<pb.Message> items,
    required String nextPageToken,
    required int session,
    Iterable<String> encryptedIds = const [],
  }) {
    return _tx(session, () async {
      await _putEverEncrypted(encryptedIds);
      final valid = await _keepCachedText(
        conversationId,
        _validMessages(items),
      );
      await _upsertMessages(conversationId, valid);
      if (valid.isNotEmpty && nextPageToken.isNotEmpty) {
        await _setPageToken(conversationId, valid.last.id, nextPageToken);
      }
      await _saveState(
        _threadStateKey(conversationId),
        olderPageToken: nextPageToken,
        replaceOlder: true,
      );
      await _trim(conversationId);
    });
  }

  /// Drops the stored `since_token` of a thread (the server rejected it).
  Future<void> clearThreadSince(String conversationId, {required int session}) {
    return _tx(
      session,
      () => _saveState(
        _threadStateKey(conversationId),
        sinceToken: '',
        replaceSince: true,
      ),
    );
  }

  /// Stores a message the caller just sent, and the conversation it landed in.
  Future<void> applySent(
    pb.Message message,
    pb.Conversation? conversation, {
    required int session,
    Iterable<String> encryptedIds = const [],
  }) {
    return _tx(session, () async {
      await _putEverEncrypted(encryptedIds);
      final conversationId = message.conversationId.isNotEmpty
          ? message.conversationId
          : conversation?.id ?? '';
      if (conversationId.isEmpty || message.id.isEmpty) return;
      await _upsertMessages(
        conversationId,
        await _keepCachedText(conversationId, [message]),
      );
      if (conversation != null && conversation.id.isNotEmpty) {
        // A send answer carries no settings; sending brings the chat back from
        // the archive.
        final cached = conversation.hasSettings()
            ? null
            : await this.conversation(conversation.id);
        await _putConversation(
          cached != null && cached.hasSettings()
              ? (conversation.deepCopy()
                  ..settings = (cached.settings.deepCopy()..archived = false))
              : conversation,
        );
      }
      await _trim(conversationId);
    });
  }

  // --- search --------------------------------------------------------------

  /// What on-device message search reads: the cached conversation headers
  /// (all, or just [conversationId]) and the cached messages of those
  /// conversations. A message whose header is not cached is not returned (its
  /// block state cannot be checked), nor is one the thread no longer shows:
  /// hidden for me, or past its disappearing time. Read-only; nothing leaves
  /// the database.
  Future<SearchCorpus> readSearchCorpus({String? conversationId}) async {
    final headerRows =
        await (_db.select(_db.conversationEntries)..where(
              (t) => conversationId == null
                  ? const Constant(true)
                  : t.conversationId.equals(conversationId),
            ))
            .get();
    final conversations = <pb.Conversation>[];
    for (final row in headerRows) {
      try {
        conversations.add(pb.Conversation.fromBuffer(row.payload));
      } catch (_) {
        // Dropped by the next read of its folder.
      }
    }
    if (conversations.isEmpty) return const SearchCorpus();
    final ids = [for (final c in conversations) c.id];
    final rows =
        await (_db.select(_db.messageEntries)
              ..where((t) => t.conversationId.isIn(ids))
              ..orderBy([(t) => OrderingTerm.desc(t.sortKey)]))
            .get();
    final hidden = await _hiddenKeys(conversationId);
    final now = DateTime.now().toUtc();
    final messages = <String, List<pb.Message>>{};
    for (final row in rows) {
      if (hidden.contains(_hiddenKey(row.conversationId, row.messageId))) {
        continue;
      }
      try {
        final m = pb.Message.fromBuffer(row.payload);
        if (messageDisappeared(m, now)) continue;
        messages.putIfAbsent(row.conversationId, () => []).add(m);
      } catch (_) {
        // Dropped by the next read of its thread.
      }
    }
    return SearchCorpus(conversations: conversations, messages: messages);
  }

  /// Marks [id] read-only in the cache (`can_reply` false) after the caller
  /// blocked its peer, so search stops matching it before a refresh.
  Future<void> markConversationReadOnly(String id, {required int session}) {
    return _tx(session, () async {
      final c = await conversation(id);
      if (c == null || !c.canReply) return;
      await _putConversation(c.deepCopy()..canReply = false);
    });
  }

  // --- internals -----------------------------------------------------------

  List<pb.Conversation> _validConversations(List<pb.Conversation> items) {
    final byId = <String, pb.Conversation>{};
    for (final c in items) {
      if (c.id.isNotEmpty) byId[c.id] = c;
    }
    return byId.values.toList();
  }

  /// One entry per id (a later one wins), in the order first seen.
  List<pb.Message> _validMessages(List<pb.Message> items) {
    final byId = <String, pb.Message>{};
    for (final m in items) {
      if (m.id.isNotEmpty) byId[m.id] = m;
    }
    return byId.values.toList();
  }

  /// [items] with the cached text and shared post kept for every visible
  /// `text_removed` row (Plan 6 PR 6-5): the server purged its plaintext and
  /// sends an empty text and no shared post, but a device that holds the text
  /// keeps showing it (the claim is about the server, not the user's device).
  /// The row keeps `text_removed` true, so it stays unreportable. A tombstone
  /// (deleted account, removed) is written as the server sent it: a right to
  /// delete or a takedown never brings cached text back. The same list comes
  /// back when no row needs the cache.
  Future<List<pb.Message>> _keepCachedText(
    String conversationId,
    List<pb.Message> items,
  ) async {
    final purged = {
      for (final m in items)
        if (m.textRemoved && !_isTombstoneState(m.state)) m.id,
    };
    if (purged.isEmpty) return items;
    final rows =
        await (_db.select(_db.messageEntries)..where(
              (t) =>
                  t.conversationId.equals(conversationId) &
                  t.messageId.isIn(purged),
            ))
            .get();
    final cached = <String, pb.Message>{};
    for (final row in rows) {
      try {
        cached[row.messageId] = pb.Message.fromBuffer(row.payload);
      } catch (_) {
        // An undecodable row has nothing to keep; readThread drops it.
      }
    }
    if (cached.isEmpty) return items;
    return [
      for (final m in items)
        if (purged.contains(m.id) && cached[m.id] != null)
          _withCachedText(m, cached[m.id]!)
        else
          m,
    ];
  }

  pb.Message _withCachedText(pb.Message fresh, pb.Message old) {
    final keepText = fresh.text.isEmpty && old.text.isNotEmpty;
    final keepPost = !fresh.hasSharedPost() && old.hasSharedPost();
    if (!keepText && !keepPost) return fresh;
    final merged = fresh.deepCopy();
    if (keepText) merged.text = old.text;
    if (keepPost) merged.sharedPost = old.sharedPost;
    return merged;
  }

  static bool _isTombstoneState(MessageState state) =>
      state == MessageState.MESSAGE_STATE_DELETED_ACCOUNT ||
      state == MessageState.MESSAGE_STATE_REMOVED;

  Future<Set<String>> _knownIds(String conversationId) async {
    final rows = await (_db.select(
      _db.messageEntries,
    )..where((t) => t.conversationId.equals(conversationId))).get();
    return {for (final r in rows) r.messageId};
  }

  Future<CachedMessagingState?> _state(String key) {
    return (_db.select(
      _db.messagingStateEntries,
    )..where((t) => t.stateKey.equals(key))).getSingleOrNull();
  }

  /// A null/empty token leaves the stored one alone unless the matching
  /// `replace*` flag is set (a response without a `since_token` must not
  /// erase the old one).
  Future<void> _saveState(
    String key, {
    String? sinceToken,
    String? olderPageToken,
    bool replaceSince = false,
    bool replaceOlder = false,
    int? requestCount,
  }) async {
    final old = await _state(key);
    final since =
        (sinceToken != null && (sinceToken.isNotEmpty || replaceSince))
        ? sinceToken
        : old?.sinceToken ?? '';
    final older =
        (olderPageToken != null && (olderPageToken.isNotEmpty || replaceOlder))
        ? olderPageToken
        : old?.olderPageToken ?? '';
    await _db
        .into(_db.messagingStateEntries)
        .insertOnConflictUpdate(
          MessagingStateEntriesCompanion.insert(
            stateKey: key,
            sinceToken: Value(since),
            olderPageToken: Value(older),
            requestCount: Value(requestCount ?? old?.requestCount),
            updatedAt: DateTime.now(),
          ),
        );
  }

  Future<void> _upsertConversations(
    List<pb.Conversation> items,
    Folder folder,
  ) async {
    for (final c in items) {
      // The folder of the list asked for decides; an unspecified folder on
      // the wire never moves a row.
      final fixed = c.folder == Folder.FOLDER_UNSPECIFIED
          ? (c.deepCopy()..folder = folder)
          : c;
      await _putConversation(fixed);
    }
  }

  Future<void> _putConversation(pb.Conversation c) {
    return _db
        .into(_db.conversationEntries)
        .insertOnConflictUpdate(
          ConversationEntriesCompanion.insert(
            conversationId: c.id,
            folder: c.folder == Folder.FOLDER_UNSPECIFIED
                ? Folder.FOLDER_INBOX.value
                : c.folder.value,
            sortKey: conversationSortKey(c),
            payload: c.writeToBuffer(),
          ),
        );
  }

  Future<void> _upsertMessages(
    String conversationId,
    List<pb.Message> items,
  ) async {
    for (final m in items) {
      await _db
          .into(_db.messageEntries)
          .insertOnConflictUpdate(
            MessageEntriesCompanion.insert(
              conversationId: conversationId,
              messageId: m.id,
              sortKey: messageSortKey(m),
              payload: m.writeToBuffer(),
            ),
          );
    }
  }

  Future<void> _setPageToken(String conversationId, String id, String token) {
    return (_db.update(_db.messageEntries)..where(
          (t) =>
              t.conversationId.equals(conversationId) & t.messageId.equals(id),
        ))
        .write(MessageEntriesCompanion(pageToken: Value(token)));
  }

  /// Keeps at most [kMessagesPerConversation] newest messages. The cut is
  /// moved up to the deepest row of the kept window that ended a fetched
  /// page, so the stored scroll token still continues exactly below the
  /// oldest kept row; without such a row the newest 200 are kept and the
  /// scroll token is dropped (older history is then reached by reopening the
  /// thread).
  Future<void> _trim(String conversationId) async {
    final rows =
        await (_db.select(_db.messageEntries)
              ..where((t) => t.conversationId.equals(conversationId))
              ..orderBy([(t) => OrderingTerm.desc(t.sortKey)]))
            .get();
    if (rows.length <= kMessagesPerConversation) return;
    var keep = kMessagesPerConversation;
    var token = '';
    for (var i = kMessagesPerConversation - 1; i >= 0; i--) {
      final t = rows[i].pageToken;
      if (t != null && t.isNotEmpty) {
        keep = i + 1;
        token = t;
        break;
      }
    }
    final drop = [for (final r in rows.skip(keep)) r.messageId];
    await (_db.delete(_db.messageEntries)..where(
          (t) =>
              t.conversationId.equals(conversationId) & t.messageId.isIn(drop),
        ))
        .go();
    await _saveState(
      _threadStateKey(conversationId),
      olderPageToken: token,
      replaceOlder: true,
    );
  }
}
