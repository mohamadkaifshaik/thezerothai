part of 'message_receiver.dart';

typedef _CheckedPage = ({List<pb.Message>? messages, bool missing});

bool _matchesCursor(WalkEntry a, WalkEntry b) =>
    a.pair == b.pair &&
    a.t == b.t &&
    a.s == b.s &&
    a.r == b.r &&
    a.c == b.c &&
    a.l == b.l &&
    a.f == b.f &&
    a.end == b.end &&
    a.lt == b.lt &&
    a.mode == b.mode;

extension _WalkPageValidation on MessageReceiver {
  Future<_CheckedPage> _validatePage(
    _Pass pass,
    String id,
    WalkEntry w,
    pb.ListEpochMessagesResponse page,
  ) async {
    // §3.3: the order check, before anything is processed.
    if (page.messages.length > _pageSize ||
        // M2: the server names a next page only after a full one; an empty
        // or short page with a next token could be served without end.
        (page.nextPageToken.isNotEmpty && page.messages.length < _pageSize)) {
      return (messages: null, missing: false);
    }
    if (page.order != EpochMessageOrder.EPOCH_MESSAGE_ORDER_CREATED_AT) {
      return (messages: null, missing: true);
    }
    // A message whose time this client cannot hold and that already has a
    // row (the live path stored it at time 0) is skipped by id: it takes no
    // part in the order check or in the recorded position, so its walk can
    // finish. Without a row such a message still refuses the page.
    final messages = <pb.Message>[];
    for (final m in page.messages) {
      if (!_timeConverts(m) &&
          _messageIdShape.hasMatch(m.id) &&
          await pass.vault.hasMessage(id, m.id)) {
        continue;
      }
      messages.add(m);
    }
    if (!_inOrder(messages, w)) {
      return (messages: null, missing: false);
    }
    return (messages: messages, missing: false);
  }

  /// §3.3: every id is 32 lower-case hex and every set time one [_micros]
  /// holds (a page position is recorded, and a record holding any other id
  /// or a time above 2^53 - 1 would not decode); strictly ascending by
  /// (created_at, id); a continuation page starts after [w]'s last
  /// position, a listing-start page after its settle floor.
  bool _inOrder(List<pb.Message> messages, WalkEntry w) {
    if (messages.isEmpty) return true;
    WalkPos? previous;
    for (final m in messages) {
      if (!_messageIdShape.hasMatch(m.id) || !_timeConverts(m)) return false;
      final p = _posOf(m);
      if (previous != null && p.compareTo(previous) <= 0) return false;
      previous = p;
    }
    final first = _posOf(messages.first);
    final l = w.l;
    final f = w.f;
    if (!w.r && l != null && first.compareTo(l) <= 0) return false;
    if (w.r && f != null && first.compareTo(f) <= 0) return false;
    return true;
  }
}
