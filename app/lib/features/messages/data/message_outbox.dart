import 'package:flutter/foundation.dart';

import '../../../core/network/app_exception.dart';
import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;

/// How many unsent texts per conversation keep their idempotency key.
const _maxRememberedKeys = 8;

enum OutgoingStatus {
  /// The send is in flight: the dimmed "Sending…" bubble.
  sending,

  /// The send failed: the "Not sent. Tap to retry" bubble.
  failed,

  /// The server answered; [OutgoingMessage.sent] holds its message. The row
  /// stays until the thread has it too, so the bubble never blinks out.
  sent,
}

/// One message the caller sent from a thread screen and the server has not
/// confirmed in the thread yet.
@immutable
class OutgoingMessage {
  const OutgoingMessage({
    required this.localId,
    required this.text,
    required this.status,
    this.error,
    this.sent,
    this.replyToMessageId = '',
  });

  /// The idempotency key of this intent: also the row's stable key.
  final String localId;
  final String text;
  final OutgoingStatus status;
  final AppException? error;

  /// The server's message once [status] is [OutgoingStatus.sent].
  final pb.Message? sent;

  /// The message this one replies to ('' for none). In memory only: after a
  /// restart the text comes back without it.
  final String replyToMessageId;

  OutgoingMessage copyWith({
    OutgoingStatus? status,
    AppException? error,
    pb.Message? sent,
    bool clearError = false,
  }) => OutgoingMessage(
    localId: localId,
    text: text,
    status: status ?? this.status,
    error: clearError ? null : (error ?? this.error),
    sent: sent ?? this.sent,
    replyToMessageId: replyToMessageId,
  );
}

/// What of one composer is worth keeping across an app restart: the draft
/// text with the key it was last sent under, and the rows that did not go
/// out, each `(id, text)`.
@immutable
class StoredComposer {
  const StoredComposer({this.draft = '', this.key, this.rows = const []});

  /// Null for a value of another shape.
  static StoredComposer? fromJson(Map<String, Object?> m) {
    final draft = m['d'];
    final key = m['k'];
    final rows = m['r'];
    if (draft is! String || key is! String? || rows is! List<Object?>?) {
      return null;
    }
    return StoredComposer(
      draft: draft,
      key: key,
      rows: [
        for (final r in rows ?? const <Object?>[])
          if (r case [final String id, final String text]) (id, text),
      ],
    );
  }

  final String draft;
  final String? key;
  final List<(String, String)> rows;

  Map<String, Object?> toJson() => {
    'd': draft,
    if (key != null) 'k': key,
    if (rows.isNotEmpty)
      'r': [
        for (final (id, text) in rows) [id, text],
      ],
  };
}

class _Box {
  String draft = '';

  // Insertion-ordered (least recently used first) and bounded.
  final Map<String, String> keys = {};
  List<OutgoingMessage> rows = const [];

  bool get isEmpty => draft.isEmpty && keys.isEmpty && rows.isEmpty;
}

/// Session-scoped, in-memory store of what a thread composer holds: the draft
/// text, the unsent or failed outgoing rows and the idempotency key of every
/// unsent text, per conversation (a draft thread uses [draftScope]).
///
/// It outlives the per-route composer cubit, so leaving a thread and coming
/// back keeps the draft and the "Not sent" rows, and a resend from the new
/// screen carries the same key (a commit whose response was lost can never
/// become a second message). It lives on the `MessagingRepository` and is
/// emptied by `clearSession()` (sign-out and account switch). Never logged.
/// `DraftKeeper` keeps it in the vault, where there is one; without a
/// vault it stays in memory.
class MessageOutbox {
  final Map<String, _Box> _boxes = {};

  /// Called with the scope whose [stored] value may have changed.
  void Function(String scope)? onSaved;

  /// Called by [clear] and by [dropDraftThreads].
  void Function()? onCleared;
  void Function()? onDraftThreadsDropped;

  /// Counts the calls of [restore] that brought something back: an open
  /// composer reads its draft again.
  final ValueNotifier<int> restored = ValueNotifier(0);

  /// Scopes written in this session: [restore] leaves them alone.
  final Set<String> _written = {};

