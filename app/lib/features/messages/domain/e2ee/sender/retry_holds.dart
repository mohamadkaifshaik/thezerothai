part of 'encrypted_sender.dart';

extension _RetryHolds on EncryptedSender {
  DateTime _rememberHold(_Op op, OutboxItem row, Duration delay, _Run? run) {
    final local = row.localId;
    final until = _now().add(delay);
    _notBefore[local] = until;
    if (run != null && delay > Duration.zero) {
      run.resendAfter = (
        delay: delay,
        live: () => op.live && identical(_notBefore[local], until),
      );
    }
    return until;
  }

  Future<bool> _heldForRetry(_Op op, OutboxItem row, _Run run) async {
    final local = row.localId;
    final known = _notBefore[local];
    if (known != null) return _now().isBefore(known);
    final holds = OutboxRetryHolds.decode(
      await op.vault.setting(OutboxRetryHolds.settingKey),
    );
    if (!op.live) return true;
    final remaining = holds.remaining(row.idempotencyKey, _now());
    if (remaining == null) return false;
    // A restored attempt already had an uncertain outcome. Even after
    // expiry it gets only one call, with the exact stored ciphertext.
    _unknown.add(local);
    _sentFor.putIfAbsent(row.conversationId!, () => {}).add(local);
    final wait = remaining > kMaxServerRetryWait
        ? kMaxServerRetryWait
        : remaining;
    _rememberHold(op, row, wait, run);
    return wait > Duration.zero;
  }
}
