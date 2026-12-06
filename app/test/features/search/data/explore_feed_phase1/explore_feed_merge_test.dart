import 'package:dzeroth/features/search/data/explore_feed_phase1/explore_feed_merge.dart';
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';

/// A post; by default a plain one with a thumbnailed image, so it is a tile.
pb.PostView _post(
  String id, {
  PostKind kind = PostKind.POST_KIND_POST,
  bool media = true,
  bool thumb = true,
  int likes = 0,
  int reposts = 0,
  int replies = 0,
  int? views,
}) => pb.PostView(
  post: pb.Post(
    postId: id,
    kind: kind,
    likeCount: Int64(likes),
    repostCount: Int64(reposts),
    replyCount: Int64(replies),
    viewCount: views == null ? null : Int64(views),
    media: [
      if (media)
        common.MediaRef(
          url: 'https://m.test/$id.webp',
          thumbUrl: thumb ? 'https://m.test/$id-t.webp' : '',
        ),
    ],
  ),
);

List<String> _ids(Iterable<pb.PostView> posts) => [
  for (final p in posts) p.post.postId,
];

void main() {
  group('mediaPostsOf', () {
    test('drops text-only posts, reposts and images without a thumbnail', () {
      final kept = mediaPostsOf([
        _post('text', media: false),
        _post('repost', kind: PostKind.POST_KIND_REPOST),
        _post('nothumb', thumb: false),
        _post('ok'),
      ]);

      expect(_ids(kept), ['ok']);
    });
  });

  group('rankViral', () {
    test('score outranks views: 10 likes before 3 likes with 999 views', () {
      final ranked = rankViral([
        _post('a', likes: 3, views: 999),
        _post('b', likes: 10),
      ]);

      expect(_ids(ranked), ['b', 'a']);
    });

    test('score is likes plus reposts plus replies', () {
      final ranked = rankViral([
        _post('a', likes: 5),
        _post('b', likes: 2, reposts: 2, replies: 2),
      ]);

      expect(_ids(ranked), ['b', 'a']);
    });

    test('an equal score is broken by views, then by the larger post id', () {
      final ranked = rankViral([
        _post('1', likes: 4),
        _post('2', likes: 4, views: 50),
        _post('3', likes: 4, views: 10),
        _post('4', likes: 4, views: 10),
      ]);

      expect(_ids(ranked), ['2', '4', '3', '1']);
    });

    test('one entry per post id', () {
      final ranked = rankViral([_post('a'), _post('a'), _post('b')]);

      expect(_ids(ranked).toSet(), {'a', 'b'});
      expect(ranked, hasLength(2));
    });
  });

  group('interleave', () {
    List<ExploreFeedSource> sourcesOf(List<ExploreFeedItem> items) => [
      for (final i in items) i.source,
    ];

    test('one post per source comes out recommended, viral, following', () {
      final items = interleave(
        recommended: [_post('r')],
        viral: [_post('v')],
        following: [_post('f')],
      );

      expect(sourcesOf(items), [
        ExploreFeedSource.recommended,
        ExploreFeedSource.viral,
        ExploreFeedSource.following,
      ]);
      expect(_ids([for (final i in items) i.post]), ['r', 'v', 'f']);
    });

    test('a post in all three feeds appears once, as following', () {
      final items = interleave(
        recommended: [_post('x')],
        viral: [_post('x')],
        following: [_post('x')],
      );

      expect(items, hasLength(1));
      expect(items.single.source, ExploreFeedSource.following);
    });

    test('a post in viral and recommended appears once, as viral', () {
      final items = interleave(
        recommended: [_post('x')],
        viral: [_post('x')],
        following: const [],
      );

      expect(items, hasLength(1));
      expect(items.single.source, ExploreFeedSource.viral);
    });

    test('an empty viral feed leaves recommended, following, repeating', () {
      final items = interleave(
        recommended: [_post('r1'), _post('r2'), _post('r3')],
        viral: const [],
        following: [_post('f1'), _post('f2'), _post('f3')],
      );

      expect(_ids([for (final i in items) i.post]), [
        'r1',
        'f1',
        'r2',
        'f2',
        'r3',
        'f3',
      ]);
    });

    test('a feed that runs out early leaves the rest to the others', () {
      final items = interleave(
        recommended: [_post('r1')],
        viral: [_post('v1'), _post('v2'), _post('v3')],
        following: [_post('f1')],
      );

      expect(_ids([for (final i in items) i.post]), [
        'r1',
        'v1',
        'f1',
        'v2',
        'v3',
      ]);
    });

    test('delivered ids never appear', () {
      final items = interleave(
        recommended: [_post('r1'), _post('r2')],
        viral: [_post('v1')],
        following: [_post('f1')],
        delivered: {'r1', 'f1'},
      );

      expect(_ids([for (final i in items) i.post]), ['r2', 'v1']);
    });
  });
}
