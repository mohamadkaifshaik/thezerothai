import 'dart:async';

import 'package:dzeroth/features/search/domain/explore_feed.dart';

/// A scripted [ExploreFeedRepository]: pages by token, a log of what was
/// asked, and errors per call.
class FakeExploreFeedRepository implements ExploreFeedRepository {
  FakeExploreFeedRepository({Map<String?, ExploreFeedPage>? pages})
    : pages = pages ?? {};

  /// The page for each token (null = the first page). An unknown token is an
  /// empty last page.
  final Map<String?, ExploreFeedPage> pages;

  /// Overrides [pages] when set.
  FutureOr<ExploreFeedPage> Function(String? token)? handler;

  /// Thrown by every call while set.
  Object? error;

  /// Thrown by the call with this 0-based index (before [error] and the
  /// pages).
  final Map<int, Object> errorOnCall = {};

  /// The token of every call, in order.
  final List<String?> tokens = [];

  /// The page size of every call, in order.
  final List<int> pageSizes = [];

  int get calls => tokens.length;

  /// How many times [clearSession] ran.
  int clears = 0;

  /// The post id of every [markNotInterested] call, in order.
  final List<String> notInterested = [];

  /// Thrown by [markNotInterested] while set (after the call is recorded).
  Object? notInterestedError;

  @override
  Future<void> markNotInterested(String postId) async {
    notInterested.add(postId);
    final failure = notInterestedError;
    if (failure != null) throw failure;
  }

  @override
  void clearSession() => clears++;

  @override
  Future<ExploreFeedPage> load({String? pageToken, int pageSize = 24}) async {
    final index = tokens.length;
    tokens.add(pageToken);
    pageSizes.add(pageSize);
    final scripted = errorOnCall[index];
    if (scripted != null) throw scripted;
    final failure = error;
    if (failure != null) throw failure;
    final h = handler;
    if (h != null) return h(pageToken);
    return pages[pageToken] ?? const ExploreFeedPage();
  }
}
