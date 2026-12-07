import 'package:flutter/foundation.dart';

import '../../../gen/dzeroth/posts/v1/posts.pb.dart' show PostView;

/// Which feed a post of the Explore grid came from.
enum ExploreFeedSource { following, viral, recommended }

/// One post of the Explore grid, with the feed that supplied it.
@immutable
class ExploreFeedItem {
  const ExploreFeedItem({required this.post, required this.source});

  final PostView post;
  final ExploreFeedSource source;
}

/// One page of the Explore grid. A null [nextPageToken] is the end of the
/// feed (as [SearchPostsPage]).
@immutable
class ExploreFeedPage {
  const ExploreFeedPage({this.items = const [], this.nextPageToken});

  final List<ExploreFeedItem> items;
  final String? nextPageToken;
}

abstract interface class ExploreFeedRepository {
  /// The first page, or the one after [pageToken] (a previous page's
  /// [ExploreFeedPage.nextPageToken]).
  Future<ExploreFeedPage> load({String? pageToken, int pageSize = 24});

  /// Sign-out or a switch of account: forgets what the previous account's
  /// feed held (a server-composed feed holds nothing and does nothing).
  void clearSession();

  /// "Not interested": asks the server to leave [postId] out of this
  /// account's feed from now on. Errors propagate.
  Future<void> markNotInterested(String postId);
}
