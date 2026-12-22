part of 'encrypted_messaging_impl.dart';

// Plan 5a Task 13b, step 13b-ii: the port's threads (gate items 27-30):
// one broadcast controller per ThreadRef, built from the vault only.

/// The rows a thread starts with, and what [EncryptedMessaging.loadOlder]
/// adds.
const int kThreadPage = 50;

/// How many of a conversation's newest reaction rows a thread read opens.
const int kReactionRowsRead = 500;

/// How many changes of pins are looked at, the newest.
const int kPinRowsRead = 200;

const EncryptedThread _emptyThread = EncryptedThread(
  security: ConversationSecurity(state: ConversationEncryptionState.ready),
);

/// One watched thread (gate item 29). The window starts at [kThreadPage]
/// stored rows plus every unsent row and every deferred row in it
/// ([entryOfDeferred], gate item 27); entries newest first; nothing at or
/// before `cleared_at`. Re-emits after every pipeline change of its
/// conversation and every session or device status change ([refresh],
/// single flight). Its first listener opens the conversation with the
/// coordinator ([E2eePipeline.opened]: the foreground sync, the
/// `cleared_at` read, reconciliation, the self-update check); the last one
/// leaving closes it and cancels nothing in flight. Errors are never
/// emitted: a failed read keeps the last emission (or emits an empty
/// thread that cannot send). Defines no `toString`.
class _Thread {
  _Thread(this._impl, this.ref) {
    _controller = StreamController<EncryptedThread>.broadcast(
      onListen: _firstListener,
      onCancel: _lastListener,
    );
  }

  final EncryptedMessagingImpl _impl;
  final ThreadRef ref;
  late final StreamController<EncryptedThread> _controller;

  int window = kThreadPage;
  EncryptedThread? _latest;

  /// What the last build opened of the window and the reactions: the next one
  /// decrypts only the rows that are new or changed (U5). Dropped with
  /// [_latest].
  final MessageRowCache _rows = MessageRowCache();
  final Map<String, (StoredMessage, List<ReactionSummary>, ThreadEntry)>
  _entries = {};

  /// The replies among them, with what they quote.
  final Map<String, (ThreadEntry, DecryptedMessage)> _replies = {};

  /// The conversation id of the last build (null: not known yet).
  String? _id;

  /// The id opened with the coordinator while someone listens.
  String? _opened;

  Future<void>? _building;
  bool _again = false;

  /// Each listener gets the latest thread at once, then every change.
  ///
  /// Branch review m1: a thread nobody listens to is not in the port's map
  /// and holds nothing decrypted ([_lastListener]). A stream object listened
  /// to again registers its thread again, or follows the thread another
  /// `watchThread` made for the same ref meanwhile; a thread closed by a
  /// vault change (L3) stays ended.
  Stream<EncryptedThread> get stream => Stream.multi((c) {
    _impl._checkVault();
    if (_controller.isClosed) {
      c.close();
      return;
    }
    final owner = _impl._threads.putIfAbsent(ref, () => this);
    if (!identical(owner, this)) {
      final sub = owner.stream.listen(c.add, onDone: c.close);
      c.onCancel = sub.cancel;
      return;
    }
    final latest = _latest;
    if (latest != null) c.add(latest);
    final sub = _controller.stream.listen(c.add, onDone: c.close);
    c.onCancel = sub.cancel;
  });

  /// Someone listens (branch review n2: `loadOlder` reads nothing else).
  bool get watched => _controller.hasListener;

  /// Whether a change of [conversationId] concerns this thread (a thread
  /// whose id is not known yet may be the one a send just bound).
  bool shows(String conversationId) => _id == null || _id == conversationId;

  void refreshIfWatched() {
    if (_controller.hasListener) unawaited(refresh());
  }

  /// Builds and emits; a call while a build runs makes exactly one more.
  Future<void> refresh() {
    final running = _building;
    if (running != null) {
      _again = true;
      return running;
    }
    return _building = _run();
  }

  Future<void> _run() async {
    try {
      do {
        _again = false;
        final thread = await _build();
        if (_controller.isClosed) return;
        // m1: a build that ends after the last listener left keeps nothing.
        if (!_controller.hasListener) {
          _forget();
          return;
        }
        if (thread != null) {
          _latest = thread;
          _controller.add(thread);
        }
        _open();
        armClock();
      } while (_again);
    } finally {
      _building = null;
    }
  }

