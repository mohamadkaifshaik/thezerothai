part of 'e2ee_pipeline.dart';

/// Plan 5a Task 13b: the parts of ONE open vault as the port reads them
/// ([E2eePipeline.parts]). A view, not a copy: [live] turns false once the
/// vault closes or changes, and the port then answers as with no vault.
/// Defines no `toString`.
class PipelineParts {
  PipelineParts._(this._p);

  final _Parts _p;

  SecureVault get vault => _p.vault;
  bool get live => _p.live;
  ConversationCrypto get crypto => _p.crypto;
  EncryptedSender get sender => _p.sender;
  GroupStarter get starter => _p.starter;
  KnownConversations get known => _p.known;
  RemovalQueueRunner get runner => _p.runner;
  MessageReceiver get receiver => _p.receiver;
  KeysRepository get keys => _p._p._keys;
  CryptoEngine engine() => _p._p._engine();

  /// An incoming request the user has not accepted, by the rule
  /// [ConversationCrypto.describeState] uses for `incomingRequest` (the
  /// context's sight, else "not accepted" reads as incoming: fail closed),
  /// without its other reads. Throws as the vault's read does.
  Future<bool> unacceptedIncoming(String conversationId) async {
    final record = await vault.conversation(conversationId);
    if (record?.sync.requestAccepted ?? false) return false;
    return _p.contexts.of(conversationId).incomingRequest ?? true;
  }
}

