import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/rankings/domain/ranking_models.dart';
import 'package:dzeroth/features/rankings/presentation/bloc/rankings_cubit.dart';
import 'package:dzeroth/features/rankings/presentation/screens/rankings_screen.dart';
import 'package:dzeroth/features/rankings/presentation/widgets/podium.dart';
import 'package:dzeroth/features/rankings/presentation/widgets/rank_row.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fakes/fake_rankings_repository.dart';

void main() {
  late FakeRankingsRepository repo;
  late RankingsCubit cubit;

  setUp(() {
    repo = FakeRankingsRepository();
    cubit = RankingsCubit(repository: repo);
  });
  tearDown(() => cubit.close());

  Future<GoRouter> open(
    WidgetTester tester, {
    RankingsBoardLink? link,
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => RankingsScreen(link: link),
        ),
        for (final path in [
          '/rankings',
          '/rankings/creator/:handle/:window',
          '/plans/new',
        ])
          GoRoute(path: path, builder: (_, state) => Text('${state.uri}')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      BlocProvider<RankingsCubit>.value(
        value: cubit,
        child: MaterialApp.router(
          theme: appLightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  test('a region completion after reset leaves the next board alone', () async {
    var uid = 'a';
    final c = RankingsCubit(repository: repo, uid: () => uid);
    addTearDown(c.close);
    final write = c.clearRegion();
    uid = 'b';
    c.reset();
    await c.setScope(RankingScope.state);
    await write;
    expect(c.state.scope, RankingScope.state);
    expect(c.state.submittingRegion, isFalse);
    expect(repo.scopes, hasLength(1));
  });

  test('caches per board and switches scopes and windows', () async {
    await cubit.load();
    await cubit.load();
    expect(repo.scopes, [RankingScope.city]);
    await cubit.setScope(RankingScope.state);
    await cubit.setWindow(RankingWindow.month);
    expect(repo.scopes, hasLength(3));
    expect(repo.windows.last, RankingWindow.month);
  });

  testWidgets('three on the podium, the rest in rows; a tap opens the person', (
    tester,
  ) async {
    final router = await open(tester);
    expect(find.byType(Podium), findsOneWidget);
    expect(find.byType(RankRow), findsOneWidget);
    // The first stands between the second and the third.
    final first = tester.getCenter(find.text('Creator a')).dx;
    expect(tester.getCenter(find.text('Creator b')).dx, lessThan(first));
    expect(tester.getCenter(find.text('Creator c')).dx, greaterThan(first));

    await tester.tap(find.text('Creator a'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/rankings/creator/a/week');
  });

  testWidgets('large text and short boards have rows only', (tester) async {
    await open(tester, textScale: 2);
    expect(find.byType(Podium), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the board says how points work', (tester) async {
    await open(tester);
    await tester.scrollUntilVisible(
      find.text('How points work'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('How points work'));
    await tester.pumpAndSettle();
    expect(find.text('Checks in at your plan'), findsOneWidget);
    expect(
      find.textContaining('up to 40 points in any 7 days'),
      findsOneWidget,
    );
    expect(find.textContaining('at least 10 different people'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('your place', () {
    testWidgets('points from too few people say what a place needs', (
      tester,
    ) async {
      repo.viewer = const ViewerRank(
        optedIn: true,
        totalPoints: 243,
        geoCode: 'in.hyd',
        regionLabel: 'Hyderabad',
      );
      await open(tester);
      expect(find.text('No place in Hyderabad yet'), findsOneWidget);
      expect(
        find.text('A place needs responses from 10 people.'),
        findsOneWidget,
      );
    });

    testWidgets('is one line and what to do about it', (tester) async {
      repo.viewer = const ViewerRank(
        optedIn: true,
        rank: 18,
        totalPoints: 860,
        geoCode: 'in.hyd',
        regionLabel: 'Hyderabad',
      );
      final router = await open(tester);
      expect(find.text('18th in Hyderabad'), findsOneWidget);
      expect(find.text('Host a plan to climb'), findsOneWidget);
      await tester.tap(find.text('Host a plan'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/plans/new');
    });

    testWidgets('without a city it asks, says what becomes public and then '
        'joins', (tester) async {
      repo.viewer = const ViewerRank();
      await open(tester);
      await tester.tap(find.text('Choose your city'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppFilterPill, 'Hyderabad').last);
      await tester.pumpAndSettle();
      expect(find.text('Show you on public rankings?'), findsOneWidget);
      expect(find.textContaining('never your exact location'), findsOneWidget);
      // Cancelling writes nothing.
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(repo.joined, isNull);

      await tester.tap(find.text('Choose your city'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppFilterPill, 'Hyderabad').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Join rankings'));
      await tester.pumpAndSettle();
      expect(repo.joined, 'in.hyd');
      expect(find.text('Host a plan'), findsOneWidget);
    });
  });

  group('a shared link', () {
    test('names a board, or nothing this app knows', () {
      final link = RankingsBoardLink.parse(const {
        'scope': 'state',
        'geo': 'IN-KA',
        'window': 'month',
        'category': 'plans',
      })!;
      expect(link.scope, RankingScope.state);
      expect(link.window, RankingWindow.month);
      expect(link.category, RankingCategory.plans);
      expect(
        RankingsBoardLink.parse(const {
          'scope': 'galaxy',
          'geo': 'x',
          'window': 'week',
          'category': 'all',
        }),
        isNull,
      );
    });

    testWidgets('opens on its board and is called after it', (tester) async {
      await cubit.load();
      final router = await open(
        tester,
        link: const RankingsBoardLink(
          scope: RankingScope.state,
          geoCode: 'IN-KA',
          window: RankingWindow.month,
          category: RankingCategory.plans,
        ),
      );
      expect(repo.scopes.last, RankingScope.state);
      expect(repo.geoCodes.last, 'IN-KA');
      expect(repo.windows.last, RankingWindow.month);
      expect(repo.categories.last, RankingCategory.plans);
      // The title, and the pill that changes it.
      expect(find.text('Karnataka'), findsNWidgets(2));
      expect(find.text('Rankings'), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/rankings');
    });
  });
}