  void _forget() {
    _rows.clear();
    _entries.clear();
    _replies.clear();
  }

  void _firstListener() => unawaited(refresh());

  /// The next moment the last build's state changes by the clock alone
  /// ([ConversationCryptoState.clockChangeAt]); null: none.
  DateTime? _clockAt;

  /// The one timer of this thread for [_clockAt] (cancel handle).
  void Function()? _cancelClock;

  /// (Re)arms the one clock timer: cancelled first, then armed only while
  /// someone listens and the last build named a moment, through the
  /// pipeline's own clock and timer seam (which arms nothing while paused
  /// or with no ready vault). The timer rebuilds the thread, which arms the
  /// next one. A moment already past fires at once; the rebuilt state names
  /// no past moment, so this cannot loop.
  void armClock() {
    _cancelClock?.call();
    _cancelClock = null;
    final at = _clockAt;
    if (at == null || !_controller.hasListener || _controller.isClosed) return;
    final pipeline = _impl._pipeline;
    final delay = at.difference(pipeline.clockNow());
    _cancelClock = pipeline.scheduleThreadClock(
      delay.isNegative ? Duration.zero : delay,
      () {
        _cancelClock = null;
        refreshIfWatched();
      },
    );
  }

  /// Closes the conversation with the coordinator, and (branch review m1)
  /// drops the decrypted window and this thread's entry in the port's map:
  /// the next first listener builds again from the vault anyway.
  void _lastListener() {
    final id = _opened;
    _opened = null;
    if (id != null) _impl._pipeline.closed(id);
    _latest = null;
    _forget();
    _again = false;
    _clockAt = null;
    _cancelClock?.call();
    _cancelClock = null;
    if (identical(_impl._threads[ref], this)) _impl._threads.remove(ref);
  }

  /// Opens the conversation once its id is known and someone listens.
  void _open() {
    final id = _id;
    if (id == null || _opened == id || !_controller.hasListener) return;
    final before = _opened;
    if (before != null) _impl._pipeline.closed(before);
    _opened = id;
    unawaited(_impl._pipeline.opened(id));
  }

  /// L3: the vault changed; the stream ends.
  void close() {
    _lastListener();
    unawaited(_controller.close());
  }

  /// Null: keep the last emission.
  Future<EncryptedThread?> _build() async {
    final impl = _impl;
    final parts = impl._pipeline.parts;
    // Only a build that reads the state names a clock moment: a failed or
    // id-less build keeps no old (maybe past) one, so no timer re-arms at
    // zero delay on every turn.
    _clockAt = null;
    if (parts == null) {
      // No ready vault: the port's empty thread (the pinned inertness
      // test), keeping the id it is addressed by; no clock moment.
      _clockAt = null;
      return EncryptedThread(
        conversationId: ref.conversationId,
        security: _emptyThread.security,
      );
    }
    try {
      final id = _id = await _idOf(parts);
      if (id == null) {
        final unsent = await impl.unsentEntries(ref) ?? _unsentOf(_latest);
        return EncryptedThread(
          entries: unsent,
          security: _emptyThread.security,
        );
      }
      return await _read(parts, id);
    } on Object catch (e, s) {
      if (EncryptedMessagingImpl._isBug(e)) {
        impl._pipeline.reportPortError('port.watchThread', s);
      }
      if (_latest != null) return null;
      return EncryptedThread(
        conversationId: _id,
        security: const ConversationSecurity(
          state: ConversationEncryptionState.ready,
          canSend: false,
        ),
      );
    }
  }

  /// K2: a recipient ref is bound once a send learned its id, or once the
  /// vault holds a pending init or a stored ref for that person.
  Future<String?> _idOf(PipelineParts parts) async {
    final c = ref.conversationId;
    if (c != null) return c;
    final recipient = ref.recipientUserId!;
    final bound = _impl._bound[recipient];
    if (bound != null) return bound;
    final init = await parts.starter.pendingInit(recipientUserId: recipient);
    final id =
        init?.conversationId ??
        await parts.known.conversationForPeer(parts.vault, recipient);
    if (id != null) _impl._bound[recipient] = id;
    return id;
  }

