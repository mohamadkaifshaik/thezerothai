import '../../domain/explore_feed.dart';
import '../../domain/explore_media.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' show PostView;

/// The posts that can be a grid tile: those with a usable thumbnail.
List<PostView> mediaPostsOf(Iterable<PostView> posts) => [
  for (final view in posts)
    if (exploreMediaTileOf(view) != null) view,
];

/// One entry per post id (the first seen), most engaged first: likes plus
/// reposts plus replies, then the view count (unset counts as 0), then the
/// larger post id.
List<PostView> rankViral(Iterable<PostView> posts) {
  final byId = <String, PostView>{};
  for (final view in posts) {
    byId.putIfAbsent(view.post.postId, () => view);
  }
  int score(PostView v) =>
      (v.post.likeCount + v.post.repostCount + v.post.replyCount).toInt();
  int views(PostView v) => v.post.hasViewCount() ? v.post.viewCount.toInt() : 0;
  return byId.values.toList()..sort((a, b) {
    final byScore = score(b).compareTo(score(a));
    if (byScore != 0) return byScore;
    final byViews = views(b).compareTo(views(a));
    return byViews != 0 ? byViews : b.post.postId.compareTo(a.post.postId);
  });
}

/// Weaves the three feeds into the pattern recommended, viral, following,
/// repeated. A post [delivered] on an earlier page is dropped, and one that
/// is in several feeds stays only in the first of following, viral,
/// recommended. A feed that has run out leaves its slot to the next one.
List<ExploreFeedItem> interleave({
  required List<PostView> recommended,
  required List<PostView> viral,
  required List<PostView> following,
  Set<String> delivered = const {},
}) {
  final taken = {...delivered};
  List<PostView> fresh(List<PostView> posts) => [
    for (final view in posts)
      if (taken.add(view.post.postId)) view,
  ];
  // Claim ids in precedence order, so the later feeds lose the duplicates.
  final followingFresh = fresh(following);
  final viralFresh = fresh(viral);
  final recommendedFresh = fresh(recommended);

  final lanes = [
    (ExploreFeedSource.recommended, recommendedFresh),
    (ExploreFeedSource.viral, viralFresh),
    (ExploreFeedSource.following, followingFresh),
  ];
  final items = <ExploreFeedItem>[];
  for (var round = 0; ; round++) {
    var emitted = false;
    for (final (source, posts) in lanes) {
      if (round < posts.length) {
        items.add(ExploreFeedItem(post: posts[round], source: source));
        emitted = true;
      }
    }
    if (!emitted) return items;
  }
}
