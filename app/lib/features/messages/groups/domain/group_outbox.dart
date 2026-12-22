part of 'group_crypto.dart';

// The outbox of an encrypted group (audit R3, flag `groups_outbox`): what this
// device wrote waits in its storage until the server has it.

/// A row the network failed on is tried again after this long at the soonest,
/// besides every reconnect, resume, push and open.
const Duration kGroupOutboxRetry = Duration(seconds: 30);

/// Something changed in the outbox of [groupId].
class GroupOutboxEvent {
  const GroupOutboxEvent(this.groupId, {this.sent, this.dropped});

  final String groupId;

  /// The server's row of a message that just left the outbox (it is stored).
  final pb.GroupMessage? sent;

  /// An edit, a reaction or a timer change was refused and is gone: it has no
  /// bubble that could say so.
  final AppException? dropped;
}

/// What one drain did.
class GroupDrain {
  const GroupDrain({this.sent = 0, this.retryAfter});

  final int sent;

  /// Something is left that may go out after this long. Null: the outbox is
  /// empty, or what is left waits for the user, a welcome or the vault.
  final Duration? retryAfter;
}

class _Drained {
  const _Drained.sent()
    : again = true,
      stale = false,
      sent = 1,
      retryAfter = null;
  const _Drained.again({this.stale = false})
    : again = true,
      sent = 0,
      retryAfter = null;
  const _Drained.stop([this.retryAfter])
    : again = false,
      stale = false,
      sent = 0;

  final bool again;

  /// The server said that the group moved on: the row is plain again.
  final bool stale;
  final int sent;
  final Duration? retryAfter;
}

/// The queue of messages to one group. A row goes
/// `plain → encrypted → sent (stored and deleted)`:
///
/// - `plain` → `encrypted` is one write with the ratchet state after the
///   encrypt, under a new key;
/// - an encrypted row is sent byte for byte under its key until the server
///   says what became of it. `STALE_EPOCH` under a key means the server never
///   stored it (a stored one is answered before the epoch is looked at), so it
///   goes back to plain and is encrypted again under another key;
/// - the message is stored and the row deleted in one write, with the answer
///   or with its echo in the list, whichever comes first.
///
/// Rows go out one at a time in the order they were written. A refused text
/// holds the ones behind it until the user sends it again or deletes it.
extension GroupOutbox on GroupCrypto {
  Stream<GroupOutboxEvent> get outboxEvents => _outboxEvents.stream;

  /// Whether a drain of [groupId] runs now.
  bool isDraining(String groupId) => _drains.containsKey(groupId);

  /// The typed refusal of the row [localId] in this run of the app.
  AppException? sendErrorOf(String localId) => _sendErrors[localId];

  Future<GroupOutboxRead> outbox(String groupId) => _store.outbox(groupId);
  Future<List<String>> outboxGroups() => _store.outboxGroups();

  /// Saves a text (or a photo with its caption) to go out. It answers once
  /// it is stored; [drain] sends it.
  Future<void> queueText(
    String groupId,
    String localId,
    String text, {
    String replyTo = '',
    pb.MessageAttachment? attachment,
    bool forwarded = false,
  }) => _queue(
    groupId,
    localId,
    (reportKey, rows) async => encodeMessageContent(
      text: text,
      reportKey: reportKey,
      replyToMessageId: replyTo,
      ttlSeconds: _queuedTtl(rows) ?? await _store.disappearingTtl(groupId),
      attachment: attachment,
      forwarded: forwarded,
    ),
  );

  Future<void> queueEdit(
    String groupId,
    String localId,
    String messageId,
    String newText,
  ) => _queue(groupId, localId, (reportKey, rows) async {
    final waiting = rows.where(
      (r) =>
          decodeMessageContentLenient(r.content).edit?.targetMessageId ==
          messageId,
    );
    if ((await _store.edits(groupId, messageId)).length + waiting.length >=
        kMaxEditsPerMessage) {
      throw const GroupCryptoException(GroupCryptoFailure.editLimit);
    }
    return encodeMessageContent(
      text: '',
      reportKey: reportKey,
      edit: pb.MessageEdit(targetMessageId: messageId, newText: newText),
    );
  });

  Future<void> queueReaction(
    String groupId,
    String localId,
    String messageId,
    String emoji, {
    bool remove = false,
  }) => _queue(
    groupId,
    localId,
    (reportKey, _) async => encodeMessageContent(
      text: '',
      reportKey: reportKey,
      reaction: pb.MessageReaction(
        targetMessageId: messageId,
        emoji: remove ? '' : emoji,
        remove: remove,
      ),
    ),
  );