  static bool isDraftScope(String scope) => scope.startsWith(_draftPrefix);

  /// What to keep of [scope], or null for nothing. A send whose outcome is
  /// not known yet is kept as the draft it was (or, with something else in
  /// the field, as a row): whoever comes back decides, and the same text goes
  /// out under the same key.
  StoredComposer? stored(String scope) {
    final box = _boxes[scope];
    if (box == null) return null;
    var draft = box.draft;
    final rows = [...box.rows];
    if (draft.isEmpty &&
        rows.isNotEmpty &&
        rows.last.status == OutgoingStatus.sending) {
      draft = rows.removeLast().text;
    }
    if (draft.isEmpty && rows.isEmpty) return null;
    return StoredComposer(
      draft: draft,
      key: box.keys[draft],
      rows: [for (final m in rows) (m.localId, m.text)],
    );
  }

  /// Puts back what a [StoredComposer] of an earlier launch holds, for every
  /// scope this session has not written yet.
  void restore(Map<String, StoredComposer> all) {
    var any = false;
    for (final MapEntry(key: scope, value: s) in all.entries) {
      if (_written.contains(scope)) continue;
      final box = _box(scope)
        ..draft = s.draft
        ..rows = [
          for (final (id, text) in s.rows)
            OutgoingMessage(
              localId: id,
              text: text,
              status: OutgoingStatus.failed,
            ),
        ];
      for (final (id, text) in s.rows) {
        box.keys[text] = id;
      }
      if (s.key case final key?) box.keys[s.draft] = key;
      if (box.isEmpty) {
        _prune(scope);
      } else {
        any = true;
      }
    }
    if (any) restored.value++;
  }

  void _changed(String scope) {
    _written.add(scope);
    onSaved?.call(scope);
  }

  /// The scope of a thread that does not exist yet (first message to a person).
  static String draftScope(String recipientUserId) =>
      '$_draftPrefix$recipientUserId';

  static const _draftPrefix = 'draft:';

  _Box _box(String scope) => _boxes.putIfAbsent(scope, _Box.new);

  void _prune(String scope) {
    if (_boxes[scope]?.isEmpty ?? false) _boxes.remove(scope);
  }

  String draftOf(String scope) => _boxes[scope]?.draft ?? '';

  /// Rows worth keeping, oldest first. A send that was in flight when its
  /// screen went away has an unknown outcome: it comes back as "Not sent",
  /// and tapping it resends with the same key.
  List<OutgoingMessage> rowsOf(String scope) => [
    for (final m in _boxes[scope]?.rows ?? const <OutgoingMessage>[])
      m.status == OutgoingStatus.sending
          ? m.copyWith(status: OutgoingStatus.failed)
          : m,
  ];

  /// Replaces the draft and the rows of [scope] (rows already confirmed by the
  /// server are not kept).
  void save(
    String scope, {
    required String draft,
    required List<OutgoingMessage> rows,
  }) {
    final box = _box(scope);
    final kept = [
      for (final m in rows)
        if (m.status != OutgoingStatus.sent) m,
    ];
    final same = box.draft == draft && listEquals(box.rows, kept);
    box
      ..draft = draft
      ..rows = kept;
    if (box.isEmpty) _prune(scope);
    if (!same) _changed(scope);
  }

  String? peekKey(String scope, String text) => _boxes[scope]?.keys[text];

  /// The key for [text]: the stored one, or a new one from [create].
  String keyFor(
    String scope,
    String text, {
    required String Function() create,
  }) {
    final box = _box(scope);
    final key = box.keys.remove(text) ?? create();
    box.keys[text] = key;
    while (box.keys.length > _maxRememberedKeys) {
      box.keys.remove(box.keys.keys.first);
    }
    return key;
  }

  void forgetKey(String scope, String text) {
    _boxes[scope]?.keys.remove(text);
    _prune(scope);
  }

  void removeRow(String scope, String localId) {
    final box = _boxes[scope];
    if (box == null) return;
    box.rows = [
      for (final m in box.rows)
        if (m.localId != localId) m,
    ];
    _prune(scope);
    _changed(scope);
  }

