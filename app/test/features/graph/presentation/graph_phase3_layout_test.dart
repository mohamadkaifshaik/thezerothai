import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/session/user_ids.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/bloc/user_list_cubit.dart';
import 'package:dzeroth/features/graph/presentation/graph_list_screen.dart';
import 'package:dzeroth/features/graph/presentation/managed_accounts_screen.dart';
import 'package:dzeroth/features/graph/presentation/widgets/paged_user_list.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/shared/widgets/primitives/feedback/app_load_more_footer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockGraph extends Mock implements GraphRepository {}

class _MockIdentity extends Mock implements IdentityRepository {}

graph.UserListItem _item(String id) => graph.UserListItem(
  user: common.AuthorSnapshot(
    userId: id,
    handle: 'handle_$id',
    displayName: 'A rather long display name for $id',
  ),
);

const _sizes = [Size(360, 780), Size(834, 1112), Size(1440, 900)];

/// The Phase 2 states at phone, tablet and desktop widths, in both themes,
/// left-to-right and right-to-left, at text scale 1 and 2: nothing overflows,
/// and every new control is reachable by keyboard.
void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    required Size size,
    required double scale,
    required TextDirection dir,
    required Brightness brightness,
    _MockGraph? repo,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<GraphRepository>.value(
            value: repo ?? _MockGraph(),
          ),
          RepositoryProvider<IdentityRepository>.value(value: _MockIdentity()),
        ],
        child: MaterialApp(
          theme: buildAppTheme(brightness: brightness),
          builder: (context, child) => Directionality(
            textDirection: dir,
            child: MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
          ),
          home: child,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final size in _sizes) {
    for (final scale in const [1.0, 2.0]) {
      for (final dir in TextDirection.values) {
        for (final brightness in Brightness.values) {
          final env =
              '${size.width.toInt()}dp x$scale ${dir.name} ${brightness.name}';

          testWidgets('load-more failure footer fits and Retry is reachable '
              'by keyboard [$env]', (tester) async {
            var fail = true;
            final cubit = UserListCubit(
              fetchPage: ({required pageSize, required pageToken}) async {
                if (pageToken.isEmpty) {
                  return GraphPage(
                    items: [_item('a'), _item('b')],
                    nextPageToken: 'p2',
                  );
                }
                if (fail) throw const NetworkException('offline');
                return GraphPage(items: [_item('c')], nextPageToken: '');
              },
            );
            addTearDown(cubit.close);
            await pump(
              tester,
              Scaffold(
                body: PagedUserList(
                  cubit: cubit,
                  emptyMessage: 'Nobody',
                  rowBuilder: (context, item) =>
                      SizedBox(height: 64, child: Text(item.user.displayName)),
                ),
              ),
              size: size,
              scale: scale,
              dir: dir,
              brightness: brightness,
            );
            await cubit.loadFirstPage();
            await tester.pumpAndSettle();
            expect(find.byType(AppLoadMoreFooter), findsOneWidget);
            expect(tester.takeException(), isNull);

            fail = false;
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
            // The first Tab lands on Retry (the only control); Enter runs it.
            await tester.sendKeyEvent(LogicalKeyboardKey.enter);
            await tester.pumpAndSettle();
            expect(find.text('A rather long display name for c'), findsOne);
          });

          testWidgets('Blocked with an unavailable row fits [$env]', (
            tester,
          ) async {
            final repo = _MockGraph();
            when(() => repo.commonGround(any(), hosting: any(named: 'hosting')))
                .thenAnswer((_) async => const []);
            when(
              () => repo.listBlockedUsers(
                pageSize: any(named: 'pageSize'),
                pageToken: any(named: 'pageToken'),
              ),
            ).thenAnswer(
              (_) async => GraphPage(
                items: [
                  graph.UserListItem(
                    user: common.AuthorSnapshot(userId: 'hid'),
                    unavailable: true,
                  ),
                  _item('a'),
                ],
                nextPageToken: '',
              ),
            );
            await pump(
              tester,
              const BlockedAccountsScreen(),
              size: size,
              scale: scale,
              dir: dir,
              brightness: brightness,
              repo: repo,
            );
            expect(find.text(kHiddenAccountName), findsOneWidget);
            expect(tester.takeException(), isNull);
          });

          testWidgets('the three-tab people screen fits [$env]', (
            tester,
          ) async {
            final repo = _MockGraph();
            when(() => repo.commonGround(any(), hosting: any(named: 'hosting')))
                .thenAnswer((_) async => const []);
            const empty = GraphPage(items: [], nextPageToken: '');
            when(
              () => repo.listFollowers(
                userId: any(named: 'userId'),
                pageSize: any(named: 'pageSize'),
                pageToken: any(named: 'pageToken'),
              ),
            ).thenAnswer((_) async => empty);
            when(
              () => repo.listFollowing(
                userId: any(named: 'userId'),
                pageSize: any(named: 'pageSize'),
                pageToken: any(named: 'pageToken'),
              ),
            ).thenAnswer((_) async => empty);
            when(
              () => repo.listMutuals(
                userId: any(named: 'userId'),
                pageSize: any(named: 'pageSize'),
                pageToken: any(named: 'pageToken'),
              ),
            ).thenAnswer((_) async => empty);
            await pump(
              tester,
              const GraphListScreen(
                handle: 'kaif',
                userId: 'target',
                viewerUserId: 'me',
                initialTab: GraphListTab.mutuals,
              ),
              size: size,
              scale: scale,
              dir: dir,
              brightness: brightness,
              repo: repo,
            );
            expect(find.text('Followers you know'), findsOneWidget);
            expect(
              find.text('Nobody you follow follows @kaif yet.'),
              findsOneWidget,
            );
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  }
}