  Future<void> queuePin(
    String groupId,
    String localId,
    String messageId, {
    required bool pinned,
  }) => _queue(
    groupId,
    localId,
    (reportKey, _) async => encodeMessageContent(
      text: '',
      reportKey: reportKey,
      pin: pb.MessagePin(targetMessageId: messageId, pinned: pinned),
    ),
  );

  Future<void> queueTimer(String groupId, String localId, int ttlSeconds) {
    if (!kGroupTimerChoices.contains(ttlSeconds)) {
      throw ArgumentError.value(ttlSeconds, 'ttlSeconds');
    }
    return _queue(
      groupId,
      localId,
      (reportKey, _) async => encodeMessageContent(
        text: '',
        reportKey: reportKey,
        ttlUpdate: pb.MessageTtlUpdate(ttlSeconds: Int64(ttlSeconds)),
      ),
    );
  }

  /// The timer as the user last set it, a change still in the outbox included.
  Future<int> timerWithQueued(String groupId) async =>
      _queuedTtl((await _store.outbox(groupId)).rows) ??
      await _store.disappearingTtl(groupId);

  static int? _queuedTtl(List<GroupOutboxRow> rows) {
    for (final r in rows.reversed) {
      final ttl = groupTimerChangeOf(r.content);
      if (ttl != null) return ttl;
    }
    return null;
  }

  /// Does not wait for the group's lock: a send that is waiting for a dead
  /// network must not hold up the next message.
  Future<void> _queue(
    String groupId,
    String localId,
    Future<Uint8List> Function(Uint8List reportKey, List<GroupOutboxRow> rows)
    content,
  ) async {
    final reportKey = await _engine().randomBytes(kReportKeyBytes);
    final key = await _newKey();
    await _store.write(() async {
      if (await _store.device() == null) {
        throw const GroupCryptoException(GroupCryptoFailure.unavailable);
      }
      final rows = (await _store.outbox(groupId)).rows;
      if (rows.any((r) => r.localId == localId)) return;
      final now = GroupCrypto._micros(_now());
      final last = rows.isEmpty ? 0 : rows.last.createdAtMicros;
      await _store.putOutbox(
        groupId,
        GroupOutboxRow(
          key: key,
          localId: localId,
          content: await content(reportKey, rows),
          // After every row before it, whatever the clock says.
          createdAtMicros: now > last ? now : last + 1,
        ),
      );
    });
    _outboxEvents.add(GroupOutboxEvent(groupId));
  }

  /// Sends what waits in [groupId], as far as it goes. One at a time per
  /// group; a call while one runs shares its answer, and the rows written
  /// meanwhile go out with it.
  Future<GroupDrain> drain(String groupId) {
    final running = _drains[groupId];
    if (running != null) {
      _drainAgain.add(groupId);
      return running;
    }
    final session = _session;
    late final Future<GroupDrain> run;
    run = _drainAll(groupId, session).whenComplete(() {
      if (!identical(_drains[groupId], run)) return;
      _drains.remove(groupId);
      _outboxEvents.add(GroupOutboxEvent(groupId));
    });
    return _drains[groupId] = run;
  }

  Future<GroupDrain> _drainAll(String groupId, int session) async {
    var sent = 0;
    var stale = 0;
    while (session == _session) {
      _drainAgain.remove(groupId);
      // The lock is let go between two rows: an open thread's sync goes first.
      final one = await _locks.run(groupId, () => _drainOne(groupId, session));
      sent += one.sent;
      stale = one.stale ? stale + 1 : 0;
      if (stale >= kGroupStaleRetries) {
        // A group that keeps moving: later, not in a loop.
        return GroupDrain(sent: sent, retryAfter: kGroupOutboxRetry);
      }
      if (one.again || _drainAgain.contains(groupId)) continue;
      return GroupDrain(sent: sent, retryAfter: one.retryAfter);
    }
    return GroupDrain(sent: sent);
  }

