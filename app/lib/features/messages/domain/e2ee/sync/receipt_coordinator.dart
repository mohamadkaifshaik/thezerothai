import 'dart:async';

import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;

/// Callback that enqueues an encrypted MLS `RECEIPT` control message.
typedef ReceiptSender = Future<void> Function(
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
class ReceiptCoordinator {
  ReceiptCoordinator({
    required ReceiptSender sendReceipt,
    required ReadReceiptsEnabledCheck isReadReceiptsEnabled,
    Duration debounce = const Duration(milliseconds: 800),
  }) : _sendReceipt = sendReceipt,
       _isReadReceiptsEnabled = isReadReceiptsEnabled,
       _debounce = debounce;

  final ReceiptSender _sendReceipt;
  final ReadReceiptsEnabledCheck _isReadReceiptsEnabled;
  final Duration _debounce;

  final Map<String, _PendingBatch> _delivered = {};
  final Map<String, _PendingBatch> _read = {};
  bool _disposed = false;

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
    final batch = map.putIfAbsent(conversationId, _PendingBatch.new);
    if (messageId != null && messageId.isNotEmpty) {
      batch.messageIds.add(messageId);
    }
    if (watermarkUnixMs > batch.watermarkUnixMs) {
      batch.watermarkUnixMs = watermarkUnixMs;
    }
    batch.timer?.cancel();
    batch.timer = Timer(
      _debounce,
      () => unawaited(_flush(map, conversationId, kind)),
    );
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
      return;
    }
    final ids = batch.messageIds.toList(growable: false);
    if (ids.isEmpty && batch.watermarkUnixMs <= 0) return;
    try {
      await _sendReceipt(conversationId, kind, ids, batch.watermarkUnixMs);
    } catch (_) {
      // Best-effort control receipt; never crash UI or sync pipeline.
    }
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

class _PendingBatch {
  final Set<String> messageIds = <String>{};
  int watermarkUnixMs = 0;
  Timer? timer;
}
