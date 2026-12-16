import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/bloc/user_list_cubit.dart';
import 'package:dzeroth/features/graph/presentation/bloc/user_list_state.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:flutter_test/flutter_test.dart';

graph.UserListItem _item(String id) => graph.UserListItem(
  user: common.AuthorSnapshot(userId: id, handle: id),
);

/// Serves pages by token from [pages]; a [Exception] value is thrown instead.
class _Pages {
  _Pages(this.pages);
  final Map<String, Object> pages;
  final calls = <String>[];

  Future<GraphPage> call({
    required int pageSize,
    required String pageToken,
  }) async {
    calls.add(pageToken);
    final page = pages[pageToken];
    if (page is Exception) throw page;
    return page! as GraphPage;
  }
}

void main() {
  group('empty pages (rows the server may not show)', () {
    test('follows the token past an empty first page', () async {
      final pages = _Pages({
        '': const GraphPage(items: [], nextPageToken: 'p2'),
        'p2': GraphPage(items: [_item('a')], nextPageToken: ''),
      });
      final cubit = UserListCubit(fetchPage: pages.call);
      await cubit.loadFirstPage();
      expect(pages.calls, ['', 'p2']);
      expect(cubit.state.items.map((i) => i.user.userId), ['a']);
      expect(cubit.state.status, UserListStatus.ready);
      expect(cubit.state.hasMore, isFalse);
    });

    test('stops after ${UserListCubit.maxEmptyPagesInARow} empty pages in a '
        'row', () async {
      final pages = _Pages({
        '': const GraphPage(items: [], nextPageToken: 'p2'),
        'p2': const GraphPage(items: [], nextPageToken: 'p3'),
        'p3': const GraphPage(items: [], nextPageToken: 'p4'),
        'p4': GraphPage(items: [_item('late')], nextPageToken: ''),
      });
      final cubit = UserListCubit(fetchPage: pages.call);
      await cubit.loadFirstPage();
      expect(pages.calls, ['', 'p2', 'p3']);
      expect(cubit.state.items, isEmpty);
      expect(cubit.state.hasMore, isTrue, reason: 'Load more stays offered');

      await cubit.loadMore();
      expect(pages.calls.last, 'p4');
      expect(cubit.state.items.map((i) => i.user.userId), ['late']);
    });

    test('a short but non-empty page does not auto-continue', () async {
      final pages = _Pages({
        '': GraphPage(items: [_item('a')], nextPageToken: 'p2'),
        'p2': GraphPage(items: [_item('b')], nextPageToken: ''),
      });
      final cubit = UserListCubit(fetchPage: pages.call);
      await cubit.loadFirstPage();
      expect(pages.calls, ['']);
    });
  });

  group('a failed later page', () {
    test('keeps the loaded rows and records loadMoreError', () async {
      final pages = _Pages({
        '': GraphPage(items: [_item('a')], nextPageToken: 'p2'),
        'p2': const NetworkException('offline'),
      });
      final cubit = UserListCubit(fetchPage: pages.call);
      await cubit.loadFirstPage();
      await cubit.loadMore();
      expect(cubit.state.status, UserListStatus.ready);
      expect(cubit.state.items.map((i) => i.user.userId), ['a']);
      expect(cubit.state.loadMoreError, isA<NetworkException>());
      expect(cubit.state.error, isNull);
    });

    test('is never retried by scrolling, only by retryLoadMore', () async {
      final pages = _Pages({
        '': GraphPage(items: [_item('a')], nextPageToken: 'p2'),
        'p2': const NetworkException('offline'),
      });
      final cubit = UserListCubit(fetchPage: pages.call);
      await cubit.loadFirstPage();
      await cubit.loadMore();
      await cubit.loadMore();
      await cubit.loadMore();
      expect(pages.calls, ['', 'p2'], reason: 'one failed fetch only');

      pages.pages['p2'] = GraphPage(items: [_item('b')], nextPageToken: '');
      await cubit.retryLoadMore();
      expect(pages.calls, ['', 'p2', 'p2']);
      expect(cubit.state.items.map((i) => i.user.userId), ['a', 'b']);
      expect(cubit.state.loadMoreError, isNull);
    });

    test('a rate-limited later page keeps the rows too', () async {
      final pages = _Pages({
        '': GraphPage(items: [_item('a')], nextPageToken: 'p2'),
        'p2': const RateLimitedException('slow down'),
      });
      final cubit = UserListCubit(fetchPage: pages.call);
      await cubit.loadFirstPage();
      await cubit.loadMore();
      expect(cubit.state.status, UserListStatus.ready);
      expect(cubit.state.items, hasLength(1));
      expect(cubit.state.loadMoreError, isA<RateLimitedException>());
    });
  });

  group('refresh', () {
    test('keeps the rows on screen while page 1 loads, then replaces '
        'them', () async {
      final gate = Completer<GraphPage>();
      var first = true;
      final cubit = UserListCubit(
        fetchPage: ({required pageSize, required pageToken}) {
          if (first) {
            first = false;
            return Future.value(
              GraphPage(items: [_item('old')], nextPageToken: ''),
            );
          }
          return gate.future;
        },
      );
      await cubit.loadFirstPage();
      final done = cubit.refresh();
      expect(cubit.state.status, UserListStatus.ready);
      expect(cubit.state.items.map((i) => i.user.userId), ['old']);
      gate.complete(GraphPage(items: [_item('new')], nextPageToken: ''));
      await done;
      expect(cubit.state.items.map((i) => i.user.userId), ['new']);
    });

    test('a failed refresh keeps the rows', () async {
      var first = true;
      final cubit = UserListCubit(
        fetchPage: ({required pageSize, required pageToken}) async {
          if (first) {
            first = false;
            return GraphPage(items: [_item('a')], nextPageToken: '');
          }
          throw const NetworkException('offline');
        },
      );
      await cubit.loadFirstPage();
      await cubit.refresh();
      expect(cubit.state.status, UserListStatus.ready);
      expect(cubit.state.items, hasLength(1));
      expect(cubit.state.loadMoreError, isA<NetworkException>());
    });

    test('from a full-screen error it loads page 1 afresh', () async {
      var fail = true;
      final cubit = UserListCubit(
        fetchPage: ({required pageSize, required pageToken}) async {
          if (fail) throw const NetworkException('offline');
          return GraphPage(items: [_item('a')], nextPageToken: '');
        },
      );
      await cubit.loadFirstPage();
      expect(cubit.state.status, UserListStatus.error);
      fail = false;
      await cubit.refresh();
      expect(cubit.state.status, UserListStatus.ready);
      expect(cubit.state.items, hasLength(1));
    });

    test('drops an in-flight load-more page from before the refresh', () async {
      final p2 = Completer<GraphPage>();
      var page1 = 0;
      final cubit = UserListCubit(
        fetchPage: ({required pageSize, required pageToken}) {
          if (pageToken == 'p2') return p2.future;
          page1++;
          return Future.value(
            GraphPage(items: [_item('a$page1')], nextPageToken: 'p2'),
          );
        },
      );
      await cubit.loadFirstPage();
      final more = cubit.loadMore();
      await cubit.refresh();
      p2.complete(GraphPage(items: [_item('stale')], nextPageToken: ''));
      await more;
      expect(cubit.state.items.map((i) => i.user.userId), ['a2']);
    });
  });
}