  Future<_Drained> _drainOne(String groupId, int session) async {
    if (session != _session) return const _Drained.stop();
    await _store.reviewOutbox(groupId);
    final read = await _store.outbox(groupId);
    var row = read.rows.firstOrNull;
    if (row == null || read.held || row.lastError != null) {
      return const _Drained.stop();
    }
    final hold = await _store.outboxHold(row.key, _now());
    if (hold != null && hold > Duration.zero) return _Drained.stop(hold);
    pb.Group? group;
    try {
      if (!row.encrypted) {
        if (await _editTooLate(groupId, row)) {
          return await _refuse(
            groupId,
            row,
            const ValidationException('This message can no longer be edited.'),
          );
        }
        group = await _prepareToSend(groupId);
        if (group == null) return const _Drained.stop(kGroupOutboxRetry);
        // The sync may have found that the row's group is gone, not the row.
        row = await _encryptRow(groupId, row);
      }
      group ??= await _api.getGroup(groupId);
    } on GroupCryptoException catch (e) {
      // Not joined (a welcome brings it back), a device that belongs to
      // nobody, no device yet: the row waits, and a sync that changes it
      // starts the next drain.
      if (e.failure != GroupCryptoFailure.notJoined) {
        return const _Drained.stop();
      }
      return await _isMember(groupId)
          ? const _Drained.stop()
          : _refuse(groupId, row!, const NotFoundException('group'));
    } on NotFoundException catch (e) {
      return _refuse(groupId, row!, e);
    } on AppException catch (e) {
      return _Drained.stop(retryAfterOf(e) ?? kGroupOutboxRetry);
    } on MlsException catch (e) {
      // Only a content no engine will ever take is the row's own fault.
      return e.code == MlsErrorCode.badInput
          ? _refuse(groupId, row!, const ValidationException('message'))
          : const _Drained.stop(kGroupOutboxRetry);
    }
    if (session != _session) return const _Drained.stop();
    return _sendRow(groupId, group, row, session);
  }

  /// Whether this user is still in the group, as far as is known now.
  Future<bool> _isMember(String groupId) async {
    try {
      final me = _ownUserId();
      return (await _api.getGroup(groupId)).members
          .any((m) => m.user.userId == me);
    } on NotFoundException {
      return false;
    } on AppException {
      return true;
    }
  }

  /// An edit that would arrive after its time is applied by nobody.
  Future<bool> _editTooLate(String groupId, GroupOutboxRow row) async {
    final edit = decodeMessageContentLenient(row.content).edit;
    if (edit == null) return false;
    final target = await _store.message(groupId, edit.targetMessageId);
    return target != null &&
        GroupCrypto._micros(_now()) - target.createdAtMicros >
            kMaxEditAgeMicros;
  }

  /// The ratchet state after the encrypt and the encrypted row, in one write.
  Future<GroupOutboxRow> _encryptRow(String groupId, GroupOutboxRow row) async {
    final key = await _newKey();
    final commitment = reportCommitment(row.content);
    return _store.write(() async {
      final device = await _device();
      final local = await _local(groupId);
      final enc = await _engine().encrypt(
        device.state,
        local.state,
        row.content,
      );
      final next = GroupOutboxRow(
        key: key,
        localId: row.localId,
        content: row.content,
        createdAtMicros: row.createdAtMicros,
        generation: local.generation,
        epoch: local.epoch,
        ciphertext: enc.ciphertext,
        reportCommitment: commitment,
        attempts: row.attempts,
      );
      await _store.putGroup(local.copyWith(state: enc.groupState));
      await _store.deleteOutbox(row.key);
      await _store.putOutbox(groupId, next);
      return next;
    });
  }

  Future<_Drained> _sendRow(
    String groupId,
    pb.Group group,
    GroupOutboxRow row,
    int session,
  ) async {
    if (!await _store.confirmStored(row.key)) {
      return const _Drained.stop(kGroupOutboxRetry);
    }
    if (session != _session) return const _Drained.stop();
    final pb.GroupMessage sent;
    try {
      sent = await _unknownOutcomeRetry(
        () => _api.send(
          pb.SendGroupMessageRequest(
            idempotencyKey: row.key,
            groupId: groupId,
            ciphertext: row.ciphertext,
            reportCommitment: row.reportCommitment,
            mlsGeneration: Int64(row.generation),
            mlsEpoch: Int64(row.epoch),
            controlMessage: _isControl(row.content),
          ),
        ),
      );
    } on StaleEpochException {
      if (session != _session) return const _Drained.stop();
      await _backToPlain(groupId, row);
      return const _Drained.again(stale: true);
    } on AppException catch (e) {
      if (session != _session) return const _Drained.stop();
      if (!sendOutcomeUnknown(e)) return _refuse(groupId, row, e);
      final wait = retryAfterOf(e);
      if (wait != null) {
        await _store.write(
          () => _store.holdOutbox(row.key, _now().add(wait), wait),
        );
      }
      return _Drained.stop(wait ?? kGroupOutboxRetry);
    }
    if (session != _session) return const _Drained.stop();
    await _keepOwnRow(groupId, group, sent, row);
    return const _Drained.sent();
  }

  static bool _isControl(Uint8List content) {
    final d = decodeMessageContentLenient(content);
    return d.edit != null ||
        d.reaction != null ||
        d.pin != null ||
        groupTimerChangeOf(content) != null;
  }

