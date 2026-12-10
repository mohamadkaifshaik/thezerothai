import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:connectrpc/connect.dart' as connect;
import 'package:fixnum/fixnum.dart' show Int64;

import '../../../core/crypto/mls_pair.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/rate_limit_hold.dart';
import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../posts/domain/posts_feature_flag.dart' show kFeaturePosts;
import '../domain/conversation_id.dart';
import '../domain/e2ee/pipeline/e2ee_types.dart' show E2eePipelineError;
import '../domain/messaging_feature_flag.dart';
import '../domain/messaging_feature_gate.dart';
import '../domain/thread_poller.dart';
import 'message_outbox.dart';
import 'messaging_store.dart';

/// Pages fetched in a row when the server answers a short or empty page while
/// more rows exist (requests of blocked or muted peers are dropped after the
/// query; the proto says to keep paging, never infer the end from a short
/// page).
const kMessagingEmptyPageRetries = 3;

/// Pages followed to fill the gap of a `since` poll before the thread is
/// reloaded from its first page instead (4 x 50 covers the 200 cached).
const kMaxGapPages = 4;

/// The longest an encrypted-messaging RPC is awaited. A timeout throws
/// `NetworkException('timed out')` and means the outcome is unknown.
const Duration kMlsRpcTimeout = Duration(seconds: 30);

/// A ListConversations answer: the cache after merging it, plus the pending
/// request count the server sends on every INBOX first page and since refresh.
class ConversationsResult {
  const ConversationsResult(this.snapshot, {this.requestCount});

  final ConversationsSnapshot snapshot;

  /// `request_count` of an INBOX first page or since refresh ("Message requests
  /// (N)"); null for every other answer (an older page, REQUESTS), where
  /// the server sends 0 and the stored count is kept.
  final int? requestCount;
}

/// One older page fetched for search and held in memory only.
class OlderSearchPage {
  const OlderSearchPage(this.messages, this.nextPageToken);

  final List<pb.Message> messages;
  final String nextPageToken;
}

/// Talks to `MessagingService` and keeps the inbox, requests and the newest
/// 200 messages per conversation in drift. It is the
/// only caller of the messaging RPCs.
///
/// - `cached*` render from disk with no network call.
/// - [refreshThread] and [refreshConversations] send the stored
///   `since_token` and merge by id; the 5 s settle window means a refresh may
///   return items already held, which replace the old row (one row per id).
///   A token the server rejects (`since_token` / `page_token`) is dropped and
///   exactly one first-page open is sent.
/// - Sends and Accept go through [MessagingFeatureGate.run] (per caller); the
///   other four RPCs through [MessagingFeatureGate.runRead] (not globally
///   off), so a user dropped from the allowlist can still read and clean up.
/// - ListConversations and ListMessages share a read [RateLimitHold]; a
///   RATE_LIMITED answer is recorded there, which also holds
///   [TimerThreadPoller]. Mutations never use it.
/// - Messages carry no sender uid, only `from_self` (D5). Nothing here logs
///   or reports message text.
///
/// Calls are serialized and an identical call already in flight is shared.
class MessagingRepository {
  MessagingRepository({
    required ApiClient apiClient,
    required MessagingStore store,
    required MessagingFeatureGate gate,
    int pageSize = 0,
    RateLimitHold? rateLimitHold,
  }) : _apiClient = apiClient,
       _store = store,
       _gate = gate,
       _pageSize = pageSize,
       _hold = rateLimitHold ?? RateLimitHold();

  final ApiClient _apiClient;
  final MessagingStore _store;
  final MessagingFeatureGate _gate;
  final int _pageSize;
  final RateLimitHold _hold;

  /// Draft text, unsent rows and their idempotency keys per conversation;
  /// outlives thread screens and is emptied by [clearSession].
  final MessageOutbox outbox = MessageOutbox();

  /// Set by bootstrap. Called with the conversation id when a ListMessages or
  /// SendMessage answer shows the conversation is MLS (an encrypted message
  /// was dropped before the cache, or its header says MLS), and when a cached
  /// encrypted marker was kept against a NONE answer. At most once per public
  /// call and conversation, after the cache write. Never carries content.
  void Function(String conversationId)? onEncryptedConversation;

  /// Called after [acceptMessageRequest] succeeded (the user accepted).
  void Function(String conversationId)? onRequestAccepted;

  /// Called after [deleteConversation] succeeded (delete-for-me on this
  /// device; also after the NOT_FOUND answer, which counts as done).
  void Function(String conversationId)? onConversationDeleted;

  /// Set by bootstrap. Called, synchronously, with each conversation row this
  /// repository has just READ FROM THE SERVER in this run: every row of a
  /// `ListConversations` answer (the inbox, the requests folder, any page),
  /// and the header of a FIRST-page `ListMessages` answer (no since token,
  /// no page token: the server sends a header on no other page). The
  /// row is the server's, exactly as it came: never a cached row, never a
  /// `SendMessage` answer (it can put the user's own outgoing request in
  /// the Requests folder), never a row built here. Reported at the one
  /// place each RPC returns ([_listConversations], [_listMessages]), before
  /// any cache write, and only while the cache session that asked still
  /// stands. Not reported for [listMlsMessages] (the pipeline's own reads
  /// take their headers themselves). Not a content hook: a row carries no
  /// message text of an encrypted conversation. Runs outside every vault
  /// write and every conversation lock; the listener must not wait.
  ///
  /// [fromList] (the second argument): the row came from a `ListConversations`
  /// answer (true) or is the header of a first-page `ListMessages` (false).
  /// A list row never raises `can_reply` (the list says true for a suspended
  /// peer where the thread header says false); only a header does.
  void Function(pb.Conversation row, bool fromList)? onServerConversationRow;

  /// Set by bootstrap. Asked, synchronously, by a thread refresh that holds a
  /// cached since token, before it chooses a since poll: true makes that one
  /// refresh a first-page read (no since token), whose header flows through
  /// [onServerConversationRow]. A restart loses the acceptance sight and a
  /// since page carries no header, so without it an unsettled conversation
  /// gets no server row until the peer writes. The listener answers from
  /// memory only (it must not wait or read the vault) and at most once per
  /// conversation and run. A throwing listener reads as false.
  bool Function(String conversationId)? wantsFirstPage;

  /// Set by bootstrap. Called with the conversation id when the user blocked
  /// the peer from that thread ([dropBlockedRequest]). Never carries content.
  void Function(String conversationId)? onConversationBlocked;

  Future<void> _tail = Future<void>.value();
  final Map<String, Future<Object?>> _inflight = {};
  final StreamController<void> _conversationsChanged =
      StreamController<void>.broadcast();

  /// The gate, so UI can follow the flag turning off mid-session.
  MessagingFeatureGate get gate => _gate;

  /// Whether the caller may send (the per-caller flag).
  bool get enabled => _gate.canSend;

  /// Fires after the cached conversation lists changed by a local action, after
  /// every Accept, every Delete, and dropBlockedRequest, after an Inbox
  /// refresh that changed a cached row's state and after
  /// noteSentRequestAnswered, so an open
  /// inbox or requests list re-reads the cache (no network) instead of showing
  /// a stale row or count.
  /// Not a poll and not a server push: nothing here is live.
  Stream<void> get conversationsChanged => _conversationsChanged.stream;

  void _notifyConversationsChanged() {
    if (!_conversationsChanged.isClosed) _conversationsChanged.add(null);
  }

  /// Sign-out: forget in-flight work (the shared session epoch is ended by
  /// `wipeSessionData`, which drops their writes).
  void clearSession() {
    _gate.endSession();
    _inflight.clear();
    _hold.clear();
    outbox.clear();
    _tail = Future<void>.value();
  }

