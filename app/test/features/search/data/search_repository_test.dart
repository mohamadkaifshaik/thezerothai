import 'package:connectrpc/connect.dart' as connect;
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/search/v1/search.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes/fake_transport.dart';
import '../../../support/fixtures/messaging_fixtures.dart' show withDetail;

void main() {
  late Object Function(String procedure, Object input) answer;
  late FakeTransport transport;
  late Duration now;
  late SearchRateLimitHolds holds;
  late ConnectSearchRepository repo;

  setUp(() {
    answer = (_, _) => pb.SearchPeopleResponse();
    transport = FakeTransport((p, i) async => answer(p, i));
    now = Duration.zero;
    holds = SearchRateLimitHolds(monotonic: () => now);
    repo = ConnectSearchRepository(
      apiClient: ApiClient.withTransport(transport),
      rateLimitHolds: holds,
    );
  });

  test('searchPeople maps the response and sends query and limit', () async {
    Object? seen;
    answer = (_, input) {
      seen = input;
      return pb.SearchPeopleResponse(unsupportedQuery: true);
    };
    final result = await repo.searchPeople('ab', limit: 3);
    expect(result.unsupportedQuery, isTrue);
    expect(result.users, isEmpty);
    final req = seen! as pb.SearchPeopleRequest;
    expect(req.query, 'ab');
    expect(req.limit, 3);
  });

  test(
    'searchPosts: empty token becomes null; tab and token are sent',
    () async {
      Object? seen;
      answer = (_, input) {
        seen = input;
        return pb.SearchPostsResponse(normalizedTag: 'go');
      };
      final page = await repo.searchPosts(
        '#Go',
        tab: pb.SearchTab.SEARCH_TAB_LATEST,
        pageToken: 'tok',
      );
      expect(page.nextPageToken, isNull);
      expect(page.normalizedTag, 'go');
      final req = seen! as pb.SearchPostsRequest;
      expect(req.tab, pb.SearchTab.SEARCH_TAB_LATEST);
      expect(req.pageToken, 'tok');
    },
  );

  test('getTrends: computedAt is null when unset', () async {
    answer = (_, _) => pb.GetTrendsResponse(
      trends: [pb.Trend(tag: 'go', postCount: Int64.ONE, rank: 1)],
    );
    final result = await repo.getTrends(prefix: 'g');
    expect(result.computedAt, isNull);
    expect(result.trends.single.tag, 'go');
  });

  test('searchPosts: from_following is set only when asked', () async {
    final seen = <pb.SearchPostsRequest>[];
    answer = (_, input) {
      seen.add(input as pb.SearchPostsRequest);
      return pb.SearchPostsResponse();
    };
    await repo.searchPosts('#go', tab: pb.SearchTab.SEARCH_TAB_LATEST);
    await repo.searchPosts(
      '#go',
      tab: pb.SearchTab.SEARCH_TAB_LATEST,
      fromFollowing: true,
    );
    expect(seen[0].hasFromFollowing(), isFalse);
    expect(seen[1].fromFollowing, isTrue);
  });

  test('searchLists and searchCommunities map pages and tokens', () async {
    final seen = <Object>[];
    answer = (procedure, input) {
      seen.add(input);
      return procedure.endsWith('SearchLists')
          ? pb.SearchListsResponse(nextPageToken: 'n')
          : pb.SearchCommunitiesResponse();
    };
    final lists = await repo.searchLists('co', pageToken: 't', pageSize: 5);
    expect(lists.nextPageToken, 'n');
    final listReq = seen[0] as pb.SearchListsRequest;
    expect(
      [listReq.query, listReq.pageToken, listReq.pageSize],
      ['co', 't', 5],
    );
    final communities = await repo.searchCommunities('co');
    expect(communities.nextPageToken, isNull);
    expect((seen[1] as pb.SearchCommunitiesRequest).query, 'co');
  });

  group('error mapping', () {
    test('FEATURE_DISABLED -> SearchUnavailableException', () async {
      answer = (_, _) => throw withDetail(
        connect.Code.failedPrecondition,
        common.ErrorReason.ERROR_REASON_FEATURE_DISABLED,
        metadata: {'feature': 'search'},
      );
      await expectLater(
        repo.searchPeople('ab'),
        throwsA(
          isA<SearchUnavailableException>().having(
            (e) => e.feature,
            'feature',
            'search',
          ),
        ),
      );
    });

    test('VALIDATION -> SearchInvalidQueryException with the field', () async {
      answer = (_, _) => throw withDetail(
        connect.Code.invalidArgument,
        common.ErrorReason.ERROR_REASON_VALIDATION,
        metadata: {'field': 'query'},
      );
      await expectLater(
        repo.searchPeople('a'),
        throwsA(
          isA<SearchInvalidQueryException>().having(
            (e) => e.field,
            'field',
            'query',
          ),
        ),
      );
    });

    test('RATE_LIMITED -> SearchRateLimitedException, held, no RPC', () async {
      answer = (_, _) => throw withDetail(
        connect.Code.resourceExhausted,
        common.ErrorReason.ERROR_REASON_RATE_LIMITED,
        metadata: {'limit': 'search_people_daily'},
      );
      await expectLater(
        repo.searchPeople('ab'),
        throwsA(
          isA<SearchRateLimitedException>().having(
            (e) => e.isDaily,
            'isDaily',
            isTrue,
          ),
        ),
      );
      expect(transport.calledProcedures, hasLength(1));
      await expectLater(
        repo.searchPeople('abc'),
        throwsA(isA<SearchRateLimitedException>()),
      );
      expect(transport.calledProcedures, hasLength(1));
    });

    test('clearSession releases the hold for the next account', () async {
      answer = (_, _) => throw withDetail(
        connect.Code.resourceExhausted,
        common.ErrorReason.ERROR_REASON_RATE_LIMITED,
        metadata: {'limit': 'search_people_daily'},
      );
      await expectLater(
        repo.searchPeople('ab'),
        throwsA(isA<SearchRateLimitedException>()),
      );

      repo.clearSession();

      answer = (_, _) => pb.SearchPeopleResponse();
      await repo.searchPeople('ab');
      expect(transport.calledProcedures, hasLength(2));
    });

    test('other errors pass through as AppException', () async {
      answer = (_, _) =>
          throw connect.ConnectException(connect.Code.unavailable, 'down');
      await expectLater(repo.searchPeople('ab'), throwsA(isA<AppException>()));
    });

    test('mapSearchError leaves unrelated objects alone', () {
      final other = StateError('x');
      expect(identical(mapSearchError(other), other), isTrue);
    });
  });

  group('one hold per server bucket', () {
    const people = 'SearchPeople';
    const posts = 'SearchPosts';
    const media = 'ExploreMedia';
    const lists = 'SearchLists';
    const communities = 'SearchCommunities';
    const trends = 'GetTrends';

    Object emptyFor(String procedure) => switch (procedure.split('/').last) {
      people => pb.SearchPeopleResponse(),
      posts => pb.SearchPostsResponse(),
      media => pb.ExploreMediaResponse(),
      lists => pb.SearchListsResponse(),
      communities => pb.SearchCommunitiesResponse(),
      trends => pb.GetTrendsResponse(),
      final other => throw StateError('unexpected $other'),
    };

    /// Answers RATE_LIMITED for the procedures in [limited] and an empty
    /// response for the rest.
    void limit(Set<String> limited, {String? limitName}) {
      answer = (procedure, _) {
        if (limited.contains(procedure.split('/').last)) {
          throw withDetail(
            connect.Code.resourceExhausted,
            common.ErrorReason.ERROR_REASON_RATE_LIMITED,
            metadata: {'limit': ?limitName},
          );
        }
        return emptyFor(procedure);
      };
    }

    /// Calls every read once; returns the ones that reached the server.
    Future<List<String>> callAll() async {
      final before = transport.calledProcedures.length;
      Future<void> ignoreLimit(Future<Object?> call) async {
        try {
          await call;
        } on SearchRateLimitedException {
          // Held or limited: the call either never left or was refused.
        }
      }

      await ignoreLimit(repo.searchPeople('ab'));
      await ignoreLimit(
        repo.searchPosts('#go', tab: pb.SearchTab.SEARCH_TAB_TOP),
      );
      await ignoreLimit(repo.exploreMedia());
      await ignoreLimit(repo.searchLists('co'));
      await ignoreLimit(repo.searchCommunities('co'));
      await ignoreLimit(repo.getTrends());
      return transport.calledProcedures
          .skip(before)
          .map((p) => p.split('/').last)
          .toList();
    }

    test('the people daily cap holds only SearchPeople', () async {
      limit({people}, limitName: 'search_people_daily');
      await expectLater(
        repo.searchPeople('ab'),
        throwsA(isA<SearchRateLimitedException>()),
      );

      limit({});
      expect(await callAll(), [posts, media, lists, communities, trends]);
    });

    test('a people per-minute limit holds only SearchPeople', () async {
      limit({people});
      await expectLater(
        repo.searchPeople('ab'),
        throwsA(isA<SearchRateLimitedException>()),
      );

      limit({});
      expect(await callAll(), [posts, media, lists, communities, trends]);
    });

    test('a posts limit holds SearchPosts and ExploreMedia only', () async {
      limit({posts});
      await expectLater(
        repo.searchPosts('#go', tab: pb.SearchTab.SEARCH_TAB_TOP),
        throwsA(isA<SearchRateLimitedException>()),
      );

      limit({});
      expect(await callAll(), [people, lists, communities, trends]);
    });

    test('a directory limit holds lists and communities only', () async {
      limit({communities});
      await expectLater(
        repo.searchCommunities('co'),
        throwsA(isA<SearchRateLimitedException>()),
      );

      limit({});
      expect(await callAll(), [people, posts, media, trends]);
    });

    test('a trends limit holds GetTrends only', () async {
      limit({trends});
      await expectLater(
        repo.getTrends(),
        throwsA(isA<SearchRateLimitedException>()),
      );

      limit({});
      expect(await callAll(), [people, posts, media, lists, communities]);
    });

    test('a held read reports the time left and is sent once it ends', () async {
      // No retry_after: the hold keeps a per-minute limit for 30 seconds.
      answer = (_, _) => throw withDetail(
        connect.Code.resourceExhausted,
        common.ErrorReason.ERROR_REASON_RATE_LIMITED,
      );
      await expectLater(
        repo.searchPeople('ab'),
        throwsA(isA<SearchRateLimitedException>()),
      );

      now = const Duration(seconds: 10);
      await expectLater(
        repo.searchPeople('ab'),
        throwsA(
          isA<SearchRateLimitedException>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(seconds: 20),
          ),
        ),
      );
      expect(transport.calledProcedures, hasLength(1));

      now = const Duration(seconds: 31);
      answer = (_, _) => pb.SearchPeopleResponse();
      await repo.searchPeople('ab');
      expect(transport.calledProcedures, hasLength(2));
    });

    test('clearSession releases every bucket', () async {
      limit({people, posts, lists, trends});
      await callAll();

      repo.clearSession();
      limit({});
      expect(await callAll(), [
        people,
        posts,
        media,
        lists,
        communities,
        trends,
      ]);
    });
  });
}