  /// The answer of the send [localId] of [scope], whose screen has closed:
  /// its row goes, and [giveBack] (a text that was refused) returns to the
  /// field unless something was typed there since. A screen opened meanwhile
  /// holds its own copy of both: [settled] tells it.
  void settle(String scope, String localId, {String giveBack = ''}) {
    removeRow(scope, localId);
    if (giveBack.isNotEmpty && draftOf(scope).isEmpty) {
      _box(scope).draft = giveBack;
      _changed(scope);
    }
    settled.value = (scope: scope, localId: localId, giveBack: giveBack);
    settled.value = null;
  }

  /// Holds a [settle] while its listeners hear of it, else null: the text is
  /// not kept here.
  final ValueNotifier<({String scope, String localId, String giveBack})?>
  settled = ValueNotifier(null);

  void markFailed(String scope, String localId, AppException error) {
    final box = _boxes[scope];
    if (box == null) return;
    box.rows = [
      for (final m in box.rows)
        if (m.localId == localId)
          m.copyWith(status: OutgoingStatus.failed, error: error)
        else
          m,
    ];
    _changed(scope);
  }

  /// Forgets [scope] (the draft thread turned into a real conversation).
  void drop(String scope) {
    _boxes.remove(scope);
    _changed(scope);
  }

  /// Drops the boxes of threads that do not exist yet: their scope names the
  /// recipient's user id ([draftScope]), which is the wrong kind once
  /// `public_ids` flipped. Boxes of real conversations (keyed by the
  /// conversation id) stay. Returns how many boxes were dropped.
  int dropDraftThreads() {
    final scopes = [
      for (final scope in _boxes.keys)
        if (scope.startsWith(_draftPrefix)) scope,
    ];
    scopes.forEach(_boxes.remove);
    onDraftThreadsDropped?.call();
    return scopes.length;
  }

  /// Sign-out and account switch: nothing of the previous user stays.
  void clear() {
    _generation++;
    _boxes.clear();
    _written.clear();
    onCleared?.call();
  }

  int _generation = 0;

  /// A handle for one composer: it works on this session only. After
  /// [clear] (sign-out, account switch) every write through it is dropped, so
  /// a screen that outlives the session cannot put the previous user's text
  /// back.
  OutboxLease lease() => OutboxLease._(this, _generation);

  @visibleForTesting
  bool get isEmpty => _boxes.isEmpty;
}

/// One composer's view of a [MessageOutbox], valid until the outbox is cleared.
class OutboxLease {
  OutboxLease._(this._outbox, this._generation);

  final MessageOutbox _outbox;
  final int _generation;

  bool get _live => _outbox._generation == _generation;

  /// [MessageOutbox.restored].
  Listenable get restored => _outbox.restored;

  String draftOf(String scope) => _live ? _outbox.draftOf(scope) : '';

  List<OutgoingMessage> rowsOf(String scope) =>
      _live ? _outbox.rowsOf(scope) : const [];

  void save(
    String scope, {
    required String draft,
    required List<OutgoingMessage> rows,
  }) {
    if (_live) _outbox.save(scope, draft: draft, rows: rows);
  }

  String? peekKey(String scope, String text) =>
      _live ? _outbox.peekKey(scope, text) : null;

  /// A stale lease still hands out a key (the send in flight needs one) but
  /// remembers nothing.
  String keyFor(
    String scope,
    String text, {
    required String Function() create,
  }) => _live ? _outbox.keyFor(scope, text, create: create) : create();

  void forgetKey(String scope, String text) {
    if (_live) _outbox.forgetKey(scope, text);
  }

  void removeRow(String scope, String localId) {
    if (_live) _outbox.removeRow(scope, localId);
  }

  void settle(String scope, String localId, {String giveBack = ''}) {
    if (_live) _outbox.settle(scope, localId, giveBack: giveBack);
  }

  /// [MessageOutbox.settled].
  ValueListenable<({String scope, String localId, String giveBack})?>
  get settled => _outbox.settled;

  void markFailed(String scope, String localId, AppException error) {
    if (_live) _outbox.markFailed(scope, localId, error);
  }

  void drop(String scope) {
    if (_live) _outbox.drop(scope);
  }
}