  /// `public_ids` flipped: forget in-flight work and the unsent messages of
  /// threads that do not exist yet (their box is keyed by the recipient's user
  /// id, now of the wrong kind). Unsent messages of existing conversations
  /// stay: their key is the conversation id, which never changes. The account
  /// stays signed in; the caller invalidates the writes of requests started
  /// before the flip. Returns how many unsent threads were dropped.
  int forgetIdKinds() {
    _inflight.clear();
    _tail = Future<void>.value();
    return outbox.dropDraftThreads();
  }

  /// The RATE_LIMITED answer list calls are held back for, with the time
  /// left; null when nothing is held.
  RateLimitedException? rateLimitedFor() => _hold.check();

  /// The read hold, for building a [ThreadPoller] that pauses on it
  /// (`TimerThreadPoller(pull: ..., rateLimitHold: repo.rateLimitHold)`).
  RateLimitHold get rateLimitHold => _hold;

  // --- conversations -------------------------------------------------------

  /// Whether the cache holds any conversation. Local only.
  Future<bool> hasCachedConversations() => _store.hasConversations();

  /// The one session-start probe of a caller outside the rollout:
  /// [MessagingFeatureGate.probe] with the cache check and
  /// one INBOX refresh. Sends nothing when messaging is enabled or the cache
  /// is empty. Never throws.
  Future<void> probeAccess() => _gate.probe(
    hasCached: hasCachedConversations,
    refresh: () => refreshConversations(Folder.FOLDER_INBOX),
  );

  /// What is on disk for [folder]. Never touches the network.
  Future<ConversationsSnapshot> cachedConversations(Folder folder) =>
      _store.readConversations(folder);

  /// First open / resume / push received / pull-to-refresh of [folder].
  ///
  /// Decision: ListConversations has no `gap_page_token`. A `since` answer
  /// that fills a whole page may hide more, so the first page is reloaded
  /// (a cold open) instead of guessing.
  Future<ConversationsResult> refreshConversations(Folder folder) {
    final session = _store.session;
    return _single(
      'conversations:${folder.value}',
      () => _refreshConversations(folder, session),
    );
  }

  Future<ConversationsResult> _refreshConversations(
    Folder folder,
    int session,
  ) async {
    // Captured before the RPC: an Accept or Delete that lands while it is in
    // flight bumps the generation and the stale count is then not written.
    final generation = _store.requestCountGeneration;
    final state = await _store.readConversations(folder);
    if (state.sinceToken.isEmpty) {
      return _conversationsColdOpen(folder, session);
    }
    final page = await _listConversationsUnlessRejected(
      folder,
      'since_token',
      sinceToken: state.sinceToken,
    );
    if (page == null) {
      await _store.clearConversationsSince(folder, session: session);
      return _conversationsColdOpen(folder, session);
    }
    if (page.conversations.length >= _effectivePageSize) {
      return _conversationsColdOpen(folder, session);
    }
    // INBOX only: 0 is authoritative there. REQUESTS never carries it.
    final int? requestCount = folder == Folder.FOLDER_INBOX
        ? page.requestCount.toInt()
        : null;
    final known = await _knownRows(page.conversations);
    final moved = _requestStateMoved(folder, page.conversations, known);
    final reported = <String>{};
    final marks = <String>{};
    await _store.applyConversationsRefresh(
      folder,
      items: _stickyConversations(page.conversations, known, reported, marks),
      sinceToken: page.sinceToken,
      session: session,
      requestCount: requestCount,
      requestCountGeneration: generation,
      encryptedIds: marks,
    );
    _report(reported, session);
    if (moved) _notifyConversationsChanged();
    final snapshot = await _store.readConversations(folder);
    return ConversationsResult(
      snapshot,
      requestCount: requestCount == null ? null : snapshot.requestCount,
    );
  }

  /// The cached rows and the ever-encrypted marks of a page's ids, read ONCE
  /// per page (two selects whatever the page size; none for an empty page),
  /// right before the caller's write.
  Future<_KnownRows> _knownRows(List<pb.Conversation> items) async {
    final ids = [
      for (final c in items)
        if (c.id.isNotEmpty) c.id,
    ];
    if (ids.isEmpty) return const _KnownRows({}, {});
    return _KnownRows(
      await _store.storedConversations(ids),
      await _store.everEncryptedAmong(ids),
    );
  }

  /// Whether an INBOX answer moves a cached row to another state (the
  /// requester sees the peer accept). Local reads only ([known]). When it
  /// does, the caller fires [conversationsChanged] after the write so an open
  /// thread re-reads its row. Any other refresh stays quiet.
  bool _requestStateMoved(
    Folder folder,
    Iterable<pb.Conversation> items,
    _KnownRows known,
  ) {
    if (folder != Folder.FOLDER_INBOX) return false;
    for (final item in items) {
      final cached = known.rows[item.id];
      if (cached != null && cached.state != item.state) return true;
    }
    return false;
  }

  Future<ConversationsResult> _conversationsColdOpen(
    Folder folder,
    int session,
  ) async {
    final page = await _listConversations(folder);
    final known = await _knownRows(page.conversations);
    final moved = _requestStateMoved(folder, page.conversations, known);
    final reported = <String>{};
    final marks = <String>{};
    await _store.applyConversationsColdOpen(
      folder,
      items: _stickyConversations(page.conversations, known, reported, marks),
      sinceToken: page.sinceToken,
      nextPageToken: page.nextPageToken,
      session: session,
      requestCount: folder == Folder.FOLDER_INBOX
          ? page.requestCount.toInt()
          : null,
      encryptedIds: marks,
    );
    _report(reported, session);
    final snapshot = await _keepPagingConversations(
      folder,
      session,
      await _store.readConversations(folder),
      empty: page.conversations.isEmpty,
    );
    if (moved) _notifyConversationsChanged();
    return ConversationsResult(
      snapshot,
      requestCount: folder == Folder.FOLDER_INBOX
          ? page.requestCount.toInt()
          : null,
    );
  }

  /// Infinite scroll: the page below the oldest cached conversation. No call
  /// when there is nothing older.
  Future<ConversationsSnapshot> loadOlderConversations(Folder folder) {
    final session = _store.session;
    return _single('conversations-older:${folder.value}', () async {
      final state = await _store.readConversations(folder);
      if (state.olderPageToken.isEmpty) return state;
      final page = await _listConversationsUnlessRejected(
        folder,
        'page_token',
        pageToken: state.olderPageToken,
      );
      if (page == null) {
        return (await _conversationsColdOpen(folder, session)).snapshot;
      }
      final reported = <String>{};
      final marks = <String>{};
      await _store.applyConversationsOlder(
        folder,
        items: _stickyConversations(
          page.conversations,
          await _knownRows(page.conversations),
          reported,
          marks,
        ),
        nextPageToken: page.nextPageToken,
        session: session,
        encryptedIds: marks,
      );
      _report(reported, session);
      return _keepPagingConversations(
        folder,
        session,
        await _store.readConversations(folder),
        empty: page.conversations.isEmpty,
      );
    });
  }

