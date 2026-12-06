import 'package:flutter/foundation.dart';

import '../../media/domain/processed_image.dart' show kVideoContentType;

import '../../media/domain/media_feature_flag.dart' show kMaxPostImages;
import '../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../gen/dzeroth/posts/v1/posts.pb.dart' show PostView;
import '../../../gen/dzeroth/posts/v1/posts.pbenum.dart' show PostKind;

/// How many top trends Explore draws from, for both the Trending rows and the
/// grid's hashtag sources: the top 3.
const kExploreTopTrends = 3;

/// The visual treatment for a thumbnail in the media grid.
enum ExploreMediaKind { photo, video }

/// One tile of Explore's Media section: the first image of a post found under
/// a trending hashtag. [index] is the 0-based place of [media] in the post.
@immutable
class ExploreMediaTile {
  const ExploreMediaTile({
    required this.postId,
    required this.index,
    required this.media,
    required this.createdAt,
    this.kind = ExploreMediaKind.photo,
  });

  final String postId;
  final int index;
  final common.MediaRef media;
  final DateTime createdAt;
  final ExploreMediaKind kind;
}

/// The tile of one post, or null when it has no usable image: no post, a
/// repost, or no image with a thumbnail (a grid never falls back to the full
/// image).
ExploreMediaTile? exploreMediaTileOf(PostView view) {
  if (!view.hasPost()) return null;
  final post = view.post;
  if (post.kind == PostKind.POST_KIND_REPOST) return null;
  for (var i = 0; i < post.media.length && i < kMaxPostImages; i++) {
    final media = post.media[i];
    if (media.thumbUrl.isEmpty) continue;
    return ExploreMediaTile(
      postId: post.postId,
      index: i,
      kind: media.contentType == kVideoContentType
          ? ExploreMediaKind.video
          : ExploreMediaKind.photo,
      media: media,
      createdAt: post.hasCreatedAt()
          ? post.createdAt.toDateTime()
          : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
  return null;
}
