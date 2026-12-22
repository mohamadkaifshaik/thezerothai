import 'dart:async';

import '../domain/e2ee/drafts/vault_drafts.dart';
import 'message_outbox.dart';

/// Keeps a [MessageOutbox] in the vault, so a draft and a "Not sent" row
/// survive the app being killed (P0.4).
///
/// Writes are gathered for [delay]; [flush] writes at once (the app is
/// paused). While no vault is open nothing is written and the outbox stays
/// what it was: memory. Text typed before the vault opened wins over the
/// stored one. Sign-out clears the memory only; the vault's own wipe removes
/// the rest.
class DraftKeeper {
  DraftKeeper({
    required VaultDrafts drafts,
    required MessageOutbox outbox,
    this.delay = const Duration(milliseconds: 400),
    void Function(Object error, StackTrace stack)? onUnexpectedError,
  }) : _drafts = drafts,
       _outbox = outbox,
       _onUnexpectedError = onUnexpectedError {
    outbox.onSaved = _noteSaved;
    outbox.onCleared = _forget;
    outbox.onDraftThreadsDropped = _noteDropped;
  }

  final VaultDrafts _drafts;
  final MessageOutbox _outbox;
  final Duration delay;
  final void Function(Object error, StackTrace stack)? _onUnexpectedError;

  final Set<String> _dirty = {};
  Timer? _timer;

  /// The people's ids changed kind: the stored ones are of the old kind.
  bool _dropPeople = false;

  /// Counts the sign-outs: what was on its way then is not written later.
  int _session = 0;

  Future<void> _writing = Future<void>.value();

  void _noteSaved(String scope) {
    _dirty.add(scope);
    if (_outbox.stored(scope) == null && _drafts.writable) {
      // Emptied: most often the message is now a row of the vault's queue, and
      // an app killed from here on must not offer its text again.
      unawaited(flush());
      return;
    }
    _timer ??= Timer(delay, () => unawaited(flush()));
  }

  void _noteDropped() {
    _dropPeople = true;
    _timer ??= Timer(delay, () => unawaited(flush()));
  }

  void _forget() {
    _session++;
    _timer?.cancel();
    _timer = null;
    _dirty.clear();
    _dropPeople = false;
    _drafts.forget();
  }

  /// The vault opened: what an earlier launch stored comes back.
  Future<void> load() async {
    final session = _session;
    try {
      final all = await _drafts.read(people: !_dropPeople);
      if (all == null || session != _session) return;
      _outbox.restore({
        for (final e in all.entries)
          if (e.value case final Map<String, Object?> value)
            e.key: ?StoredComposer.fromJson(value),
      });
    } on Exception {
      return; // the vault cannot be read now: its next open tries again
    } on Object catch (_, stack) {
      if (session == _session) _report('drafts.load', stack);
      return;
    }
    await flush();
  }

  /// Writes what changed since the last write. Never throws.
  Future<void> flush() {
    _timer?.cancel();
    _timer = null;
    return _writing = _writing.then((_) => _flush());
  }

  Future<void> _flush() async {
    if ((_dirty.isEmpty && !_dropPeople) || !_drafts.writable) return;
    final session = _session;
    final scopes = {..._dirty};
    final dropPeople = _dropPeople;
    _dirty.clear();
    _dropPeople = false;
    try {
      await _drafts.write({
        for (final scope in scopes) scope: _outbox.stored(scope)?.toJson(),
      }, dropPeople: dropPeople);
    } on Object catch (_, stack) {
      if (session != _session) return; // nothing of it is kept
      _dirty.addAll(scopes);
      _dropPeople = _dropPeople || dropPeople;
      // A vault that closed meanwhile: its next open writes them.
      if (_drafts.writable) _report('drafts.write', stack);
    }
  }

  void _report(String step, StackTrace stack) =>
      _onUnexpectedError?.call(StateError(step), stack);
}