  /// A page can be empty while more rows exist (filtered at read time): keep
  /// paging a few times so the screen is not left looking empty.
  Future<ConversationsSnapshot> _keepPagingConversations(
    Folder folder,
    int session,
    ConversationsSnapshot snapshot, {
    required bool empty,
  }) async {
    var current = snapshot;
    var wasEmpty = empty;
    for (var i = 0; i < kMessagingEmptyPageRetries; i++) {
      if (!wasEmpty || current.olderPageToken.isEmpty) break;
      final page = await _listConversationsUnlessRejected(
        folder,
        'page_token',
        pageToken: current.olderPageToken,
      );
      if (page == null) break;
      final reported = <String>{};
      final marks = <String>{};
      await _store.applyConversationsOlder(
        folder,
        items: _stickyConversations(
          page.conversations,
          await _knownRows(page.conversations),
          reported,
          marks,
        ),
        nextPageToken: page.nextPageToken,
        session: session,
        encryptedIds: marks,
      );
      _report(reported, session);
      current = await _store.readConversations(folder);
      wasEmpty = page.conversations.isEmpty;
    }
    return current;
  }

  /// The cached conversation with [peerUserId], or null. Never
  /// touches the network: a conversation that was never loaded here is not
  /// found, and the first send then names the recipient, which the server
  /// resolves to the same deterministic conversation (no duplicate).
  Future<pb.Conversation?> cachedConversationWith(String peerUserId) =>
      _store.conversationWithPeer(peerUserId);

  /// The cached conversation [conversationId] (a foreground push checks
  /// whether the Inbox row already shows it unread), or null. Never touches
  /// the network.
  Future<pb.Conversation?> cachedConversation(String conversationId) =>
      _store.conversation(conversationId);

  // --- threads -------------------------------------------------------------

  /// What is on disk for [conversationId]. Never touches the network.
  Future<ThreadSnapshot> cachedThread(String conversationId) =>
      _store.readThread(conversationId);

  /// Opening a thread, resume, a push for it, or pull-to-refresh.
  Future<ThreadSnapshot> refreshThread(String conversationId) async {
    return (await _refreshThreadShared(conversationId)).snapshot;
  }

  /// One pull for [ThreadPoller] (`pull: () => repo.pollThread(id)`): the
  /// same refresh, answering whether it brought messages not held before.
  /// A RATE_LIMITED answer is recorded in the hold and rethrown, so
  /// the poller stops until the hold clears.
  Future<PollResult> pollThread(String conversationId) async {
    final refresh = await _refreshThreadShared(conversationId);
    return PollResult(newMessages: refresh.newMessages > 0);
  }

  Future<_ThreadRefresh> _refreshThreadShared(String conversationId) {
    final session = _store.session;
    return _single('thread:$conversationId', () async {
      // Conversations found to be encrypted by this call: reported once,
      // whatever number of pages it took.
      final reported = <String>{};
      try {
        return await _refreshThread(conversationId, session, reported);
      } finally {
        // Also when a later page failed: what the earlier pages showed is
        // kept (D4).
        await _markAndReport(reported, session);
      }
    });
  }

  /// Persists [reported] in the ever-encrypted set (bound to [session]) and
  /// reports the ids that are now in it: an id whose mark was not stored
  /// (not a conversation id, the session ended) is not reported. Runs in a
  /// `finally`, so it never throws: a failure is reported by step name only
  /// and nothing is reported. Nothing at all for an empty [reported] (a
  /// plaintext poll pays no extra query).
  Future<void> _markAndReport(Set<String> reported, int session) async {
    if (reported.isEmpty) return;
    Set<String> marked;
    try {
      marked = await _store.markEverEncrypted(reported, session: session);
    } on Object catch (_, stack) {
      _gate.reportUnexpected(const E2eePipelineError('messaging_mark'), stack);
      return;
    }
    _report(marked, session);
  }

  Future<_ThreadRefresh> _refreshThread(
    String conversationId,
    int session,
    Set<String> reported,
  ) async {
    final state = await _store.readThread(conversationId);
    // No since token: already a first page. With one, the pipeline may ask
    // for a first page once (a restarted app has no header of an unsettled
    // conversation, and a since page carries none). Decision: the first
    // page replaces the cache exactly as the cold open after a rejected
    // since token does; an encrypted conversation's cache holds no encrypted
    // message (they are never written), so nothing of the user's is lost.
    if (state.sinceToken.isEmpty || _wantsFirstPage(conversationId)) {
      return _threadColdOpen(conversationId, session, reported);
    }
    final first = await _listMessagesUnlessRejected(
      conversationId,
      'since_token',
      sinceToken: state.sinceToken,
    );
    if (first == null) {
      await _store.clearThreadSince(conversationId, session: session);
      return _threadColdOpen(conversationId, session, reported);
    }
    _noteMlsHeader(conversationId, first, reported);
    // A full since page carries gap_page_token: page it until it ends, then
    // write everything at once, so a failure part-way leaves the cache and
    // its since_token as they were and the next poll retries.
    final messages = _withoutEncrypted(conversationId, [
      ...first.messages,
    ], reported);
    var gap = first.gapPageToken;
    var pages = 0;
    while (gap.isNotEmpty) {
      if (pages++ >= kMaxGapPages) {
        return _threadColdOpen(conversationId, session, reported);
      }
      final next = await _listMessagesUnlessRejected(
        conversationId,
        'page_token',
        pageToken: gap,
      );
      if (next == null) {
        return _threadColdOpen(conversationId, session, reported);
      }
      messages.addAll(
        _withoutEncrypted(conversationId, next.messages, reported),
      );
      gap = next.nextPageToken;
    }
    final added = await _store.applyThreadRefresh(
      conversationId,
      items: messages,
      sinceToken: first.sinceToken,
      session: session,
      encryptedIds: reported,
    );
    return _ThreadRefresh(await _store.readThread(conversationId), added ?? 0);
  }

  bool _wantsFirstPage(String conversationId) {
    final ask = wantsFirstPage;
    if (ask == null) return false;
    var wanted = false;
    _callback(() => wanted = ask(conversationId));
    return wanted;
  }

  Future<_ThreadRefresh> _threadColdOpen(
    String conversationId,
    int session,
    Set<String> reported,
  ) async {
    final page = await _listMessages(conversationId);
    _noteMlsHeader(conversationId, page, reported);
    final items = _withoutEncrypted(conversationId, page.messages, reported);
    var header = page.hasConversation() ? page.conversation : null;
    if (header != null && header.id.isNotEmpty) {
      header = await _markedRow(
        header,
        seenEncrypted: reported.contains(conversationId),
        reported: reported,
      );
    }
    final added = await _store.applyThreadColdOpen(
      conversationId,
      items: items,
      conversation: header,
      sinceToken: page.sinceToken,
      nextPageToken: page.nextPageToken,
      session: session,
      encryptedIds: reported,
    );
    final snapshot = await _store.readThread(conversationId);
    // Marked only when the write landed (null = the session ended) and the
    // page carried a header: then the cached header is the server's
    // first-page one.
    final applied = added != null && page.hasConversation();
    return _ThreadRefresh(
      applied ? snapshot.asFirstPage() : snapshot,
      added ?? 0,
    );
  }

  /// Scroll older: the page below the oldest cached message. No call when
  /// there is nothing older.
  Future<ThreadSnapshot> loadOlderMessages(String conversationId) {
    final session = _store.session;
    return _single('thread-older:$conversationId', () async {
      final state = await _store.readThread(conversationId);
      if (state.olderPageToken.isEmpty) return state;
      final reported = <String>{};
      try {
        final page = await _listMessagesUnlessRejected(
          conversationId,
          'page_token',
          pageToken: state.olderPageToken,
        );
        if (page == null) {
          return (await _threadColdOpen(
            conversationId,
            session,
            reported,
          )).snapshot;
        }
        _noteMlsHeader(conversationId, page, reported);
        await _store.applyThreadOlder(
          conversationId,
          items: _withoutEncrypted(conversationId, page.messages, reported),
          nextPageToken: page.nextPageToken,
          session: session,
          encryptedIds: reported,
        );
        return await _store.readThread(conversationId);
      } finally {
        await _markAndReport(reported, session);
      }
    });
  }

