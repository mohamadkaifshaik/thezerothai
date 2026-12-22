import 'dart:async';

import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;

/// Callback that enqueues an encrypted MLS `RECEIPT` control message. False:
/// not now (nothing was queued); the receipt is kept and tried again.
typedef ReceiptSender = Future<bool> Function(
  String conversationId,
  pb.MessageReceiptKind kind,
  List<String> messageIds,
  int watermarkUnixMs,
);

/// Privacy predicate returning whether outgoing READ receipts are enabled for
/// [conversationId] (combining per-conversation override and global setting).
typedef ReadReceiptsEnabledCheck = bool Function(String conversationId);

/// Debounced, privacy-preserving batch coordinator for E2EE `DELIVERED` and
/// `READ` MLS control receipts.
///
/// Coalesces multiple message IDs and advances the inclusive watermark within
/// [debounce] (default 800 ms) so decrypting or reading a burst of messages
/// sends ONE lightweight encrypted MLS control message.
///
/// With a [ReceiptStore] a receipt survives the app being killed before it was
/// queued (P0.4): it is stored as it is noted, and removed once its row is in
/// the outbox. Sending one twice is harmless (a receipt only moves forward).
class ReceiptCoordinator {
  ReceiptCoordinator({
    required ReceiptSender sendReceipt,
    required ReadReceiptsEnabledCheck isReadReceiptsEnabled,
    Duration debounce = const Duration(milliseconds: 800),
    ReceiptStore? store,
  }) : _store = store,
       _sendReceipt = sendReceipt,
       _isReadReceiptsEnabled = isReadReceiptsEnabled,
       _debounce = debounce;

  final ReceiptSender _sendReceipt;
  final ReadReceiptsEnabledCheck _isReadReceiptsEnabled;
  final Duration _debounce;
  final ReceiptStore? _store;

  final Map<String, _PendingBatch> _delivered = {};
  final Map<String, _PendingBatch> _read = {};
  bool _disposed = false;

  /// Batches given to [_sendReceipt] and not answered yet, still stored.
  final Map<String, List<_PendingBatch>> _sending = {};

  /// Counts [reset]: work of an earlier vault stops at its next step.
  int _run = 0;

  /// The conversations whose stored value is behind the memory, and the one
  /// loop that writes them.
  final Set<String> _unsaved = {};
  bool _saving = false;

  /// Records that incoming peer message(s) in [conversationId] were decrypted
  /// locally and schedules a batched `DELIVERED` receipt.
  void noteDelivered(
    String conversationId, {
    required String messageId,
    required int createdAtUnixMs,
  }) {
    if (_disposed || conversationId.isEmpty || messageId.isEmpty) return;
    _enqueue(
      _delivered,
      conversationId,
      pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_DELIVERED,
      messageId: messageId,
      watermarkUnixMs: createdAtUnixMs,
    );
  }

  /// Records that the user viewed messages in [conversationId] up to
  /// [watermarkUnixMs] and schedules a batched `READ` receipt if read receipts
  /// are enabled for this conversation.
  void noteRead(
    String conversationId, {
    String? messageId,
    required int watermarkUnixMs,
  }) {
    if (_disposed || conversationId.isEmpty || watermarkUnixMs <= 0) return;
    if (!_isReadReceiptsEnabled(conversationId)) return;
    _enqueue(
      _read,
      conversationId,
      pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_READ,
      messageId: messageId,
      watermarkUnixMs: watermarkUnixMs,
    );
  }

  void _enqueue(
    Map<String, _PendingBatch> map,
    String conversationId,
    pb.MessageReceiptKind kind, {
    String? messageId,
    required int watermarkUnixMs,
  }) {
    final batch = map.putIfAbsent(conversationId, () => _PendingBatch(kind));
    batch.add([
      if (messageId != null && messageId.isNotEmpty) messageId,
    ], watermarkUnixMs);
    batch.timer?.cancel();
    batch.timer = Timer(
      _debounce,
      () => unawaited(_flush(map, conversationId, kind)),
    );
    _save(conversationId);
  }

  Map<String, _PendingBatch> _of(pb.MessageReceiptKind kind) =>
      kind == pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_READ
      ? _read
      : _delivered;

  void _save(String conversationId) {
    if (_store == null || _disposed) return;
    _unsaved.add(conversationId);
    if (!_saving) unawaited(_saveAll());
  }

  Future<void> _saveAll() async {
    _saving = true;
    try {
      while (_unsaved.isNotEmpty) {
        final id = _unsaved.first;
        _unsaved.remove(id);
        final now = [
          ?_delivered[id],
          ?_read[id],
          ...?_sending[id],
        ].map((b) => b.pending).toList();
        try {
          await _store!.write(id, now);
        } catch (_) {
          // The vault is closed: what it holds is read at its next open.
        }
      }
    } finally {
      _saving = false;
    }
  }

