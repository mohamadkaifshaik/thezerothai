import 'dart:async';

/// Serializes storage work. The sender owns retry keys and send policy.
class PostSendJournal {
  PostSendJournal(this._onUnexpectedError);
  final void Function(Object, StackTrace)? _onUnexpectedError;
  Future<void> _storeOps = Future.value();
  Future<void> get idle => _storeOps;

  /// Mandatory writes need their own result. Only the queue tail recovers
  /// from failure so later saves and deletes can still run in order.
  Future<T> write<T>(Future<T> Function() op) {
    final result = _storeOps.then((_) => op());
    _storeOps = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace stack) {
        // Storage exceptions can contain the post's text.
        _onUnexpectedError?.call(
          StateError('Unsent posts storage failed.'),
          stack,
        );
      },
    );
    return result;
  }

  /// Best-effort bookkeeping waits for the reported, recovered outcome.
  Future<void> bestEffort(Future<void> Function() op) {
    unawaited(write(op));
    return _storeOps;
  }
}