  // --- search (on device) ---------------------------------------------------

  /// The cached headers and messages on-device search reads. No request.
  Future<SearchCorpus> cachedSearchCorpus({String? conversationId}) =>
      _store.readSearchCorpus(conversationId: conversationId);

  /// The token below the oldest message cached for [conversationId] ('' =
  /// nothing older is known).
  Future<String> olderSearchToken(String conversationId) async =>
      (await _store.readThread(conversationId)).olderPageToken;

  /// One older page of [conversationId] for search, NOT written to the cache
  /// (the cache keeps the newest 200 per conversation and would trim it again;
  /// the caller holds it in memory only). [pageToken] comes from
  /// [olderSearchToken] or the previous page's `nextPageToken`.
  Future<OlderSearchPage> fetchOlderForSearch(
    String conversationId,
    String pageToken,
  ) {
    final session = _store.session;
    return _single('search-older:$conversationId', () async {
      final page = await _listMessages(conversationId, pageToken: pageToken);
      final reported = <String>{};
      _noteMlsHeader(conversationId, page, reported);
      final kept = _withoutEncrypted(conversationId, page.messages, reported);
      // The page itself is not cached; only the id is recorded.
      if (reported.isNotEmpty) {
        _report(
          await _store.markEverEncrypted(reported, session: session),
          session,
        );
      }
      return OlderSearchPage(kept.toList(), page.nextPageToken);
    });
  }

  // --- mutations -----------------------------------------------------------

  /// Sends [text] to an existing [conversationId] or, with
  /// [recipientUserId], opens or continues the 1:1 conversation. Exactly one
  /// target. [idempotencyKey] is generated once per user action and reused on
  /// retry (a retry returns the stored message). Per caller: with the flag
  /// off for the caller no RPC is sent. The message and conversation are
  /// cached on success.
  ///
  /// [sharedPostId] (a post id; the server resolves a REPOST to its original)
  /// shares that post in the message; [text] is then the caption, or the post
  /// link when there is none (a client that predates the card still shows a
  /// link). The server needs `dm_post_share` for the caller; its
  /// FEATURE_DISABLED for that flag does not turn off plain sends here.
  Future<pb.SendMessageResponse> sendMessage({
    required String idempotencyKey,
    required String text,
    String? conversationId,
    String? recipientUserId,
    String? sharedPostId,
  }) async {
    assert(
      (conversationId == null) != (recipientUserId == null),
      'Exactly one of conversationId and recipientUserId',
    );
    final session = _store.session;
    final request = pb.SendMessageRequest(
      idempotencyKey: idempotencyKey,
      text: text,
    );
    if (conversationId != null) request.conversationId = conversationId;
    if (recipientUserId != null) request.recipientUserId = recipientUserId;
    if (sharedPostId != null) request.sharedPostId = sharedPostId;
    final response = await _gate.run(
      () => _apiClient.messaging.sendMessage(request),
    );
    // Never mutates [response] (it is returned): the row is a copy.
    final reported = <String>{};
    final shaped = _encryptedShaped(response.message);
    var conversation = response.hasConversation()
        ? response.conversation
        : null;
    if (shaped) {
      final id = response.message.conversationId.isNotEmpty
          ? response.message.conversationId
          : conversation?.id ?? '';
      if (id.isNotEmpty) reported.add(id);
    }
    if (conversation != null && conversation.id.isNotEmpty) {
      conversation = await _markedRow(
        conversation,
        seenEncrypted: shaped,
        reported: reported,
      );
    }
    // An encrypted message is never cached; without one there is no
    // conversation row written either (applySent needs a message id). The
    // id is recorded as ever encrypted all the same.
    if (shaped) {
      _report(
        await _store.markEverEncrypted(reported, session: session),
        session,
      );
    } else {
      await _store.applySent(
        response.message,
        conversation,
        session: session,
        encryptedIds: reported,
      );
      _report(reported, session);
    }
    return response;
  }

  /// Asks the server whether the caller may share [postId] in a message
  /// (`CheckPostShare`, `dm_share_check`): the id to put in the message (a
  /// REPOST's original), or the same typed error `SendMessage` gives for a
  /// shared post. Read-only, so no idempotency key. For an ENCRYPTED share,
  /// once per share action, before any send.
  ///
  /// Per caller, like a send. FEATURE_DISABLED for `dm_share_check` or `posts`
  /// is rethrown as [kFeatureDmPostShare] (post sharing is unavailable) so the
  /// existing line is drawn, and, converted inside the gate's call, it never
  /// turns messaging off (see [MessagingFeatureGate]); one for `messaging`
  /// keeps its feature and is recorded as usual. Waits at most
  /// [kMlsRpcTimeout]: a timeout is a `NetworkException`.
  ///
  /// Retry: the network layer has no per-call opt-out. `RetryInterceptor`
  /// retries every NO_SIDE_EFFECTS call that answers UNAVAILABLE,
  /// DEADLINE_EXCEEDED or UNKNOWN, `maxAttempts` = 3 attempts in all (2
  /// retries), with backoff, and each attempt draws on BOTH the server's
  /// 10-per-minute bucket and its 300-per-day cap, so one share can spend up
  /// to 3 of each. Nothing logs the id.
  Future<String> checkPostShare(String postId) => _mls(() async {
    final response = await _gate.run(() async {
      try {
        return await guardApiCall(
          () => _apiClient.messaging.checkPostShare(
            pb.CheckPostShareRequest(postId: postId),
          ),
        );
      } on FeatureDisabledException catch (error) {
        if (error.feature != kFeatureDmShareCheck &&
            error.feature != kFeaturePosts) {
          rethrow;
        }
        throw FeatureDisabledException(
          error.message,
          feature: kFeatureDmPostShare,
        );
      }
    });
    return response.sharedPostId;
  });

  // --- encrypted messaging (MLS) -------------------------------------------
  //
  // None of these joins the `_single` queue or touches the outbox, and
  // nothing of an encrypted message reaches the cache here: the pipeline
  // serialises per conversation. The one store write is the conversation id
  // [sendEncrypted] records in the ever-encrypted set (an id only, R14), as
  // [noteEverEncrypted] does. Only [listMlsMessages] shares
  // the read RateLimitHold (it is a list read like the others). Each waits
  // at most [kMlsRpcTimeout]; a timeout is a [NetworkException] and means the
  // outcome is UNKNOWN. Nothing is logged.

  Future<T> _mls<T>(Future<T> Function() call) => call().timeout(
    kMlsRpcTimeout,
    onTimeout: () => throw const NetworkException('timed out'),
  );

  /// Idempotency key -> the commit or encrypted send under that key whose
  /// client wait ran out while the call itself still ran ([_mlsTracked]).
  final Map<String, Future<void>> _abandoned = {};

  /// Task 9 audit M2. A [commitConversation] or [sendEncrypted] call under
  /// [idempotencyKey] whose [kMlsRpcTimeout] ran out (the caller got a
  /// `NetworkException('timed out')`) while the call itself still ran: a
  /// future that completes, never with an error, when every such call
  /// under the key has really ended. Null when there is none (never timed
  /// out, or already ended). Memory of this app run only.
  ///
  /// Why: the timeout abandons the future, and the abort signal it sends
  /// cannot stop a request that has not reached the HTTP client yet (the
  /// auth and App Check interceptors wait for their tokens first, with no
  /// deadline, and do not read the signal). Such a request may still leave
  /// the client after the timeout. A decision that rests on "the server
  /// does not hold it" (the commit runner's discard, the starter's expiry)
  /// counts its margin from when this completes, and waits while it runs.
  Future<void>? abandonedMlsCall(String idempotencyKey) =>
      _abandoned[idempotencyKey];

