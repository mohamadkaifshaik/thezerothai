import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/bloc/user_list_cubit.dart';
import 'package:dzeroth/features/graph/presentation/widgets/paged_user_list.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/shared/widgets/primitives/feedback/app_load_more_footer.dart';
import 'package:dzeroth/shared/widgets/user/user_list_skeleton.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

graph.UserListItem _item(String id) => graph.UserListItem(
  user: common.AuthorSnapshot(userId: id, handle: id),
);

List<graph.UserListItem> _items(String prefix, int n) => [
  for (var i = 0; i < n; i++) _item('$prefix$i'),
];

void main() {
  final calls = <String>[];
  late Map<String, Object> pages;

  UserListCubit cubit() => UserListCubit(
    fetchPage: ({required pageSize, required pageToken}) async {
      calls.add(pageToken);
      final page = pages[pageToken];
      if (page is Exception) throw page;
      return page! as GraphPage;
    },
  );

  setUp(calls.clear);

  Future<UserListCubit> pump(WidgetTester tester) async {
    final c = cubit();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PagedUserList(
            cubit: c,
            emptyMessage: 'Nobody here yet',
            rowBuilder: (context, item) => SizedBox(
              key: ValueKey(item.user.userId),
              height: 72,
              child: Text(item.user.handle),
            ),
          ),
        ),
      ),
    );
    await c.loadFirstPage();
    await tester.pumpAndSettle();
    return c;
  }

  testWidgets('shows the skeleton while page 1 loads', (tester) async {
    pages = {
      '': GraphPage(items: [_item('a')], nextPageToken: ''),
    };
    final c = cubit();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PagedUserList(cubit: c, emptyMessage: 'Nobody here yet'),
        ),
      ),
    );
    expect(find.byType(UserListSkeleton), findsOneWidget);
    await c.close();
  });

  testWidgets('a short first page that cannot scroll loads the next page '
      'itself', (tester) async {
    pages = {
      '': GraphPage(items: _items('a', 2), nextPageToken: 'p2'),
      'p2': GraphPage(items: _items('b', 2), nextPageToken: ''),
    };
    await pump(tester);
    expect(calls, ['', 'p2']);
    expect(find.text('b1'), findsOneWidget);
  });

  testWidgets('a failed later page keeps the rows and offers an inline '
      'Retry', (tester) async {
    pages = {
      '': GraphPage(items: _items('a', 2), nextPageToken: 'p2'),
      'p2': const NetworkException('offline'),
    };
    await pump(tester);
    expect(find.text('a0'), findsOneWidget);
    expect(find.byType(AppLoadMoreFooter), findsOneWidget);
    expect(find.text("No connection. Couldn't load more."), findsOneWidget);

    pages['p2'] = GraphPage(items: _items('b', 1), nextPageToken: '');
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('b0'), findsOneWidget);
    expect(find.byType(AppLoadMoreFooter), findsNothing);
  });

  testWidgets('a rate-limited later page explains the wait, with no '
      'Retry', (tester) async {
    pages = {
      '': GraphPage(items: _items('a', 2), nextPageToken: 'p2'),
      'p2': const RateLimitedException('slow down'),
    };
    await pump(tester);
    expect(find.text('a0'), findsOneWidget);
    expect(find.textContaining('a bit too fast'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('the empty state can be pulled to refresh', (tester) async {
    pages = {'': const GraphPage(items: [], nextPageToken: '')};
    await pump(tester);
    expect(find.text('Nobody here yet'), findsOneWidget);

    pages[''] = GraphPage(items: [_item('new')], nextPageToken: '');
    await tester.fling(
      find.text('Nobody here yet'),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text('new'), findsOneWidget);
    expect(calls, ['', '']);
  });

  testWidgets('empty pages past the auto cap offer Load more', (tester) async {
    pages = {
      '': const GraphPage(items: [], nextPageToken: 'p2'),
      'p2': const GraphPage(items: [], nextPageToken: 'p3'),
      'p3': const GraphPage(items: [], nextPageToken: 'p4'),
      'p4': GraphPage(items: [_item('found')], nextPageToken: ''),
    };
    await pump(tester);
    expect(find.text('Nobody here yet'), findsOneWidget);
    expect(calls, ['', 'p2', 'p3']);
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(find.text('found'), findsOneWidget);
  });

  testWidgets('a failed first page shows the full-screen error and Retry '
      'reloads', (tester) async {
    pages = {'': const NetworkException('offline')};
    await pump(tester);
    expect(
      find.text('No connection. Check your network and try again.'),
      findsOneWidget,
    );
    pages[''] = GraphPage(items: [_item('a')], nextPageToken: '');
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('a'), findsOneWidget);
  });
}
