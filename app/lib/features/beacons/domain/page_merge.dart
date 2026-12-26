import '../../../core/network/app_exception.dart';

/// Appends [more] to [existing], skipping any item whose [key] is already
/// listed. A plan rescheduled between two page loads moves later in the
/// soonest-first order and comes back on a later page: it is shown once.
List<T> appendUnique<T>(
  List<T> existing,
  List<T> more,
  String Function(T) key,
) {
  if (more.isEmpty) return existing;
  final seen = {for (final e in existing) key(e)};
  return [
    ...existing,
    for (final m in more)
      if (seen.add(key(m))) m,
  ];
}

/// How many extra pages a list fetches on its own when a page comes back
/// empty but with a next token (the server filtered every row of it out:
/// hidden, blocked, ended or history rows). Bounded so a long run of
/// filtered rows costs at most this many more reads per user action.
const kMaxEmptyPageHops = 3;

/// Calls [fetch] with [token], then again with each next token while the
/// page is empty and has one, at most [kMaxEmptyPageHops] more times.
Future<P> followEmptyPages<P>(
  String token,
  Future<P> Function(String token) fetch, {
  required bool Function(P page) isEmpty,
  required String Function(P page) nextToken,
}) async {
  var page = await fetch(token);
  for (var hop = 0; hop < kMaxEmptyPageHops; hop++) {
    final next = nextToken(page);
    if (!isEmpty(page) || next.isEmpty) break;
    page = await fetch(next);
  }
  return page;
}

/// Whether a list keeps its rows when reading them again fails with [error]:
/// the server was out of reach or busy, which says nothing about the rows. Any
/// other answer (plans are off, the plan is gone, the viewer may not see it)
/// is about them, so they go.
bool keepsRows(AppException error) => switch (error) {
  NetworkException() ||
  RateLimitedException() ||
  QuotaExceededException() ||
  DegradedModeException() ||
  ServicePausedException() ||
  UnknownApiException() => true,
  _ => false,
};