  /// [_mls] for a call made under [idempotencyKey] whose late arrival at the
  /// server matters ([abandonedMlsCall]): the call gets an abort signal,
  /// cancelled at the timeout (a request still in the HTTP client is then
  /// dropped, so the call ends soon after), and a call that outlives its
  /// wait is tracked under the key until it really ends.
  Future<T> _mlsTracked<T>(
    String idempotencyKey,
    Future<T> Function(connect.AbortSignal signal) call,
  ) {
    final signal = connect.CancelableSignal();
    final running = call(signal);
    return running.timeout(
      kMlsRpcTimeout,
      onTimeout: () {
        signal.cancel();
        final ended = running.then<void>((_) {}, onError: (Object _) {});
        // A second call under the same key (the starter resends an init
        // under its one key) is one entry that ends when both have.
        final earlier = _abandoned[idempotencyKey];
        final all = earlier == null
            ? ended
            : Future.wait([earlier, ended]).then<void>((_) {});
        _abandoned[idempotencyKey] = all;
        unawaited(
          all.then((_) {
            if (identical(_abandoned[idempotencyKey], all)) {
              _abandoned.remove(idempotencyKey);
            }
          }),
        );
        throw const NetworkException('timed out');
      },
    );
  }

  /// One ListMessages call for an encrypted conversation. Same gate,
  /// rate-limit hold and error mapping as the existing reads; NOTHING is
  /// written to MessagingStore (no message, no token, no conversation row)
  /// and the call does not join the `_single` queue. At most one token may be
  /// set. Page size 50. A rejected since token throws
  /// `ValidationException(field: 'since_token')` to the caller, which keeps
  /// its stored messages (the device's store is the only copy).
  Future<pb.ListMessagesResponse> listMlsMessages({
    required String conversationId,
    String sinceToken = '',
    String pageToken = '',
  }) async {
    if (sinceToken.isNotEmpty && pageToken.isNotEmpty) {
      throw ArgumentError('At most one of sinceToken and pageToken');
    }
    return _mls(
      () => _readCall(
        () => _apiClient.messaging.listMessages(
          pb.ListMessagesRequest(
            conversationId: conversationId,
            pageSize: 50,
            sinceToken: sinceToken,
            pageToken: pageToken,
          ),
        ),
      ),
    );
  }

  /// True when [conversationId] was ever recorded as encrypted on this device:
  /// its id is in the store's ever-encrypted set (the authority; no server
  /// answer removes it), or its cached row carries the marker. Local reads
  /// only; no vault and no network.
  Future<bool> cachedEverEncrypted(String conversationId) async {
    if (await _store.isEverEncrypted(conversationId)) return true;
    return (await _store.conversation(conversationId))?.lastMessage.encrypted ??
        false;
  }

  /// Records [conversationId] in the ever-encrypted set, for the pipeline to
  /// call wherever it extends the conversations it knows as encrypted (so the
  /// mark outlives the vault). Idempotent; an id that is not of the
  /// conversation-id shape is ignored. [session] is the [cacheSession] the
  /// caller captured BEFORE its work: the write is dropped when that session
  /// ended since (a sign-out, another account claiming the cache), so a
  /// stale call never lands in the next user's set. Local only; no report.
  Future<void> noteEverEncrypted(
    String conversationId, {
    required int session,
  }) async {
    if (!isConversationId(conversationId)) return;
    await _store.markEverEncrypted({conversationId}, session: session);
  }

  /// The cache session of the signed-in user, as the store's guarded writes
  /// take it. Capture it before starting work whose result is written later
  /// ([noteEverEncrypted]).
  int get cacheSession => _store.session;

  // --- encrypted messages and the cache (R14) -------------------------------

  /// A message that is encrypted: ciphertext, a generation or an epoch, a
  /// report commitment (R14 names it: a cached commitment lets someone with
  /// the local files test guesses of short messages), or removed ciphertext.
  /// Plaintext messages are kept, whatever conversation they are in.
  bool _encryptedShaped(pb.Message m) =>
      m.ciphertext.isNotEmpty ||
      m.mlsGeneration != Int64.ZERO ||
      m.mlsEpoch != Int64.ZERO ||
      m.reportCommitment.isNotEmpty ||
      m.ciphertextRemoved;

  /// [items] without the encrypted messages; the same list when there are
  /// none. Notes [conversationId] in [reported] when one was dropped.
  List<pb.Message> _withoutEncrypted(
    String conversationId,
    List<pb.Message> items,
    Set<String> reported,
  ) {
    if (!items.any(_encryptedShaped)) return items;
    reported.add(conversationId);
    return [
      for (final m in items)
        if (!_encryptedShaped(m)) m,
    ];
  }

  void _noteMlsHeader(
    String conversationId,
    pb.ListMessagesResponse page,
    Set<String> reported,
  ) {
    if (page.hasConversation() &&
        page.conversation.encryption ==
            ConversationEncryption.CONVERSATION_ENCRYPTION_MLS) {
      reported.add(conversationId);
    }
  }

  /// [item] as it may be written: when the cached row was ever marked
  /// encrypted (sticky), or this answer is MLS or dropped an encrypted
  /// message ([seenEncrypted]), the row keeps `lastMessage.encrypted` and an
  /// empty snippet whatever the server answered. [item] is never mutated; the
  /// same object comes back when nothing changes. The cached row and mark are
  /// read here, right before the caller's write, unless the caller read them
  /// for its whole page ([known]). With [stickyOnly] (list refreshes) a
  /// conversation is reported only when this answer taught something: a NONE
  /// answer that the mark overrode; an answer that already shows the row
  /// encrypted, or an MLS row, is not reported on every poll.
  Future<pb.Conversation> _markedRow(
    pb.Conversation item, {
    required bool seenEncrypted,
    required Set<String> reported,
    Set<String>? marks,
    bool stickyOnly = false,
    _KnownRows? known,
  }) async {
    final rows = known ?? await _knownRows([item]);
    return _markedRowWith(
      item,
      rows,
      seenEncrypted: seenEncrypted,
      reported: reported,
      marks: marks,
      stickyOnly: stickyOnly,
    );
  }

  pb.Conversation _markedRowWith(
    pb.Conversation item,
    _KnownRows known, {
    required bool seenEncrypted,
    required Set<String> reported,
    Set<String>? marks,
    bool stickyOnly = false,
  }) {
    final cached = known.rows[item.id];
    final sticky =
        known.marked.contains(item.id) ||
        (cached != null && cached.lastMessage.encrypted);
    final mls =
        item.encryption == ConversationEncryption.CONVERSATION_ENCRYPTION_MLS;
    final itemEncrypted =
        mls || (item.hasLastMessage() && item.lastMessage.encrypted);
    if (!sticky && !seenEncrypted && !itemEncrypted) return item;
    // [marks] go to the store's ever-encrypted set with the caller's write.
    (marks ?? reported).add(item.id);
    final shownEncrypted =
        item.hasLastMessage() &&
        item.lastMessage.encrypted &&
        item.lastMessage.snippet.isEmpty;
    if (stickyOnly) {
      // Learned only when the mark overrode a NONE answer.
      if (sticky && !mls && !shownEncrypted) reported.add(item.id);
    } else if (sticky || seenEncrypted || mls) {
      reported.add(item.id);
    }
    if (shownEncrypted) return item;
    final base = item.hasLastMessage()
        ? item.lastMessage
        : (cached != null && cached.hasLastMessage()
              ? cached.lastMessage
              : pb.MessagePreview());
    return item.deepCopy()
      ..lastMessage = (base.deepCopy()
        ..encrypted = true
        ..snippet = '');
  }

