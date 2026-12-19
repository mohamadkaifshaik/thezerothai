part of 'vault_session.dart';

class _VaultTransitionQueue {
  _VaultTransitionQueue(this._report);
  final void Function(String, StackTrace) _report;
  Future<void> _queue = Future.value();

  Future<void> enqueue(String step, Future<void> Function() op) {
    final next = _queue.then((_) => op()).catchError((
      Object error,
      StackTrace stack,
    ) {
      _report(step, stack);
    });
    _queue = next;
    return next;
  }
}
