import 'dart:async';

import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/vault_session.dart';

import '../conversation/conversation_locks.dart';

/// Minimum reschedule delay to avoid hot-looping on clock skew.
const Duration kMinSweepDelay = Duration(seconds: 1);

/// Maximum timer horizon before re-checking `nextExpirationMicros`.
const Duration kMaxSweepDelay = Duration(hours: 24);

/// Client-side background sweeper for disappearing (ephemeral TTL) messages,
/// and for edits and deletes that waited too long for their message.
///
/// Always obeys the strict vault lock order:
///   `ConversationLocks.run(convId)` -> `VaultSession.runWrite(...)`.
///
/// Queries `vault_messages` via the `vault_messages_by_expires` index, wipes
/// sealed plaintext content for expired rows, notifies [onChanged] for each
/// affected conversation, and schedules a single lightweight [Timer] for the
/// next soonest `expires_at`.
class ExpirationSweeper {
  ExpirationSweeper({
    required SecureVault? Function() vault,
    required Future<void> Function(Future<void> Function(SecureVault v) body)
    runWrite,
    required ConversationLocks locks,
    required DateTime Function() now,
    required void Function(String conversationId) onChanged,
  }) : _vault = vault,
       _runWrite = runWrite,
       _locks = locks,
       _now = now,
       _onChanged = onChanged;

  factory ExpirationSweeper.fromSession({
    required VaultSession session,
    required ConversationLocks locks,
    required DateTime Function() now,
    required void Function(String conversationId) onChanged,
  }) => ExpirationSweeper(
    vault: () => session.vault,
    runWrite: (body) async {
      await session.runWrite(body);
    },
    locks: locks,
    now: now,
    onChanged: onChanged,
  );

  final SecureVault? Function() _vault;
  final Future<void> Function(Future<void> Function(SecureVault v) body)
  _runWrite;
  final ConversationLocks _locks;
  final DateTime Function() _now;
  final void Function(String conversationId) _onChanged;

  Timer? _timer;
  bool _disposed = false;
  bool _running = false;

  /// Backoff delay used when a sweep fails with a transient error so the
  /// sweeper never permanently halts.
  static const Duration kErrorRetryDelay = Duration(seconds: 30);

  /// Sweeps all currently expired messages and arms the timer for the next
  /// upcoming expiration. Safe to call on app launch, resume, thread open, or
  /// after sending/receiving a disappearing message.
  Future<int> sweepNow({int batchLimit = 100}) async {
    if (_disposed || _running) return 0;
    final vault = _vault();
    if (vault == null) return 0;
    _running = true;
    var totalExpired = 0;
    var failed = false;
    try {
      final nowMicros = _now().toUtc().microsecondsSinceEpoch;
      final due = await vault.expiredMessages(nowMicros, limit: batchLimit);
      if (due.isNotEmpty) {
        final byConv = <String, List<String>>{};
        for (final item in due) {
          byConv.putIfAbsent(item.conversationId, () => []).add(item.messageId);
        }
        for (final entry in byConv.entries) {
          if (_disposed) break;
          final convId = entry.key;
          final msgIds = entry.value;
          await _locks.run(convId, () async {
            if (_disposed) return;
            await _runWrite((v) async {
              await v.transaction((tx) async {
                for (final msgId in msgIds) {
                  await tx.expireMessage(convId, msgId);
                }
              });
            });
          });
          totalExpired += msgIds.length;
          _onChanged(convId);
        }
      }
      // Edits and deletes whose message never came. Nothing was shown, so
      // nobody is told.
      for (final item in await vault.expiredWaiting(
        nowMicros,
        limit: batchLimit,
      )) {
        if (_disposed) break;
        await _locks.run(item.conversationId, () async {
          if (_disposed) return;
          await _runWrite((v) async {
            await v.transaction(
              (tx) => tx.wipeControl(
                item.conversationId,
                item.messageId,
                controlState: StoredControlState.dropped,
              ),
            );
          });
        });
      }
      return totalExpired;
    } on Object {
      failed = true;
      return totalExpired;
    } finally {
      _running = false;
      if (!_disposed) {
        if (failed) {
          _scheduleRetry();
        } else {
          try {
            await _scheduleNext();
          } on Object {
            _scheduleRetry();
          }
        }
      }
    }
  }

  void _scheduleRetry() {
    _timer?.cancel();
    _timer = null;
    if (_disposed) return;
    _timer = Timer(kErrorRetryDelay, () {
      if (!_disposed) {
        unawaited(sweepNow());
      }
    });
  }

  Future<void> _scheduleNext() async {
    _timer?.cancel();
    _timer = null;
    if (_disposed) return;
    final vault = _vault();
    if (vault == null) return;
    final nextMicros = await vault.nextExpirationMicros();
    if (nextMicros == null || _disposed) return;
    final nowMicros = _now().toUtc().microsecondsSinceEpoch;
    final diffMicros = nextMicros - nowMicros;
    var delay = diffMicros <= 0
        ? kMinSweepDelay
        : Duration(microseconds: diffMicros);
    if (delay < kMinSweepDelay) delay = kMinSweepDelay;
    if (delay > kMaxSweepDelay) delay = kMaxSweepDelay;
    _timer = Timer(delay, () {
      if (!_disposed) {
        unawaited(sweepNow());
      }
    });
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
  }
}