  List<pb.Conversation> _stickyConversations(
    List<pb.Conversation> items,
    _KnownRows known,
    Set<String> reported,
    Set<String> marks,
  ) {
    var changed = false;
    final out = <pb.Conversation>[];
    for (final item in items) {
      if (item.id.isEmpty) {
        out.add(item);
        continue;
      }
      final marked = _markedRowWith(
        item,
        known,
        seenEncrypted: false,
        reported: reported,
        marks: marks,
        stickyOnly: true,
      );
      if (!identical(marked, item)) changed = true;
      out.add(marked);
    }
    return changed ? out : items;
  }

  /// Tells [onEncryptedConversation] about [conversationIds], unless the
  /// store's session is no longer [session] (the user signed out meanwhile).
  /// A throwing callback never fails or masks the call that already
  /// succeeded: it is reported by step name only.
  void _report(Set<String> conversationIds, int session) {
    final callback = onEncryptedConversation;
    if (callback == null || _store.session != session) return;
    for (final id in conversationIds) {
      _callback(() => callback(id));
    }
  }

  void _callback(void Function() call) {
    try {
      call();
    } on Object catch (_, stack) {
      _gate.reportUnexpected(
        const E2eePipelineError('messaging_callback'),
        stack,
      );
    }
  }

  /// Sends one encrypted message built on [pair] (the sender's current
  /// epoch). Exactly one target. [mlsInit] is a serialized `pb.MlsInit` (the
  /// first message of a new conversation). Needs the per-caller flag.
  Future<pb.SendMessageResponse> sendEncrypted({
    required String idempotencyKey,
    String? conversationId,
    String? recipientUserId,
    required Uint8List ciphertext,
    required MlsPair pair,
    required Uint8List reportCommitment,
    Uint8List? mlsInit,
    bool controlMessage = false,
    int ttlSeconds = 0,
  }) async {
    assert(
      (conversationId == null) != (recipientUserId == null),
      'Exactly one of conversationId and recipientUserId',
    );
    final request = pb.SendMessageRequest(
      idempotencyKey: idempotencyKey,
      text: '',
      sharedPostId: '',
      ciphertext: ciphertext,
      mlsGeneration: Int64(pair.generation),
      mlsEpoch: Int64(pair.epoch),
      reportCommitment: reportCommitment,
    );
    if (conversationId != null) request.conversationId = conversationId;
    if (recipientUserId != null) request.recipientUserId = recipientUserId;
    if (mlsInit != null) request.mlsInit = pb.MlsInit.fromBuffer(mlsInit);
    // Hints only (the server cannot read the content): a control message
    // (edit, delete, timer) is not a preview, not unread and not a push; a
    // disappearing message's ciphertext expires with its timer.
    if (controlMessage) request.controlMessage = true;
    if (ttlSeconds > 0) request.ttlSeconds = Int64(ttlSeconds);
    final session = _store.session;
    final response = await _mlsTracked(
      idempotencyKey,
      (signal) => _gate.run(
        () => _apiClient.messaging.sendMessage(request, signal: signal),
      ),
    );
    // The answer's conversation is encrypted (an MLS init may have just made
    // it): record its id so the mark outlives the vault (D3). The send
    // succeeded; a failure to record it is reported by step name, not thrown.
    final id = response.message.conversationId.isNotEmpty
        ? response.message.conversationId
        : response.conversation.id;
    if (isConversationId(id)) {
      try {
        await _store.markEverEncrypted({id}, session: session);
      } on Object catch (_, stack) {
        _gate.reportUnexpected(
          const E2eePipelineError('messaging_mark'),
          stack,
        );
      }
    }
    return response;
  }

  /// Advances [conversationId] from [builtOn] with [commit] (and, for added
  /// devices, [welcome] for [welcomeDeviceIds]). Returns the response pair.
  /// Needs the per-caller flag.
  Future<MlsPair> commitConversation({
    required String idempotencyKey,
    required String conversationId,
    required MlsPair builtOn,
    required Uint8List commit,
    Uint8List? welcome,
    List<String> welcomeDeviceIds = const [],
    bool reset = false,
  }) async {
    final request = pb.CommitConversationRequest(
      idempotencyKey: idempotencyKey,
      conversationId: conversationId,
      mlsGeneration: Int64(builtOn.generation),
      mlsEpoch: Int64(builtOn.epoch),
      commit: commit,
      welcomeDeviceIds: welcomeDeviceIds,
      reset: reset,
    );
    if (welcome != null) request.welcome = welcome;
    final response = await _mlsTracked(
      idempotencyKey,
      (signal) => _gate.run(
        () => _apiClient.messaging.commitConversation(request, signal: signal),
      ),
    );
    final generation = pairComponentFromInt64(response.mlsGeneration);
    final epoch = pairComponentFromInt64(response.mlsEpoch);
    if (generation == null || epoch == null) {
      throw const UnknownApiException('Unusable epoch in the response.');
    }
    return MlsPair(generation, epoch);
  }

  /// Commits of [conversationId] above [after] (null = from the start).
  /// Not globally off is enough.
  Future<pb.ListConversationCommitsResponse> listConversationCommits({
    required String conversationId,
    required MlsPair? after,
    int pageSize = 0,
  }) => _mls(
    () => _gate.runRead(
      () => _apiClient.messaging.listConversationCommits(
        pb.ListConversationCommitsRequest(
          conversationId: conversationId,
          afterGeneration: Int64(after?.generation ?? 0),
          afterEpoch: Int64(after?.epoch ?? 0),
          pageSize: pageSize,
        ),
      ),
    ),
  );

  /// Messages of [conversationId] sent at [pair]. Not globally off is enough.
  /// [order] `CREATED_AT` asks for the ordered, resumable listing (oldest
  /// first, with a resume token); the answer's `order` echo says whether it
  /// was served so.
  Future<pb.ListEpochMessagesResponse> listEpochMessages({
    required String conversationId,
    required MlsPair pair,
    int pageSize = 0,
    String pageToken = '',
    EpochMessageOrder order = EpochMessageOrder.EPOCH_MESSAGE_ORDER_UNSPECIFIED,
  }) => _mls(
    () => _gate.runRead(
      () => _apiClient.messaging.listEpochMessages(
        pb.ListEpochMessagesRequest(
          conversationId: conversationId,
          mlsGeneration: Int64(pair.generation),
          mlsEpoch: Int64(pair.epoch),
          pageSize: pageSize,
          pageToken: pageToken,
          order: order,
        ),
      ),
    ),
  );

  /// The tombstones of [conversationId] (ids and states only, ascending by
  /// message id), one page. Not globally off is enough here; the server
  /// also needs `e2ee_dm` not globally off and answers FEATURE_DISABLED
  /// otherwise. [pageSize] 0 asks for the server's default (50; at most
  /// 100). A refused token throws `ValidationException(field:
  /// 'page_token')`. Nothing is written to the store.
  Future<pb.ListMessageTombstonesResponse> listMessageTombstones({
    required String conversationId,
    int pageSize = 0,
    String pageToken = '',
  }) => _mls(
    () => _gate.runRead(
      () => _apiClient.messaging.listMessageTombstones(
        pb.ListMessageTombstonesRequest(
          conversationId: conversationId,
          pageSize: pageSize,
          pageToken: pageToken,
        ),
      ),
    ),
  );