/// The pipeline's parts for ONE vault: one of each per session (gate items
/// 1-14), built in the order each needs the others, with every seam a gate
/// names wired here (15-20, 44, 45, 48, 67). See [E2eePipeline].
class _Parts {
  _Parts(this._p, this.vault) {
    final session = _p._session;
    final CryptoEngine Function() engine = _p._engine;
    final now = _p._now;
    final report = _p._onUnexpectedError;
    // Message controls: every change may have stored a disappearing
    // message, so the expiry sweeper looks again (it arms one timer for the
    // soonest expiry and wipes what is due).
    void onChanged(String id) {
      _p._onPartChanged(id);
      _sweepSoon();
    }

    final keys = _p._keys;
    final messaging = _p._messaging;
    final deviceKeys = _p._deviceKeys;
    // Gate item 15: every pipeline `removedElsewhere` seam gets the same
    // fact, which fails closed while it is not known.
    bool stops() => deviceKeys.stopsPipeline;
    int ownDevices() => directory.ownDeviceCount;

    // Gate item 7: the budgets are divided by the own-device count (two own
    // devices halve the calls per minute); the receiver's probes have their
    // own read budget.
    final scale = _p._budgetScale;
    directoryBudget = SyncBudget(
      perMinute: kDirectoryCallsPerMinute * scale,
      ownDeviceCount: ownDevices,
      now: now,
    );
    syncBudget = SyncBudget(
      perMinute: kSyncCallsPerMinute * scale,
      ownDeviceCount: ownDevices,
      now: now,
    );
    readBudget = SyncBudget(
      perMinute: kMlsReadCallsPerMinute * scale,
      ownDeviceCount: ownDevices,
      now: now,
    );
    directory = DeviceDirectory(keys: keys, budget: directoryBudget, now: now);
    known = KnownConversations(session: session);
    // Gate item 10: the ledger's (and the starter's) clock is the device
    // clock, never one adjusted to the server.
    ledger = DailyLedger(session: session, now: now, onUnexpectedError: report);
    crypto = ConversationCrypto(
      session: session,
      engine: engine,
      messaging: messaging,
      directory: directory,
      syncBudget: syncBudget,
      locks: locks,
      contexts: contexts,
      known: known,
      ledger: ledger,
      now: now,
      onChanged: onChanged,
      removedElsewhere: stops,
      onUnexpectedError: report,
    );
    receiver = MessageReceiver(
      crypto: crypto,
      session: session,
      engine: engine,
      messaging: messaging,
      syncBudget: syncBudget,
      readBudget: readBudget,
      locks: locks,
      contexts: contexts,
      now: now,
      onChanged: onChanged,
      ledger: ledger,
      onUnexpectedError: report,
    );
    // Gate item 2: one receiver per session, the crypto's sink.
    crypto.sink = receiver;
    receiver.onPeerMessageStored = (id, mid, at) =>
        _p.onPeerMessageStored?.call(id, mid, at);
    // Gate items 17-19: late-bound, built before the runner.
    final wasRemovedByUser = wasRemovedByUserOf(() => _runner);
    sender = EncryptedSender(
      crypto: crypto,
      receiver: receiver,
      session: session,
      engine: engine,
      messaging: messaging,
      locks: locks,
      contexts: contexts,
      now: now,
      onChanged: onChanged,
      // Gate item 48.
      acceptForReplyLocked: (id, {required priority}) =>
          upkeep.acceptForReplyLocked(id, priority: priority),
      removedElsewhere: stops,
      schedule: _p._scheduleFire,
      onUnexpectedError: report,
    );
    commits = CommitRunner(
      crypto: crypto,
      receiver: receiver,
      session: session,
      engine: engine,
      messaging: messaging,
      ledger: ledger,
      locks: locks,
      contexts: contexts,
      now: now,
      onChanged: onChanged,
      removedElsewhere: stops,
      schedule: _p._scheduleCancellable,
      onUnexpectedError: report,
    );
    upkeep = MembershipUpkeep(
      commits: commits,
      receiver: receiver,
      ledger: ledger,
      crypto: crypto,
      session: session,
      engine: engine,
      messaging: messaging,
      keys: keys,
      directory: directory,
      known: known,
      locks: locks,
      contexts: contexts,
      now: now,
      onChanged: onChanged,
      ownUserId: _p._ownUserId,
      removedElsewhere: stops,
      wasRemovedByUser: wasRemovedByUser,
      schedule: _p._scheduleCancellable,
      onUnexpectedError: report,
    );
    // Gate item 5: built after the upkeep; its constructor sets the
    // upkeep's queuedRemovals, removedKeyOf and removedByUser.
    runner = _runner = RemovalQueueRunner(
      keys: keys,
      directory: directory,
      commits: commits,
      upkeep: upkeep,
      receiver: receiver,
      crypto: crypto,
      session: session,
      engine: engine,
      locks: locks,
      contexts: contexts,
      now: now,
      removedElsewhere: stops,
      // Gate item 16: only a DEVICE_REMOVED answer stops a user removal,
      // never an unreadable marker (SA L8).
      removedDefinitely: () => deviceKeys.removedElsewhere,
      schedule: _p._scheduleCancellable,
      onUnexpectedError: report,
      onRemovalSignedOutAll: _p._onRemovalSignedOutAll,
    );
    // Gate item 3: one starter per session (its constructor sets the
    // crypto's single callbacks).
    starter = GroupStarter(
      crypto: crypto,
      sender: sender,
      receiver: receiver,
      session: session,
      engine: engine,
      messaging: messaging,
      keys: keys,
      directory: directory,
      ledger: ledger,
      known: known,
      syncBudget: syncBudget,
      locks: locks,
      contexts: contexts,
      now: now,
      onChanged: onChanged,
      removedElsewhere: stops,
      ownUserId: _p._ownUserId,
      publicIdsOff: _p._publicIdsOff,
      wasRemovedByUser: wasRemovedByUser,
      schedule: _p._scheduleFire,
      onUnexpectedError: report,
    );
    // Gate item 20 (SA L6): a reset's settle, here or by the join path,
    // starts a removal pass (a removal queued mid-reset waited for it).
    starter.onResetSettled = _resetEnded;
    final forget = crypto.onOwnResetEnded;
    crypto.onOwnResetEnded = (id) {
      forget?.call(id);
      _resetEnded(id);
    };
    // Gate item 44.
    contexts
      ..onAcceptedSeen = upkeep.noteAcceptedSeen
      // Gate items 45 and 67.
      ..onRowNoted = _rowNoted;
    // Gate item 11: the pipeline's ONE known set and key history.
    reset = DeviceReset(
      session: session,
      deviceKeys: deviceKeys,
      contexts: contexts,
      keyHistory: crypto.keyHistory,
      known: known,
    );
    sync = SyncCoordinator(
      work: _Work(this),
      now: now,
      schedule: _p._scheduleCancellable,
      onUnexpectedError: report,
    );
    _expiry = ExpirationSweeper.fromSession(
      session: session,
      locks: locks,
      now: now,
      onChanged: _p._onPartChanged,
    );
    _repairThenSweep();
  }

  /// What a version 3 app left in this vault is put right, then the expiry
  /// sweep runs (it sees the edits the repair gave an expiry). Unawaited, in
  /// the root zone, as [_sweepSoon].
  void _repairThenSweep() {
    final repair = ControlRepair(
      session: _p._session,
      locks: locks,
      onChanged: _p._onPartChanged,
    );
    Zone.root.run(() {
      unawaited(
        // After this constructor: the parts are [live] once it returned.
        Future.microtask(() => repair.run(vault, live: () => live))
            .catchError((Object e, StackTrace s) {
              if (e is! StateError) _p._report('pipeline.controlRepair', s);
            })
            .whenComplete(_sweepSoon),
      );
    });
  }

