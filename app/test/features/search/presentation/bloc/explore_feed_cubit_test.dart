import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/features/search/presentation/bloc/explore_feed_cubit.dart';
import 'package:dzeroth/features/search/presentation/bloc/explore_feed_state.dart';
import 'package:dzeroth/features/search/presentation/bloc/trending_paged_cubit.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../../support/fakes/fake_explore_feed_repository.dart';

pb.PostView _photo(String id, [int seconds = 1]) => pb.PostView(
  post: pb.Post(
    postId: id,
    kind: PostKind.POST_KIND_POST,
    createdAt: Timestamp(seconds: Int64(seconds)),
    media: [
      common.MediaRef(
        url: 'https://m.test/$id.webp',
        thumbUrl: 'https://m.test/$id-t.webp',
      ),
    ],
  ),
);

/// A text post: no thumbnail, so no tile.
pb.PostView _text(String id) => pb.PostView(
  post: pb.Post(postId: id, kind: PostKind.POST_KIND_POST),
);

ExploreFeedItem _item(
  pb.PostView post, [
  ExploreFeedSource source = ExploreFeedSource.recommended,
]) => ExploreFeedItem(post: post, source: source);

ExploreFeedPage _page(List<ExploreFeedItem> items, String? token) =>
    ExploreFeedPage(items: items, nextPageToken: token);

List<String> _ids(ExploreFeedState s) => [
  for (final e in s.entries) e.tile.postId,
];

