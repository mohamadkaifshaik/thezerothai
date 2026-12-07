import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/features/search/data/rpc_explore_feed_repository.dart';
import 'package:dzeroth/features/search/data/search_repository.dart'
    show SearchUnavailableException;
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as posts;
import 'package:dzeroth/gen/dzeroth/search/v1/search.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/search/v1/search.pbenum.dart' as pbe;
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_transport.dart';
import '../../../support/messaging_fixtures.dart' show withDetail;

pb.ExploreFeedItem _wire(String id, pbe.ExploreFeedSource source) =>
    pb.ExploreFeedItem(
      post: posts.PostView(post: posts.Post(postId: id)),
      source: source,
    );

void main() {
  late Object Function(String procedure, Object input) answer;
  late RpcExploreFeedRepository repo;

  setUp(() {
    answer = (_, _) => pb.ExploreFeedResponse();
    repo = RpcExploreFeedRepository(
      apiClient: ApiClient.withTransport(
        FakeTransport((p, i) async => answer(p, i)),
      ),
    );
  });

  test('maps items with sources', () async {
    answer = (_, _) => pb.ExploreFeedResponse(
      items: [
        _wire('a', pbe.ExploreFeedSource.EXPLORE_FEED_SOURCE_FOLLOWING),
        _wire('b', pbe.ExploreFeedSource.EXPLORE_FEED_SOURCE_VIRAL),
        _wire('c', pbe.ExploreFeedSource.EXPLORE_FEED_SOURCE_RECOMMENDED),
      ],
      nextPageToken: 'next',
    );
    final page = await repo.load();
    expect(page.items.map((i) => i.post.post.postId), ['a', 'b', 'c']);
    expect(page.items.map((i) => i.source), [
      ExploreFeedSource.following,
      ExploreFeedSource.viral,
      ExploreFeedSource.recommended,
    ]);
    expect(page.nextPageToken, 'next');
  });

  test('empty next token becomes null', () async {
    final page = await repo.load();
    expect(page.nextPageToken, isNull);
    expect(page.items, isEmpty);
  });

  test('an unspecified or unknown source is treated as viral', () async {
    // A source this app does not know (a newer server's value 99 in field 2)
    // decodes as the default, UNSPECIFIED.
    final unknown = pb.ExploreFeedItem.fromBuffer([
      ...pb.ExploreFeedItem(
        post: posts.PostView(post: posts.Post(postId: 'c')),
      ).writeToBuffer(),
      16,
      99,
    ]);
    expect(
      unknown.source,
      pbe.ExploreFeedSource.EXPLORE_FEED_SOURCE_UNSPECIFIED,
    );
    answer = (_, _) => pb.ExploreFeedResponse(
      items: [
        _wire('a', pbe.ExploreFeedSource.EXPLORE_FEED_SOURCE_UNSPECIFIED),
        _wire('b', pbe.ExploreFeedSource.EXPLORE_FEED_SOURCE_FOLLOWING),
        unknown,
      ],
    );
    final page = await repo.load();
    expect(page.items.map((i) => i.post.post.postId), ['a', 'b', 'c']);
    expect(page.items.map((i) => i.source), [
      ExploreFeedSource.viral,
      ExploreFeedSource.following,
      ExploreFeedSource.viral,
    ]);
  });

  test('an item without a post is dropped', () async {
    answer = (_, _) => pb.ExploreFeedResponse(
      items: [
        pb.ExploreFeedItem(
          source: pbe.ExploreFeedSource.EXPLORE_FEED_SOURCE_VIRAL,
        ),
        _wire('b', pbe.ExploreFeedSource.EXPLORE_FEED_SOURCE_VIRAL),
      ],
    );
    final page = await repo.load();
    expect(page.items.map((i) => i.post.post.postId), ['b']);
  });

  test('forwards page token and size (24 by default)', () async {
    final seen = <pb.ExploreFeedRequest>[];
    answer = (_, input) {
      seen.add(input as pb.ExploreFeedRequest);
      return pb.ExploreFeedResponse();
    };
    await repo.load();
    await repo.load(pageToken: 'tok', pageSize: 10);
    expect(seen[0].pageSize, 24);
    expect(seen[0].pageToken, '');
    expect(seen[1].pageSize, 10);
    expect(seen[1].pageToken, 'tok');
  });

  test('maps FEATURE_DISABLED to SearchUnavailableException', () async {
    answer = (_, _) => throw withDetail(
      connect.Code.failedPrecondition,
      common.ErrorReason.ERROR_REASON_FEATURE_DISABLED,
      metadata: {'feature': 'explore_feed'},
    );
    await expectLater(
      repo.load(),
      throwsA(
        isA<SearchUnavailableException>().having(
          (e) => e.feature,
          'feature',
          'explore_feed',
        ),
      ),
    );
  });

  test('markNotInterested sends the post id', () async {
    final seen = <pb.MarkNotInterestedRequest>[];
    answer = (_, input) {
      seen.add(input as pb.MarkNotInterestedRequest);
      return pb.MarkNotInterestedResponse();
    };
    await repo.markNotInterested('p9');
    expect(seen.single.postId, 'p9');
  });

  test('clearSession is a no-op', () {
    repo.clearSession();
  });
}