  /// Runs the expiry sweeper in the root zone, unawaited (it takes the
  /// conversation lock itself, so never inside a caller's lock). A vault
  /// that changed meanwhile is not an error; anything else is reported by
  /// step name.
  void _sweepSoon() {
    final expiry = _expiry;
    if (_disposed || expiry == null) return;
    Zone.root.run(() {
      unawaited(
        expiry.sweepNow().then<void>((_) {}).catchError((
          Object e,
          StackTrace s,
        ) {
          if (e is! StateError) _p._report('pipeline.expiry', s);
        }),
      );
    });
  }

  final E2eePipeline _p;
  final SecureVault vault;

  final ConversationLocks locks = ConversationLocks();
  final ConversationContexts contexts = ConversationContexts();
  late final SyncBudget directoryBudget;
  late final SyncBudget syncBudget;
  late final SyncBudget readBudget;
  late final DeviceDirectory directory;
  late final KnownConversations known;
  late final DailyLedger ledger;
  late final ConversationCrypto crypto;
  late final MessageReceiver receiver;
  late final EncryptedSender sender;
  late final CommitRunner commits;
  late final MembershipUpkeep upkeep;
  late final RemovalQueueRunner runner;
  RemovalQueueRunner? _runner;
  late final GroupStarter starter;
  late final DeviceReset reset;
  late final SyncCoordinator sync;
  ExpirationSweeper? _expiry;

  bool _disposed = false;

  /// [vault] is still the open one and these parts still the pipeline's.
  bool get live =>
      !_disposed &&
      identical(_p._parts, this) &&
      identical(_p._session.vault, vault);

  void _resetEnded(String conversationId) {
    if (!live) return;
    Zone.root.run(() => unawaited(runner.runPass()));
  }

  /// A `ListMessages` header or an inbox row read from the server in this
  /// run (`ConversationContexts.onRowNoted`; never inside a `runWrite`
  /// body). Called synchronously, maybe under the conversation lock: it
  /// waits for nothing.
  void _rowNoted(pb.Conversation row) {
    if (!live) return;
    final peer = row.hasPeer() ? row.peer.userId : '';
    if (row.canReply && peer.isNotEmpty) directory.markUsable(peer);
    Zone.root.run(() => unawaited(runner.noteConversation(row.id)));
    // Review m1: the coordinator's work (a poll, a refresh, a timer it
    // arms) must not inherit a zone that reads as holding the lock.
    Zone.root.run(() => sync.onInboxRow(row));
  }

  /// `conversationsChanged`: the cached inbox rows are read again (no
  /// network). A cached row is no sight (review m5, audit L6): only its
  /// peer reference is taken; its `can_reply` true un-parks the peer's
  /// lookups and asks the removal queue to un-park (which reads the
  /// server-read `canReply` itself), and an encrypted row with no group
  /// here may poll welcomes. Watched threads are refreshed.
  Future<void> rereadInbox() async {
    if (!live) return;
    final rows = (await _p._messaging.cachedConversations(Folder.FOLDER_INBOX))
        .conversations;
    if (!live) return;
    for (final row in rows) {
      if (row.id.isEmpty) continue;
      contexts.note(row, peerOnly: true);
      final peer = row.hasPeer() ? row.peer.userId : '';
      if (row.canReply && peer.isNotEmpty) {
        directory.markUsable(peer);
        await runner.noteConversation(row.id);
        if (!live) return;
      }
      sync.onInboxRow(row);
    }
    sync.refreshWatched();
  }

  /// Gate item 43: the upkeep's acceptance steps, then the runner's.
  Future<void> accepted(String conversationId) async {
    if (!live) return;
    await upkeep.onAccepted(conversationId);
    if (!live) return;
    await runner.onAccepted(conversationId);
  }

