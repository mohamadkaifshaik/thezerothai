import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/features/search/domain/explore_media.dart';
import 'package:dzeroth/features/search/presentation/bloc/explore_feed_state.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart';
import 'package:fixnum/fixnum.dart' show Int64;

/// A media post for the Explore grid: one image (or video, or GIF) with a
/// thumbnail, a [viewCount] when the server sets one, and its author.
pb.PostView exploreMediaPost(
  int n, {
  String contentType = 'image/webp',
  int? viewCount,
  int videoLabels = 0,
  String displayName = 'Ada',
  String handle = 'ada',
}) => pb.PostView(
  post: pb.Post(
    postId: n.toString().padLeft(19, '0'),
    kind: PostKind.POST_KIND_POST,
    author: common.AuthorSnapshot(
      userId: 'u$n',
      handle: handle,
      displayName: displayName,
    ),
    viewCount: viewCount == null ? null : Int64(viewCount),
    media: [
      common.MediaRef(
        url: 'https://m.test/$n.webp',
        thumbUrl: 'https://m.test/$n-t.webp',
        contentType: contentType,
        videoLabels: videoLabels,
      ),
    ],
  ),
);

/// The grid entry of [post] (a media post of [exploreMediaPost]).
ExploreFeedEntry exploreEntryOf(
  pb.PostView post, [
  ExploreFeedSource source = ExploreFeedSource.recommended,
]) => ExploreFeedEntry(
  post: post,
  tile: exploreMediaTileOf(post)!,
  source: source,
);

/// [count] feed items, posts 1..[count].
List<ExploreFeedItem> exploreFeedItems(int count, {int from = 1}) => [
  for (var n = from; n < from + count; n++)
    ExploreFeedItem(
      post: exploreMediaPost(n),
      source: ExploreFeedSource.recommended,
    ),
];