  /// Welcomes waiting for [deviceId]. Not globally off is enough.
  Future<pb.ListWelcomesResponse> listWelcomes({required String deviceId}) =>
      _mls(
        () => _gate.runRead(
          () => _apiClient.messaging.listWelcomes(
            pb.ListWelcomesRequest(deviceId: deviceId),
          ),
        ),
      );

  /// Clears processed welcomes. Not globally off is enough.
  Future<void> ackWelcomes({
    required String idempotencyKey,
    required String deviceId,
    required List<String> ids,
  }) async {
    await _mls(
      () => _gate.runRead(
        () => _apiClient.messaging.ackWelcomes(
          pb.AckWelcomesRequest(
            idempotencyKey: idempotencyKey,
            deviceId: deviceId,
            ids: ids,
          ),
        ),
      ),
    );
  }

  /// Marks the conversation read (call only with `unread_count > 0`). Not
  /// globally off is enough. The cached unread count drops to 0.
  Future<void> markConversationRead({
    required String idempotencyKey,
    required String conversationId,
  }) async {
    final session = _store.session;
    await _gate.runRead(
      () => _apiClient.messaging.markConversationRead(
        pb.MarkConversationReadRequest(
          idempotencyKey: idempotencyKey,
          conversationId: conversationId,
        ),
      ),
    );
    await _store.markConversationRead(conversationId, session: session);
  }

  /// Accepts a message request. Per caller (and the peer: the server answers
  /// CANNOT_MESSAGE when the peer is outside the rollout). The cached
  /// conversation moves to the inbox.
  Future<void> acceptMessageRequest({
    required String idempotencyKey,
    required String conversationId,
  }) async {
    final session = _store.session;
    final wasRequest = await _isRequest(conversationId);
    try {
      await _gate.run(
        () => _apiClient.messaging.acceptMessageRequest(
          pb.AcceptMessageRequestRequest(
            idempotencyKey: idempotencyKey,
            conversationId: conversationId,
          ),
        ),
      );
    } on NotFoundException {
      // Gone for the caller (deleted elsewhere, or never theirs): the cached
      // row would only mislead, so clean it as Delete does, then let the
      // caller see the error. A server answer never clears the
      // ever-encrypted mark (removeConversation keeps it).
      await _store.removeConversation(conversationId);
      if (wasRequest) await _store.adjustRequestCount(-1, session: session);
      _notifyConversationsChanged();
      rethrow;
    }
    await _store.markConversationAccepted(conversationId, session: session);
    if (wasRequest) await _store.adjustRequestCount(-1, session: session);
    _notifyConversationsChanged();
    final accepted = onRequestAccepted;
    if (accepted != null && _store.session == session) {
      _callback(() => accepted(conversationId));
    }
  }

  /// Deletes the conversation for the caller only (also "delete request").
  /// Not globally off is enough. Everything cached for it is removed except
  /// its ever-encrypted mark. A
  /// NOT_FOUND answer counts as done (it is already gone for the caller), so
  /// the cache is cleaned and the lists are told the same way.
  Future<void> deleteConversation({
    required String idempotencyKey,
    required String conversationId,
  }) async {
    final session = _store.session;
    final wasRequest = await _isRequest(conversationId);
    try {
      await _gate.runRead(
        () => _apiClient.messaging.deleteConversation(
          pb.DeleteConversationRequest(
            idempotencyKey: idempotencyKey,
            conversationId: conversationId,
          ),
        ),
      );
    } on NotFoundException {
      // Already gone for the caller (deleted elsewhere, or never theirs): the
      // goal of the call is met, so clean the cache the same way.
    }
    // The ever-encrypted mark is KEPT (D2, owner approved 2026-11-20): the
    // conversation id is fixed per pair, so a later NONE answer for it must
    // not get a device without a vault to send plaintext to a peer who still
    // holds the conversation as encrypted. Only sign-out clears it.
    await _store.removeConversation(conversationId);
    if (wasRequest) await _store.adjustRequestCount(-1, session: session);
    _notifyConversationsChanged();
    final deleted = onConversationDeleted;
    if (deleted != null && _store.session == session) {
      _callback(() => deleted(conversationId));
    }
  }

  /// Requests server-side ciphertext tombstoning for a message previously sent
  /// by the authenticated caller ("Delete for Everyone"). NOT_FOUND is treated
  /// as already removed.
  Future<void> tombstoneOwnMessage({
    required String idempotencyKey,
    required String conversationId,
    required String messageId,
  }) async {
    try {
      await _gate.runRead(
        () => _apiClient.messaging.tombstoneOwnMessage(
          pb.TombstoneOwnMessageRequest(
            idempotencyKey: idempotencyKey,
            conversationId: conversationId,
            messageId: messageId,
          ),
        ),
      );
    } on NotFoundException {
      // Already tombstoned or gone on server.
    }
  }

  /// Edits the text of the caller's own plaintext message (`EditMessage`,
  /// within the server's 15-minute window) and caches the edited message, so
  /// the open thread re-reads it at once. The server's typed refusals are
  /// rethrown (LIMIT_REACHED "edit_window" once the window has passed).
  Future<pb.Message> editMessage({
    required String idempotencyKey,
    required String conversationId,
    required String messageId,
    required String text,
  }) async {
    final session = _store.session;
    final response = await _gate.run(
      () => _apiClient.messaging.editMessage(
        pb.EditMessageRequest(
          idempotencyKey: idempotencyKey,
          conversationId: conversationId,
          messageId: messageId,
          text: text,
        ),
      ),
    );
    final message = response.message;
    if (message.id.isNotEmpty) {
      await _store.applySent(message, null, session: session);
    }
    return message;
  }

  /// "Delete for everyone" of the caller's own plaintext message
  /// ([tombstoneOwnMessage]), then the cached copy becomes the same tombstone
  /// the server now holds (REMOVED, unsent, no text), so the thread shows it
  /// at once. NOT_FOUND counts as done, as for [tombstoneOwnMessage].
  Future<void> unsendMessage({
    required String idempotencyKey,
    required pb.Message message,
  }) async {
    final session = _store.session;
    await tombstoneOwnMessage(
      idempotencyKey: idempotencyKey,
      conversationId: message.conversationId,
      messageId: message.id,
    );
    final tombstone = message.deepCopy()
      ..state = MessageState.MESSAGE_STATE_REMOVED
      ..unsent = true
      ..text = ''
      ..clearSharedPost()
      ..clearEditedAt();
    await _store.applySent(tombstone, null, session: session);
  }

  /// "Delete for me" of one plaintext message: hidden on this device only (no
  /// server call), for good, also when a refresh brings it back.
  Future<void> hideMessageForMe({
    required String conversationId,
    required String messageId,
  }) => _store.hideMessage(
    conversationId,
    messageId,
    session: _store.session,
  );

  /// Sets the disappearing-messages timer of a plaintext conversation
  /// (`SetMessageTimer`: 0, 86400, 604800 or 7776000 seconds) and caches it on
  /// the conversation header. Returns the timer the server now holds.
  Future<int> setMessageTimer({
    required String idempotencyKey,
    required String conversationId,
    required int ttlSeconds,
  }) async {
    final session = _store.session;
    final response = await _gate.run(
      () => _apiClient.messaging.setMessageTimer(
        pb.SetMessageTimerRequest(
          idempotencyKey: idempotencyKey,
          conversationId: conversationId,
          ttlSeconds: Int64(ttlSeconds),
        ),
      ),
    );
    final ttl = response.ttlSeconds.toInt();
    await _store.setConversationTimer(conversationId, ttl, session: session);
    return ttl;
  }