  /// Gate item 47: under the conversation lock, ONE `runWrite` body and
  /// ONE transaction: every stored message and outbox row of
  /// [conversationId] goes, `cleared_at` becomes [atMicros] (never moved
  /// back), and the receiver's deferred items up to it are purged in the
  /// same transaction (a durable mark stays: a deleted message is never
  /// decrypted later). The group, the marks, the rest of the sync record and
  /// the known set stay.
  ///
  /// Review m4: a provisional group's init row (addressed by conversation
  /// or by recipient) is the starter's: it is never deleted here, under the
  /// starter's resume. After the transaction the starter's discard decides
  /// ([GroupStarter.discardInit]); when it discards, the row (now the
  /// sender's, failed) is discarded too. When the server may still hold
  /// the init (`held`, `notDecided`, `settled`) the first message cannot be
  /// recalled and its row stays.
  ///
  /// Fix wave ruling 6 (security audit L3): only the messages stored up to
  /// [upTo] (the newest stored when the user deleted, by the message's own
  /// time, never the device clock; null: the newest stored now, read under
  /// the lock) are deleted; a message that arrived since stays.
  Future<void> deleteLocal(
    String conversationId,
    int atMicros, {
    int? upTo,
  }) async {
    // Review I2: not made is never "done" (the caller keeps it remembered).
    if (!live) throw StateError('The vault changed.');
    final id = conversationId;
    final init = await starter.pendingInit(conversationId: id);
    await locks.run(id, () async {
      await _p._session.runWrite((v) async {
        if (!identical(v, vault)) throw StateError('The vault changed.');
        final read = await v.outbox(conversationId: id);
        final rows = [
          for (final r in read.items)
            if (r.init == null) r,
        ];
        // Port additions, CR m3. Decision: the conversation's unsent rows
        // that no longer open go too. Why: the user deleted the
        // conversation's unsent rows, nothing of such a row can ever be
        // sent, and left alone it would hold every later message to the
        // same person (the id is fixed per pair) until found and deleted.
        final unreadable = read.unreadableKeys;
        final record = await v.conversation(id);
        final sync = record?.sync ?? const ConversationSync();
        final before = sync.clearedAtMicros;
        final cleared = before != null && before > atMicros ? before : atMicros;
        // Final round, ruling 1: this device's own delete time, on the
        // device clock (the starter's resend check reads only this one).
        final localBefore = sync.localClearedAtMicros;
        final localCleared = localBefore != null && localBefore > atMicros
            ? localBefore
            : atMicros;
        final bound = upTo ?? await _newestIn(v, id);
        await v.transaction((tx) async {
          await tx.deleteConversation(id, upToCreatedAtMicros: bound);
          for (final r in rows) {
            await tx.deleteOutbox(r.idempotencyKey);
          }
          for (final key in unreadable) {
            await tx.deleteOutbox(key);
          }
          await tx.putConversationSync(
            id,
            sync.copyWith(
              clearedAtMicros: cleared,
              localClearedAtMicros: localCleared,
            ),
          );
          await receiver.purgeDeferredIn(v, tx, id, cleared);
        });
      });
    });
    _p._onPartChanged(id);
    // Fix round 2 (r1-I1): the local delete above needs no device; the init
    // discard below makes MLS calls, so it runs only for a started pipeline
    // (usable device, not removed elsewhere) and is owed otherwise.
    if (init != null && live) await _p._discardOrOwe(this, id);
  }

  /// The newest stored message's time of [conversationId] in the open
  /// vault (-1: none, so a bound of it deletes nothing; null: not readable
  /// now, so the delete reads it itself). Never throws.
  Future<int?> newestStoredAt(String conversationId) async {
    try {
      if (!live) return null;
      return await _newestIn(vault, conversationId);
    } on Object {
      return null;
    }
  }

  /// -1 when nothing is stored. Final round, ruling 2 (code review n1):
  /// null (no bound: every stored message goes) when the newest row reads
  /// time 0, which only a damaged sort key gives; a bound of 0 would turn
  /// the user's delete into "delete nothing". [newestStoredAt] then answers
  /// null too, so the delete reads it again under the lock.
  static Future<int?> _newestIn(SecureVault v, String id) async {
    final newest = await v.messages(id, limit: 1);
    if (newest.isEmpty) return -1;
    final at = newest.first.createdAtMicros;
    return at <= 0 ? null : at;
  }

  /// The starter's discard of [conversationId]'s pending init (outside the
  /// conversation lock: the discard takes it). True when decided: no init
  /// is left, or the discard answered `discarded`, `held`, `settled` or
  /// `none` (a `held` or `settled` init may land or has landed: the first
  /// message cannot be recalled). False for `notDecided` (try again later).
  ///
  /// Re-review r1-n1: a `settled` answer drains the conversation at user
  /// priority (inside `discardInit`). That is harmless here: after the
  /// delete no other row of it is left to send, and this is the device's
  /// own start, not an incoming request, so no accept can follow.
  Future<bool> discardPendingInit(String conversationId) async {
    if (!live) return false;
    final init = await starter.pendingInit(conversationId: conversationId);
    if (init == null || !live) return init == null;
    final answer = await starter.discardInit(conversationId);
    if (answer == InitDiscard.notDecided) return false;
    if (answer == InitDiscard.discarded && live) {
      await sender.discard(init.localId);
      _p._onPartChanged(conversationId);
    }
    return true;
  }

  /// Sign-out, a user change or a new vault (gate item 41): every part's
  /// memory of this run goes and the coordinator stops.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    sync.stop();
    _expiry?.dispose();
    starter.reset();
    commits.reset();
    upkeep.reset();
    runner.reset();
    sender.reset();
    contexts.clear();
    directory.clear();
    known.clear();
    syncBudget.reset();
    readBudget.reset();
    directoryBudget.reset();
  }
}
