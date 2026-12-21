/// Orders history operations per account, even across store instances.
class RecentSearchQueue {
  static final _queues = Expando<RecentSearchQueue>();
  static RecentSearchQueue forDatabase(Object db) =>
      _queues[db] ??= RecentSearchQueue();

  final _tails = <String, Future<void>>{};

  Future<T> run<T>(String uid, Future<T> Function() operation) {
    final previous = _tails[uid] ?? Future<void>.value();
    final result = previous.then((_) => operation());
    // Forward failures to the caller without poisoning later operations.
    late final Future<void> tail;
    tail = result.then<void>((_) {}, onError: (Object _) {}).whenComplete(() {
      if (identical(_tails[uid], tail)) _tails.remove(uid);
    });
    _tails[uid] = tail;
    return result;
  }
}