  /// Mints a short-lived HMAC-signed ticket for authenticating `/ws/messaging`.
  Future<pb.CreateRealtimeTicketResponse> createRealtimeTicket() =>
      _gate.runRead(
        () => _apiClient.messaging.createRealtimeTicket(
          pb.CreateRealtimeTicketRequest(),
        ),
      );

  /// The caller blocked the sender of a received request: drops its row
  /// from the cached lists at once (no RPC), because a `since` refresh never
  /// removes a row and the server hides blocked requesters only on read. Its
  /// messages and thread state stay, so the open thread keeps working. The
  /// persisted request count is left for the next first Inbox page to correct.
  /// A conversation that is not a cached request is left alone.
  Future<void> dropBlockedRequest(String conversationId) async {
    // Any conversation: its cached header turns read-only, which also stops
    // on-device search matching it before the next refresh.
    final session = _store.session;
    await _store.markConversationReadOnly(conversationId, session: session);
    // The encrypted pipeline forgets a held acceptance sighting of it (a
    // block made here produces no server row until the next first-page
    // read, which may never come). Not a sight: no row is reported.
    final blocked = onConversationBlocked;
    if (blocked != null && _store.session == session) {
      _callback(() => blocked(conversationId));
    }
    if (!await _isRequest(conversationId)) return;
    await _store.removeConversationEntry(conversationId);
    _notifyConversationsChanged();
  }

  /// The peer's first reply reached a request the caller sent. Only
  /// the recipient's reply can add a peer message, and it accepts the request
  ///So the cached row becomes an ACCEPTED inbox row now
  /// instead of at the next Inbox refresh. Local only, no RPC. A conversation
  /// that is not a cached sent request (REQUEST in INBOX) is left alone, and
  /// the request count is not touched (it counts received requests).
  Future<void> noteSentRequestAnswered(String conversationId) async {
    final cached = await _store.conversation(conversationId);
    if (cached == null ||
        cached.state != ConversationState.CONVERSATION_STATE_REQUEST ||
        cached.folder != Folder.FOLDER_INBOX) {
      return;
    }
    await _store.markConversationAccepted(
      conversationId,
      session: _store.session,
    );
    _notifyConversationsChanged();
  }

  /// Whether [conversationId] is cached in the REQUESTS folder (so accepting
  /// or deleting it lowers the persisted request count).
  Future<bool> _isRequest(String conversationId) async =>
      (await _store.conversation(conversationId))?.folder ==
      Folder.FOLDER_REQUESTS;

  // --- internals -----------------------------------------------------------

  int get _effectivePageSize => _pageSize <= 0 ? 20 : math.min(_pageSize, 50);

  Future<pb.ListConversationsResponse?> _listConversationsUnlessRejected(
    Folder folder,
    String field, {
    String sinceToken = '',
    String pageToken = '',
  }) async {
    try {
      return await _listConversations(
        folder,
        sinceToken: sinceToken,
        pageToken: pageToken,
      );
    } on ValidationException catch (error) {
      if (error.field == field) return null;
      rethrow;
    }
  }

  /// One ListConversations RPC; at most one token may be set.
  Future<pb.ListConversationsResponse> _listConversations(
    Folder folder, {
    String sinceToken = '',
    String pageToken = '',
  }) async {
    final session = _store.session;
    final page = await _readCall(
      () => _apiClient.messaging.listConversations(
        pb.ListConversationsRequest(
          folder: folder,
          pageSize: _pageSize,
          sinceToken: sinceToken,
          pageToken: pageToken,
        ),
      ),
    );
    _reportServerRows(page.conversations, session, fromList: true);
    return page;
  }

  /// Hands each of [rows], straight from a server answer, to
  /// [onServerConversationRow] (see it for what may and may not come here),
  /// unless the cache session [session] that asked has ended. A throwing
  /// listener is reported by step name and never fails the read.
  void _reportServerRows(
    Iterable<pb.Conversation> rows,
    int session, {
    required bool fromList,
  }) {
    final listener = onServerConversationRow;
    if (listener == null || _store.session != session) return;
    for (final row in rows) {
      _callback(() => listener(row, fromList));
    }
  }

  Future<pb.ListMessagesResponse?> _listMessagesUnlessRejected(
    String conversationId,
    String field, {
    String sinceToken = '',
    String pageToken = '',
  }) async {
    try {
      return await _listMessages(
        conversationId,
        sinceToken: sinceToken,
        pageToken: pageToken,
      );
    } on ValidationException catch (error) {
      if (error.field == field) return null;
      rethrow;
    }
  }

  /// One ListMessages RPC; at most one token may be set.
  Future<pb.ListMessagesResponse> _listMessages(
    String conversationId, {
    String sinceToken = '',
    String pageToken = '',
  }) async {
    final session = _store.session;
    final page = await _readCall(
      () => _apiClient.messaging.listMessages(
        pb.ListMessagesRequest(
          conversationId: conversationId,
          pageSize: _pageSize,
          sinceToken: sinceToken,
          pageToken: pageToken,
        ),
      ),
    );
    // Only a FIRST page (no token of either kind) carries the server's
    // header; a since page or an older page is never a sight of one.
    // Only the header of the conversation asked for.
    if (sinceToken.isEmpty &&
        pageToken.isEmpty &&
        page.hasConversation() &&
        page.conversation.id == conversationId) {
      _reportServerRows([page.conversation], session, fromList: false);
    }
    return page;
  }

  /// People the caller may message, with the reason each is suggested
  /// (`ListMessageSuggestions`, `dm_suggestions`; the server caps [limit] at
  /// 20 and sends no token). Not run through the gate: its FEATURE_DISABLED
  /// names `dm_suggestions` and must not read as messaging being off.
  /// RATE_LIMITED is held like the list reads.
  Future<List<pb.MessageSuggestion>> listMessageSuggestions({
    int limit = 10,
  }) async {
    final held = _hold.check();
    if (held != null) throw held;
    try {
      final response = await guardApiCall(
        () => _apiClient.messaging.listMessageSuggestions(
          pb.ListMessageSuggestionsRequest(limit: limit),
        ),
      );
      return response.suggestions;
    } on RateLimitedException catch (error) {
      _hold.record(error);
      rethrow;
    }
  }

  /// A list read: held while the RATE_LIMITED hold is set, and a
  /// RATE_LIMITED answer is recorded in it.
  Future<T> _readCall<T>(Future<T> Function() call) async {
    final held = _hold.check();
    if (held != null) throw held;
    try {
      return await _gate.runRead(call);
    } on RateLimitedException catch (error) {
      _hold.record(error);
      rethrow;
    }
  }

  Future<T> _single<T>(String op, Future<T> Function() body) {
    final running = _inflight[op];
    if (running != null) return running as Future<T>;
    final future = _tail.catchError((Object _) {}).then((_) => body());
    _inflight[op] = future;
    _tail = future.then<void>((_) {}, onError: (Object _) {});
    future.whenComplete(() {
      if (identical(_inflight[op], future)) _inflight.remove(op);
    }).ignore();
    return future;
  }
}

/// The cached rows (as stored) and the ever-encrypted marks of one page's
/// ids. A class, not a record: a record's `toString` would print the ids.
class _KnownRows {
  const _KnownRows(this.rows, this.marked);

  final Map<String, pb.Conversation> rows;
  final Set<String> marked;
}

class _ThreadRefresh {
  const _ThreadRefresh(this.snapshot, this.newMessages);
  final ThreadSnapshot snapshot;
  final int newMessages;
}
