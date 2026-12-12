import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/network/rate_limit_hold.dart';
import 'package:dzeroth/features/search/data/rpc_explore_feed_repository.dart';
import 'package:dzeroth/features/search/data/search_repository.dart'
    show
        ConnectSearchRepository,
        SearchRateLimitHolds,
        SearchRateLimitedException,
        SearchUnavailableException;
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as posts;
import 'package:dzeroth/gen/dzeroth/search/v1/search.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/search/v1/search.pbenum.dart' as pbe;
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes/fake_transport.dart';
import '../../../support/fixtures/messaging_fixtures.dart' show withDetail;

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

  test('clearSession with no hold is a no-op', () {
    repo.clearSession();
  });

  group('with a rate-limit hold', () {
    late FakeTransport transport;
    late RateLimitHold hold;

    setUp(() {
      transport = FakeTransport((p, i) async => answer(p, i));
      hold = RateLimitHold();
      repo = RpcExploreFeedRepository(
        apiClient: ApiClient.withTransport(transport),
        rateLimitHold: hold,
      );
    });

    connect.ConnectException rateLimited() => withDetail(
      connect.Code.resourceExhausted,
      common.ErrorReason.ERROR_REASON_RATE_LIMITED,
      metadata: {'limit': 'search_posts'},
    );

    test('RATE_LIMITED on load is held: the next load sends no RPC', () async {
      answer = (_, _) => throw rateLimited();
      await expectLater(
        repo.load(),
        throwsA(isA<SearchRateLimitedException>()),
      );
      expect(transport.calledProcedures, hasLength(1));
      answer = (_, _) => pb.ExploreFeedResponse();
      await expectLater(
        repo.load(),
        throwsA(isA<SearchRateLimitedException>()),
      );
      expect(transport.calledProcedures, hasLength(1));
    });

    test(
      'a hold recorded elsewhere (the search repository) stops load',
      () async {
        hold.record(const RateLimitedException('slow down'));
        await expectLater(
          repo.load(),
          throwsA(isA<SearchRateLimitedException>()),
        );
        expect(transport.calledProcedures, isEmpty);
      },
    );

    test('markNotInterested neither checks nor records the hold', () async {
      hold.record(const RateLimitedException('slow down'));
      answer = (_, _) => pb.MarkNotInterestedResponse();
      await repo.markNotInterested('p1');
      expect(transport.calledProcedures, hasLength(1));

      hold.clear();
      answer = (_, _) => throw rateLimited();
      await expectLater(
        repo.markNotInterested('p1'),
        throwsA(isA<SearchRateLimitedException>()),
      );
      expect(hold.check(), isNull);
    });

    test('clearSession releases the hold', () async {
      answer = (_, _) => throw rateLimited();
      await expectLater(
        repo.load(),
        throwsA(isA<SearchRateLimitedException>()),
      );
      repo.clearSession();
      answer = (_, _) => pb.ExploreFeedResponse();
      await repo.load();
      expect(transport.calledProcedures, hasLength(2));
    });
  });

  group('with the search repository holds, as the app wires them', () {
    late FakeTransport transport;
    late ConnectSearchRepository search;

    setUp(() {
      transport = FakeTransport((p, i) async => answer(p, i));
      final holds = SearchRateLimitHolds();
      final api = ApiClient.withTransport(transport);
      search = ConnectSearchRepository(apiClient: api, rateLimitHolds: holds);
      repo = RpcExploreFeedRepository(
        apiClient: api,
        rateLimitHold: holds.posts,
      );
    });

    connect.ConnectException rateLimited({String? limitName}) => withDetail(
      connect.Code.resourceExhausted,
      common.ErrorReason.ERROR_REASON_RATE_LIMITED,
      metadata: {'limit': ?limitName},
    );

    test('a SearchPeople daily cap does not hold the Explore grid', () async {
      answer = (_, _) => throw rateLimited(limitName: 'search_people_daily');
      await expectLater(
        search.searchPeople('ab'),
        throwsA(isA<SearchRateLimitedException>()),
      );

      answer = (_, _) => pb.ExploreFeedResponse();
      await repo.load();
      expect(transport.calledProcedures, hasLength(2));
    });

    test('a SearchPosts limit holds the Explore grid', () async {
      answer = (_, _) => throw rateLimited();
      await expectLater(
        search.searchPosts('#go', tab: pb.SearchTab.SEARCH_TAB_TOP),
        throwsA(isA<SearchRateLimitedException>()),
      );

      answer = (_, _) => pb.ExploreFeedResponse();
      await expectLater(
        repo.load(),
        throwsA(isA<SearchRateLimitedException>()),
      );
      expect(transport.calledProcedures, hasLength(1));
    });
  });

  test(
    'an UnknownApiException is reported to onUnexpectedError and rethrown',
    () async {
      final reported = <Object>[];
      repo = RpcExploreFeedRepository(
        apiClient: ApiClient.withTransport(
          FakeTransport((p, i) async => answer(p, i)),
        ),
        onUnexpectedError: (error, _) => reported.add(error),
      );
      answer = (_, _) =>
          throw connect.ConnectException(connect.Code.internal, 'boom');
      await expectLater(repo.load(), throwsA(isA<UnknownApiException>()));
      await expectLater(
        repo.markNotInterested('p1'),
        throwsA(isA<UnknownApiException>()),
      );
      expect(reported, hasLength(2));
      expect(reported, everyElement(isA<UnknownApiException>()));
    },
  );
}