void main() {
  group('ExploreFeedCubit', () {
    blocTest<ExploreFeedCubit, ExploreFeedState>(
      'start emits loading then ready with entries carrying their source',
      build: () => ExploreFeedCubit(
        repository: FakeExploreFeedRepository(
          pages: {
            null: _page([
              _item(_photo('p1'), ExploreFeedSource.following),
              _item(_photo('p2'), ExploreFeedSource.viral),
              _item(_photo('p3')),
            ], 'next'),
          },
        ),
      ),
      act: (cubit) => cubit.start(),
      expect: () => [
        isA<ExploreFeedState>().having(
          (s) => s.status,
          'status',
          PagedStatus.loading,
        ),
        isA<ExploreFeedState>()
            .having((s) => s.status, 'status', PagedStatus.ready)
            .having((s) => _ids(s), 'ids', ['p1', 'p2', 'p3'])
            .having((s) => [for (final e in s.entries) e.source], 'sources', [
              ExploreFeedSource.following,
              ExploreFeedSource.viral,
              ExploreFeedSource.recommended,
            ])
            .having((s) => s.hasMore, 'hasMore', isTrue),
      ],
    );

    test('asks with the page size and skips posts that have no tile', () async {
      final repo = FakeExploreFeedRepository(
        pages: {
          null: _page([_item(_text('t')), _item(_photo('p1'))], null),
        },
      );
      final cubit = ExploreFeedCubit(repository: repo, pageSize: 7);
      await cubit.start();
      expect(repo.pageSizes, [7]);
      expect(_ids(cubit.state), ['p1']);
      expect(cubit.state.hasMore, isFalse);
      await cubit.close();
    });

    test('loadMore appends and dedupes a repeated postId', () async {
      final repo = FakeExploreFeedRepository(
        pages: {
          null: _page([
            _item(_photo('p1'), ExploreFeedSource.following),
            _item(_photo('p2')),
          ], 'next'),
          'next': _page([
            _item(_photo('p2'), ExploreFeedSource.viral),
            _item(_photo('p3'), ExploreFeedSource.viral),
          ], null),
        },
      );
      final cubit = ExploreFeedCubit(repository: repo);
      await cubit.start();
      await cubit.loadMore();
      expect(_ids(cubit.state), ['p1', 'p2', 'p3']);
      // The first occurrence of p2 wins, source included.
      expect(cubit.state.entries[1].source, ExploreFeedSource.recommended);
      expect(cubit.state.hasMore, isFalse);
      expect(repo.tokens, [null, 'next']);
      await cubit.close();
    });

    test('hide removes the post and keeps the others, with no call', () async {
      final repo = FakeExploreFeedRepository(
        pages: {
          null: _page([_item(_photo('p1')), _item(_photo('p2'))], null),
        },
      );
      final cubit = ExploreFeedCubit(repository: repo);
      await cubit.start();
      cubit.hide('p1');
      expect(_ids(cubit.state), ['p2']);
      expect(repo.calls, 1);
      await cubit.close();
    });

    test(
      'hide calls markNotInterested and keeps the local hide when it fails',
      () async {
        final repo = FakeExploreFeedRepository(
          pages: {
            null: _page([_item(_photo('p1')), _item(_photo('p2'))], null),
          },
        )..notInterestedError = StateError('boom');
        final cubit = ExploreFeedCubit(repository: repo);
        await cubit.start();
        cubit.hide('p1');
        expect(_ids(cubit.state), ['p2']);
        await Future<void>.delayed(Duration.zero);
        expect(repo.notInterested, ['p1']);
        expect(_ids(cubit.state), ['p2']);
        expect(cubit.state.error, isNull);
        await cubit.close();
      },
    );

    test('hiding the same post twice sends one markNotInterested', () async {
      final repo = FakeExploreFeedRepository(
        pages: {
          null: _page([_item(_photo('p1')), _item(_photo('p2'))], null),
        },
      );
      final cubit = ExploreFeedCubit(repository: repo);
      await cubit.start();
      cubit.hide('p1');
      cubit.hide('p1');
      await Future<void>.delayed(Duration.zero);
      expect(repo.notInterested, ['p1']);
      expect(_ids(cubit.state), ['p2']);
      await cubit.close();
    });

    test('a hidden post stays hidden after refresh and loadMore', () async {
      final repo = FakeExploreFeedRepository(
        pages: {
          null: _page([_item(_photo('p1')), _item(_photo('p2'))], 'next'),
          'next': _page([_item(_photo('p1')), _item(_photo('p3'))], null),
        },
      );
      final cubit = ExploreFeedCubit(repository: repo);
      await cubit.start();
      cubit.hide('p1');
      await cubit.refresh();
      expect(_ids(cubit.state), ['p2']);
      await cubit.loadMore();
      expect(_ids(cubit.state), ['p2', 'p3']);
      await cubit.close();
    });

    test('refresh keeps the source of posts that are still shown', () async {
      final repo = FakeExploreFeedRepository(
        pages: {
          null: _page([_item(_photo('p1'), ExploreFeedSource.following)], null),
        },
      );
      final cubit = ExploreFeedCubit(repository: repo);
      await cubit.start();
      repo.pages[null] = _page([
        _item(_photo('p1'), ExploreFeedSource.following),
        _item(_photo('p9'), ExploreFeedSource.viral),
      ], null);
      await cubit.refresh();
      expect(_ids(cubit.state), ['p1', 'p9']);
      expect(cubit.state.entries[0].source, ExploreFeedSource.following);
      expect(cubit.state.entries[1].source, ExploreFeedSource.viral);
      await cubit.close();
    });

    test('refresh labels a post with the feed that supplies it now', () async {
      final repo = FakeExploreFeedRepository(
        pages: {
          null: _page([_item(_photo('p1'), ExploreFeedSource.viral)], null),
        },
      );
      final cubit = ExploreFeedCubit(repository: repo);
      await cubit.start();
      expect(cubit.state.entries.single.source, ExploreFeedSource.viral);
      repo.pages[null] = _page([
        _item(_photo('p1'), ExploreFeedSource.following),
      ], null);
      await cubit.refresh();
      expect(cubit.state.entries.single.source, ExploreFeedSource.following);
      await cubit.close();
    });

    test(
      'SearchUnavailableException on the first page is unavailable',
      () async {
        final repo = FakeExploreFeedRepository()
          ..error = const SearchUnavailableException('search');
        final cubit = ExploreFeedCubit(repository: repo);
        await cubit.start();
        expect(cubit.state.status, PagedStatus.unavailable);
        await cubit.retry();
        expect(cubit.state.status, PagedStatus.unavailable);
        expect(repo.calls, 1);
        await cubit.close();
      },
    );

    test('a failed first page is failed, and retry makes it ready', () async {
      final repo = FakeExploreFeedRepository(
        pages: {
          null: _page([_item(_photo('p1'))], null),
        },
      )..error = Exception('boom');
      final cubit = ExploreFeedCubit(repository: repo);
      await cubit.start();
      expect(cubit.state.status, PagedStatus.failed);
      expect(cubit.state.error, isA<Exception>());
      expect(cubit.state.entries, isEmpty);
      repo.error = null;
      await cubit.retry();
      expect(cubit.state.status, PagedStatus.ready);
      expect(_ids(cubit.state), ['p1']);
      expect(cubit.state.error, isNull);
      await cubit.close();
    });

    test('a page that comes back empty with a token does not stall', () async {
      final repo = FakeExploreFeedRepository(
        pages: {
          null: _page(const [], 'next'),
          'next': _page([_item(_photo('x'))], null),
        },
      );
      final cubit = ExploreFeedCubit(repository: repo);
      await cubit.start();
      expect(cubit.state.status, PagedStatus.ready);
      expect(_ids(cubit.state), ['x']);
      expect(cubit.state.stalled, isFalse);
      expect(cubit.state.hasMore, isFalse);
      expect(repo.tokens, [null, 'next']);
      await cubit.close();
    });

    test('an expired token on page 2 restarts and bumps resetSerial', () async {
      final repo =
          FakeExploreFeedRepository(
              pages: {
                null: _page([_item(_photo('p1'))], 'next'),
                'next': _page([_item(_photo('p2'))], null),
              },
            )
            ..errorOnCall[1] = const SearchInvalidQueryException(
              field: 'page_token',
            );
      final cubit = ExploreFeedCubit(repository: repo);
      await cubit.start();
      expect(cubit.state.resetSerial, 0);
      await cubit.loadMore();
      // The restarted round (page one) still follows the token for more rows.
      expect(repo.tokens, [null, 'next', null, 'next']);
      expect(cubit.state.status, PagedStatus.ready);
      expect(cubit.state.resetSerial, 1);
      expect(cubit.state.pagingFailed, isFalse);
      expect(cubit.state.error, isNull);
      expect(_ids(cubit.state), ['p1', 'p2']);
      await cubit.close();
    });

    test(
      'refresh keeps the entries while loading and notices a failure',
      () async {
        final repo = FakeExploreFeedRepository(
          pages: {
            null: _page([_item(_photo('p1')), _item(_photo('p2'))], null),
          },
        );
        final cubit = ExploreFeedCubit(repository: repo);
        await cubit.start();
        final seen = <ExploreFeedState>[];
        final sub = cubit.stream.listen(seen.add);
        repo.error = Exception('offline');
        await cubit.refresh();
        await Future<void>.delayed(Duration.zero);
        await sub.cancel();
        expect(seen, hasLength(2));
        expect(seen.first.refreshing, isTrue);
        expect(_ids(seen.first), ['p1', 'p2']);
        expect(seen.last.refreshing, isFalse);
        expect(seen.last.notice, isA<Exception>());
        expect(_ids(seen.last), ['p1', 'p2']);
        expect(cubit.state.status, PagedStatus.ready);
        await cubit.close();
      },
    );

    test('states with the same values are equal', () async {
      final pages = {
        null: _page([_item(_photo('p1'))], null),
      };
      final a = ExploreFeedCubit(
        repository: FakeExploreFeedRepository(pages: pages),
      );
      final b = ExploreFeedCubit(
        repository: FakeExploreFeedRepository(pages: pages),
      );
      await a.start();
      await b.start();
      expect(a.state, b.state);
      expect(a.state.hashCode, b.state.hashCode);
      a.hide('p1');
      expect(a.state, isNot(b.state));
      await a.close();
      await b.close();
    });
  });
}
