part of 'messaging_repository.dart';

/// One folder read, including its continuation pages. A deletion invalidates
/// the whole response so neither its rows nor its cursor can be committed.
class _ConversationPager {
  _ConversationPager(this._repository, this._revision);
  final MessagingRepository _repository;
  final int _revision;
  MessagingStore get _store => _repository._store;
  bool _current(int session) =>
      session == _store.session && _revision == _repository._folderRevision;

  Future<ConversationsSnapshot> _snapshot(Folder folder, int session) async {
    if (session != _store.session) return const ConversationsSnapshot();
    final snapshot = await _store.readConversations(folder);
    return session == _store.session ? snapshot : const ConversationsSnapshot();
  }

  Future<bool> _append(
    Folder folder,
    int session,
    pb.ListConversationsResponse page,
  ) async {
    final known = await _repository._knownRows(page.conversations);
    if (!_current(session)) return false;
    final reported = <String>{};
    final marks = <String>{};
    await _store.applyConversationsOlder(
      folder,
      items: _repository._stickyConversations(
        page.conversations,
        known,
        reported,
        marks,
      ),
      nextPageToken: page.nextPageToken,
      session: session,
      encryptedIds: marks,
    );
    _repository._report(reported, session);
    return true;
  }

  /// First open / resume / push received / pull-to-refresh of [folder].
  ///
  /// Decision: ListConversations has no `gap_page_token`. A `since` answer
  /// that fills a whole page may hide more, so the first page is reloaded
  /// (a cold open) instead of guessing.
  Future<ConversationsResult> refreshConversations(Folder folder) {
    final session = _store.session;
    return _repository._single(
      'conversations:$_revision:${folder.value}',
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
    final state = await _snapshot(folder, session);
    if (!_current(session)) return ConversationsResult(state);
    if (state.sinceToken.isEmpty) {
      return _conversationsColdOpen(folder, session);
    }
    final page = await _repository._listConversationsUnlessRejected(
      folder,
      'since_token',
      sinceToken: state.sinceToken,
    );
    if (!_current(session)) {
      return ConversationsResult(await _snapshot(folder, session));
    }
    if (page == null) {
      await _store.clearConversationsSince(folder, session: session);
      return _conversationsColdOpen(folder, session);
    }
    if (page.conversations.length >= _repository._effectivePageSize) {
      return _conversationsColdOpen(folder, session);
    }
    // INBOX only: 0 is authoritative there. REQUESTS never carries it.
    final int? requestCount = folder == Folder.FOLDER_INBOX
        ? page.requestCount.toInt()
        : null;
    final known = await _repository._knownRows(page.conversations);
    if (!_current(session)) {
      return ConversationsResult(await _snapshot(folder, session));
    }
    final moved = _requestStateMoved(folder, page.conversations, known);
    final reported = <String>{};
    final marks = <String>{};
    await _store.applyConversationsRefresh(
      folder,
      items: _repository._stickyConversations(
        page.conversations,
        known,
        reported,
        marks,
      ),
      sinceToken: page.sinceToken,
      session: session,
      requestCount: requestCount,
      requestCountGeneration: generation,
      encryptedIds: marks,
    );
    await _noteArchived(folder, page, session);
    _repository._report(reported, session);
    if (moved && _current(session)) _repository._notifyConversationsChanged();
    final snapshot = await _snapshot(folder, session);
    return ConversationsResult(
      snapshot,
      requestCount: requestCount == null ? null : snapshot.requestCount,
    );
  }

  /// The archive's size comes with the INBOX.
  Future<void> _noteArchived(
    Folder folder,
    pb.ListConversationsResponse page,
    int session,
  ) async {
    if (folder != Folder.FOLDER_INBOX) return;
    await _store.setArchivedCount(page.archivedCount.toInt(), session: session);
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
    if (!_current(session)) {
      return ConversationsResult(await _snapshot(folder, session));
    }
    final page = await _repository._listConversations(folder);
    if (!_current(session)) {
      return ConversationsResult(await _snapshot(folder, session));
    }
    // The pinned ones that are further down come with the first page.
    final items = [...page.conversations, ...page.pinned];
    final known = await _repository._knownRows(items);
    if (!_current(session)) {
      return ConversationsResult(await _snapshot(folder, session));
    }
    final moved = _requestStateMoved(folder, items, known);
    final reported = <String>{};
    final marks = <String>{};
    await _store.applyConversationsColdOpen(
      folder,
      items: _repository._stickyConversations(items, known, reported, marks),
      sinceToken: page.sinceToken,
      nextPageToken: page.nextPageToken,
      session: session,
      requestCount: folder == Folder.FOLDER_INBOX
          ? page.requestCount.toInt()
          : null,
      encryptedIds: marks,
    );
    await _noteArchived(folder, page, session);
    _repository._report(reported, session);
    final snapshot = await _keepPagingConversations(
      folder,
      session,
      await _snapshot(folder, session),
      empty: page.conversations.isEmpty,
    );
    if (moved && _current(session)) _repository._notifyConversationsChanged();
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
    return _repository._single(
      'conversations-older:$_revision:${folder.value}',
      () async {
        final state = await _snapshot(folder, session);
        if (!_current(session) || state.olderPageToken.isEmpty) return state;
        final page = await _repository._listConversationsUnlessRejected(
          folder,
          'page_token',
          pageToken: state.olderPageToken,
        );
        if (!_current(session)) return _snapshot(folder, session);
        if (page == null) {
          return (await _conversationsColdOpen(folder, session)).snapshot;
        }
        if (!await _append(folder, session, page)) {
          return _snapshot(folder, session);
        }
        return _keepPagingConversations(
          folder,
          session,
          await _snapshot(folder, session),
          empty: page.conversations.isEmpty,
        );
      },
    );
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
      if (!_current(session)) return _snapshot(folder, session);
      if (!wasEmpty || current.olderPageToken.isEmpty) break;
      final page = await _repository._listConversationsUnlessRejected(
        folder,
        'page_token',
        pageToken: current.olderPageToken,
      );
      if (!_current(session)) return _snapshot(folder, session);
      if (page == null) break;
      if (!await _append(folder, session, page)) {
        return _snapshot(folder, session);
      }
      current = await _snapshot(folder, session);
      wasEmpty = page.conversations.isEmpty;
    }
    return current;
  }
}