  /// Takes up what an earlier launch stored and did not queue. Called at
  /// each open of the vault.
  Future<void> restore() async {
    final store = _store;
    if (store == null || _disposed) return;
    final run = _run;
    final Map<String, List<PendingReceipt>> all;
    try {
      all = await store.readAll();
    } catch (_) {
      return;
    }
    if (_disposed || run != _run) return;
    for (final MapEntry(key: id, value: receipts) in all.entries) {
      for (final r in receipts) {
        _keep(_of(r.kind), id, r);
      }
    }
  }

  void _keep(Map<String, _PendingBatch> map, String id, PendingReceipt r) {
    final batch = map.putIfAbsent(id, () => _PendingBatch(r.kind));
    batch.add(r.messageIds, r.watermarkUnixMs);
    batch.timer ??= Timer(_debounce, () => unawaited(_flush(map, id, r.kind)));
  }

  /// The vault closed or is another one: the memory of the old one goes. What
  /// was stored in it stays there.
  void reset() {
    _run++;
    for (final b in [..._delivered.values, ..._read.values]) {
      b.timer?.cancel();
    }
    _delivered.clear();
    _read.clear();
    _sending.clear();
    _unsaved.clear();
  }

  Future<void> _flush(
    Map<String, _PendingBatch> map,
    String conversationId,
    pb.MessageReceiptKind kind,
  ) async {
    if (_disposed) return;
    final batch = map.remove(conversationId);
    if (batch == null) return;
    batch.timer?.cancel();
    if (kind == pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_READ &&
        !_isReadReceiptsEnabled(conversationId)) {
      _save(conversationId);
      return;
    }
    final ids = batch.messageIds.toList(growable: false);
    if (ids.isEmpty && batch.watermarkUnixMs <= 0) return;
    final run = _run;
    (_sending[conversationId] ??= []).add(batch);
    var done = false;
    try {
      done = await _sendReceipt(
        conversationId,
        kind,
        ids,
        batch.watermarkUnixMs,
      );
    } catch (_) {
      // Best-effort control receipt; never crash UI or sync pipeline.
    }
    if (run != _run || _disposed) return;
    _sending[conversationId]?.remove(batch);
    if (_sending[conversationId]?.isEmpty ?? false) {
      _sending.remove(conversationId);
    }
    if (!done) {
      // Kept with no timer of its own: the next one noted here, or the next
      // [restore] or [flushAll], takes it along.
      map
          .putIfAbsent(conversationId, () => _PendingBatch(kind))
          .add(ids, batch.watermarkUnixMs);
    }
    _save(conversationId);
  }

  /// Flushes all pending batches immediately (e.g., on app pause).
  Future<void> flushAll() async {
    final deliveredIds = _delivered.keys.toList(growable: false);
    final readIds = _read.keys.toList(growable: false);
    for (final id in deliveredIds) {
      await _flush(
        _delivered,
        id,
        pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_DELIVERED,
      );
    }
    for (final id in readIds) {
      await _flush(_read, id, pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_READ);
    }
  }

  void dispose() {
    _disposed = true;
    for (final b in _delivered.values) {
      b.timer?.cancel();
    }
    for (final b in _read.values) {
      b.timer?.cancel();
    }
    _delivered.clear();
    _read.clear();
  }
}

/// The most ids one receipt names, the newest kept: an encrypted message holds
/// little more. The watermark covers the others.
const int kReceiptIdsMax = 64;

class _PendingBatch {
  _PendingBatch(this.kind);

  final pb.MessageReceiptKind kind;
  final Set<String> messageIds = <String>{};
  int watermarkUnixMs = 0;
  Timer? timer;

  void add(Iterable<String> ids, int watermark) {
    messageIds.addAll(ids);
    while (messageIds.length > kReceiptIdsMax) {
      messageIds.remove(messageIds.first);
    }
    if (watermark > watermarkUnixMs) watermarkUnixMs = watermark;
  }

  PendingReceipt get pending =>
      PendingReceipt(kind, [...messageIds], watermarkUnixMs);
}

/// A receipt that is owed and not in the outbox yet.
class PendingReceipt {
  const PendingReceipt(this.kind, this.messageIds, this.watermarkUnixMs);

  final pb.MessageReceiptKind kind;
  final List<String> messageIds;
  final int watermarkUnixMs;
}

/// Where owed receipts wait across an app restart.
abstract interface class ReceiptStore {
  /// Replaces what is stored of [conversationId]; empty removes it.
  Future<void> write(String conversationId, List<PendingReceipt> receipts);

  Future<Map<String, List<PendingReceipt>>> readAll();
}