  Future<EncryptedThread> _read(PipelineParts parts, String id) async {
    final impl = _impl;
    final vault = parts.vault;
    // Reactions (audit PR 3.2): the conversation's reaction rows, newest
    // [kReactionRowsRead] (sealed content opened only for these). Read beside
    // the window, not after it: nothing is drawn before both are here.
    final [rows, reactionRows] = await Future.wait([
      vault.messages(id, limit: window + 1, cache: _rows),
      vault.messages(
        id,
        limit: kReactionRowsRead,
        onlyControlKind: StoredMessageControlKind.reaction,
        cache: _rows,
      ),
    ]);
    final hasMore = rows.length > window;
    final page = hasMore ? rows.sublist(0, window) : rows;
    final cleared = (await vault.conversation(id))?.sync.clearedAtMicros;
    final state = await parts.crypto.describeState(id);
    _clockAt = state.clockChangeAt;
    final security = securityOf(
      state,
      usable:
          parts.live &&
          !impl._pipeline.deviceKeys.stopsPipeline &&
          state.sendBlock != SendBlock.unavailable,
    );
    // A5 / gate 5.3: a request (received or sent) shows no system line.
    final lines =
        security.state != ConversationEncryptionState.pendingRequest &&
        !security.sentRequest;
    final reactions = reactionsOfStored(reactionRows);
    final entries = <ThreadEntry>[];
    final storedIds = <String>{};
    for (final r in page) {
      if (cleared != null && r.createdAtMicros <= cleared) continue;
      storedIds.add(r.messageId);
      if (r.kind == StoredMessageKind.system) {
        final line = lines ? lineOfStored(r) : null;
        if (line != null) entries.add(line);
      } else {
        entries.add(_entryOf(r, reactions[r.messageId] ?? const []));
      }
    }
    // Gate item 27: the deferred rows inside the window (all of them when
    // the window holds every stored row).
    final oldest = page.isEmpty ? null : page.last.createdAtMicros;
    for (final d in await parts.receiver.deferredView(id)) {
      if (storedIds.contains(d.id)) continue;
      if (hasMore && oldest != null && d.atMicros < oldest) continue;
      entries.add(entryOfDeferred(d));
    }
    final unsent =
        await impl.unsentEntries(ThreadRef.conversation(id)) ??
        _unsentOf(_latest);
    // Branch review m2, decision: the port's promise "nothing at or before
    // cleared_at" holds for own unsent rows too. A row kept after a
    // delete-for-me (the init discard answered `held`) stays in the vault,
    // since it may still go out, but this thread does not show it.
    for (final e in unsent) {
      if (cleared == null || e.at.microsecondsSinceEpoch > cleared) {
        entries.add(e);
      }
    }
    final unreadable = await _unreadable(parts, id);
    final quoted = await _quote(vault, id, entries, {
      for (final r in rows) r.messageId: r,
    }, cleared);
    final kept = {
      for (final r in rows) r.messageId,
      for (final r in reactionRows) r.messageId,
      ...quoted,
    };
    _rows.retain(kept);
    _entries.removeWhere((messageId, _) => !kept.contains(messageId));
    _replies.removeWhere((messageId, _) => !kept.contains(messageId));
    return EncryptedThread(
      conversationId: id,
      entries: _newestFirst(entries),
      hasMore: hasMore,
      security: security,
      unreadableUnsent: unreadable.all,
      setAsideUnsent: unreadable.aside,
      pinned: await _pinned(vault, id, cleared),
    );
  }

  /// The messages pinned here that can still be read.
  Future<List<PinnedMessage>> _pinned(
    SecureVault vault,
    String id,
    int? cleared,
  ) async {
    final changes = await vault.messages(
      id,
      limit: kPinRowsRead,
      onlyControlKind: StoredMessageControlKind.pin,
    );
    if (changes.isEmpty) return const [];
    final ids = pinnedAfter([
      for (final c in changes)
        (atMicros: c.createdAtMicros, id: c.messageId, content: c.content),
    ]);
    if (ids.isEmpty) return const [];
    final now = _impl._pipeline.clockNow().microsecondsSinceEpoch;
    final rows = {
      for (final r in await vault.messagesById(id, ids)) r.messageId: r,
    };
    final out = <PinnedMessage>[];
    for (final target in ids) {
      final r = rows[target];
      if (r == null ||
          r.kind != StoredMessageKind.message ||
          r.controlKind != StoredMessageControlKind.none ||
          r.state != StoredMessageState.visible ||
          r.deletedForMe ||
          (cleared != null && r.createdAtMicros <= cleared) ||
          (r.expiresAtMicros ?? now + 1) <= now) {
        continue;
      }
      out.add(
        PinnedMessage(messageId: target, line: snippetOf(entryOfStored(r))),
      );
      if (out.length == kMaxPinsShown) break;
    }
    return out;
  }