  Future<void> _backToPlain(String groupId, GroupOutboxRow row) async {
    final key = await _newKey();
    await _store.write(() async {
      await _store.deleteOutbox(row.key);
      await _store.putOutbox(
        groupId,
        GroupOutboxRow(
          key: key,
          localId: row.localId,
          content: row.content,
          createdAtMicros: row.createdAtMicros,
          attempts: row.attempts,
        ),
      );
    });
  }

  /// The message of [row] is the server's [sent]: stored, and the row deleted.
  Future<void> _keepOwnRow(
    String groupId,
    pb.Group group,
    pb.GroupMessage sent,
    GroupOutboxRow row,
  ) async {
    await _store.write(() async {
      if (sent.unsent) {
        // Taken back from another device while this one was offline.
        await _store.putMessage(GroupCrypto._removedRow(groupId, sent));
      } else {
        await _keep(
          groupId,
          group,
          sent,
          row.content,
          (await _device()).id,
          own: true,
        );
      }
      await _store.deleteOutbox(row.key);
    });
    _sendErrors.remove(row.localId);
    if (!sent.unsent) _noteExpiring(row.content);
    _outboxEvents.add(GroupOutboxEvent(groupId, sent: sent));
  }

  /// The server will not take [row]. A text keeps its bytes, its key and the
  /// reason; anything without a bubble goes, or it would hold the group's
  /// messages with nothing to tap.
  Future<_Drained> _refuse(
    String groupId,
    GroupOutboxRow row,
    AppException error,
  ) async {
    if (_isControl(row.content)) {
      await _store.write(() => _store.deleteOutbox(row.key));
      _outboxEvents.add(GroupOutboxEvent(groupId, dropped: error));
      return const _Drained.again();
    }
    _sendErrors[row.localId] = error;
    await _store.write(
      () => _store.putOutbox(
        groupId,
        _rowWith(
          row,
          attempts: row.attempts + 1,
          lastError: sendErrorName(error),
        ),
      ),
    );
    return const _Drained.stop();
  }

  static GroupOutboxRow _rowWith(
    GroupOutboxRow r, {
    int? attempts,
    required String? lastError,
  }) => GroupOutboxRow(
    key: r.key,
    localId: r.localId,
    content: r.content,
    createdAtMicros: r.createdAtMicros,
    generation: r.generation,
    epoch: r.epoch,
    ciphertext: r.ciphertext,
    reportCommitment: r.reportCommitment,
    attempts: attempts ?? r.attempts,
    lastError: lastError,
  );

  /// The user sends the refused row [localId] again (then call [drain]): the
  /// same bytes under the same key, or a first encrypt if it had none.
  Future<void> retryQueued(String groupId, String localId) =>
      _locks.run(groupId, () async {
        await _store.write(() async {
          for (final r in (await _store.outbox(groupId)).rows) {
            if (r.localId != localId || r.lastError == null) continue;
            await _store.putOutbox(groupId, _rowWith(r, lastError: null));
          }
        });
        _sendErrors.remove(localId);
        _outboxEvents.add(GroupOutboxEvent(groupId));
      });

  /// Deletes the row [localId] when it was not delivered as far as can be
  /// known: a row whose bytes may have arrived is looked for in the group
  /// first, and kept while that is not possible.
  Future<UnsentDiscard> discardQueued(String groupId, String localId) =>
      _locks.run(groupId, () async {
        Future<GroupOutboxRow?> find() async =>
            (await _store.outbox(groupId)).rows
                .where((r) => r.localId == localId)
                .firstOrNull;
        var row = await find();
        if (row == null) return UnsentDiscard.none;
        if (row.encrypted && row.lastError == null) {
          final GroupSyncReport report;
          try {
            report = await _syncLocked(groupId);
          } on AppException {
            return UnsentDiscard.held;
          }
          row = await find();
          if (row == null) return UnsentDiscard.delivered;
          if (!report.complete) return UnsentDiscard.held;
        }
        final key = row.key;
        await _store.write(() => _store.deleteOutbox(key));
        _sendErrors.remove(localId);
        _outboxEvents.add(GroupOutboxEvent(groupId));
        return UnsentDiscard.discarded;
      });

  /// Deletes the row [key] of [groupId], if it is one that does not open.
  Future<bool> deleteUnreadableQueued(String groupId, String key) async {
    final deleted = await _store.write(() async {
      final read = await _store.outbox(groupId);
      if (!read.unreadable.any((r) => r.key == key)) return false;
      await _store.deleteOutbox(key);
      return true;
    });
    if (deleted) _outboxEvents.add(GroupOutboxEvent(groupId));
    return deleted;
  }
}