  /// Gives each reply among [entries] what it replies to: from [held], and
  /// from the vault for a message further up. Answers the ids read there.
  Future<Set<String>> _quote(
    SecureVault vault,
    String id,
    List<ThreadEntry> entries,
    Map<String, StoredMessage> held,
    int? cleared,
  ) async {
    final further = {
      for (final e in entries)
        if (e is DecryptedMessage &&
            e.replyToMessageId.isNotEmpty &&
            !held.containsKey(e.replyToMessageId))
          e.replyToMessageId,
    };
    final originals = {
      ...held,
      if (further.isNotEmpty)
        for (final r in await vault.messagesById(id, further, cache: _rows))
          r.messageId: r,
    };
    final now = _impl._pipeline.clockNow().microsecondsSinceEpoch;
    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      if (e is! DecryptedMessage || e.replyToMessageId.isEmpty) continue;
      final quote = quoteOf(
        e.replyToMessageId,
        originals[e.replyToMessageId],
        clearedAtMicros: cleared,
        nowMicros: now,
      );
      final before = _replies[e.id];
      final entry =
          before != null && identical(before.$1, e) && before.$2.quote == quote
          ? before.$2
          : e.withQuote(quote);
      _replies[e.id] = (e, entry);
      entries[i] = entry;
    }
    return further;
  }

  /// The entry of [r], the last build's while neither the row nor its
  /// reactions changed.
  ThreadEntry _entryOf(StoredMessage r, List<ReactionSummary> reactions) {
    final before = _entries[r.messageId];
    if (before != null &&
        identical(before.$1, r) &&
        sameReactions(before.$2, reactions)) {
      return before.$3;
    }
    final entry = entryOfStored(r, reactions: reactions);
    _entries[r.messageId] = (r, reactions, entry);
    return entry;
  }

  /// Gate item 18 (port additions): [id]'s outbox rows that do not open,
  /// which hold the conversation's sends, as the port's per-run handles
  /// (SA L2: never the keys). Not at or before `cleared_at` filtered: their
  /// time cannot be read, and they block all the same. A failed read keeps
  /// the last emission's (as item 17 does for the unsent rows).
  Future<({List<String> all, Set<String> aside})> _unreadable(
    PipelineParts parts,
    String id,
  ) async {
    try {
      final rows = await parts.sender.unreadableRows(
        id,
        peerRef: parts.known.peerOf(id),
      );
      // Only after a read that worked: a failed one keeps every handle.
      _impl._pruneUnreadable(id, [for (final r in rows) r.key]);
      return (
        all: List<String>.unmodifiable([
          for (final r in rows) _impl._unreadableHandle(id, r.key),
        ]),
        aside: {
          for (final r in rows)
            if (r.aside) _impl._unreadableHandle(id, r.key),
        },
      );
    } on Object catch (e, s) {
      if (EncryptedMessagingImpl._isBug(e)) {
        _impl._pipeline.reportPortError('port.watchThread.unreadable', s);
      }
      return (
        all: _latest?.unreadableUnsent ?? const <String>[],
        aside: _latest?.setAsideUnsent ?? const <String>{},
      );
    }
  }

  /// The unsent rows of the last emission (gate item 17: a failed read of
  /// the outbox is "not known now", so the bubbles stay).
  static List<DecryptedMessage> _unsentOf(EncryptedThread? t) => [
    for (final e in t?.entries ?? const <ThreadEntry>[])
      if (e is DecryptedMessage &&
          e.mine &&
          e.progress != SendProgress.delivered)
        e,
  ];

  /// Newest first, stable for equal times (the order they were added).
  static List<ThreadEntry> _newestFirst(List<ThreadEntry> entries) {
    final indexed = [for (var i = 0; i < entries.length; i++) (i, entries[i])];
    indexed.sort((a, b) {
      final c = b.$2.at.compareTo(a.$2.at);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
    return [for (final x in indexed) x.$2];
  }
}
