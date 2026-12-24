import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dzeroth/core/widgets/states/app_tap_area.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/creator_insights/data/creator_insights_repository.dart';
import 'package:dzeroth/features/creator_insights/domain/creator_insights_feature_flag.dart';
import 'package:dzeroth/features/creator_insights/presentation/widgets/insights_chart.dart';
import 'package:dzeroth/features/creator_insights/presentation/widgets/insights_metric_tile.dart';
import 'package:dzeroth/features/creator_insights/presentation/widgets/insights_panel.dart';
import 'package:dzeroth/features/creator_insights/presentation/widgets/top_posts_card.dart';
import 'package:dzeroth/features/creator_studio/presentation/account_card.dart';
import 'package:dzeroth/features/creator_studio/presentation/creator_studio_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/creator_insights_fixtures.dart';
import '../../../../support/helpers/app_fonts.dart';

const _screenshots = bool.fromEnvironment('STUDIO_SCREENSHOTS');

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

const _sizes = {
  'phone': Size(390, 844),
  'tablet': Size(1024, 768),
  'desktop': Size(1440, 900),
};

Future<(MockCreatorInsightsRepository, GoRouter)> _pump(
  WidgetTester tester, {
  bool flag = true,
  Size size = const Size(390, 844),
  String? uid = 'creator',
  Stream<OnboardingState>? onboarding,
  bool flagsPending = false,
}) async {
  final repo = MockCreatorInsightsRepository();
  when(
    () => repo.load(
      windowDays: any(named: 'windowDays'),
      refresh: any(named: 'refresh'),
    ),
  ).thenAnswer(
    (i) async => insightsResponse(days: i.namedArguments[#windowDays] as int),
  );
  final bloc = _MockOnboardingBloc();
  whenListen(
    bloc,
    onboarding ?? const Stream<OnboardingState>.empty(),
    initialState: _onboarding(
      flag: flag,
      uid: uid,
    ).copyWith(flagsPending: flagsPending),
  );
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) =>
            const Scaffold(body: CreatorStudioScreen()),
      ),
      GoRoute(
        path: '/post/:id',
        builder: (context, state) =>
            Scaffold(body: Text('post ${state.pathParameters['id']}')),
      ),
    ],
  );
  addTearDown(router.dispose);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    BlocProvider<OnboardingBloc>.value(
      value: bloc,
      child: RepositoryProvider<CreatorInsightsRepository>.value(
        value: repo,
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(brightness: Brightness.light),
          routerConfig: router,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return (repo, router);
}

OnboardingState _onboarding({bool flag = true, String? uid}) => OnboardingState(
  status: OnboardingStatus.ready,
  enabledFeatures: {if (flag) kFeatureCreatorInsights},
  profile: uid == null ? null : identity.Profile(userId: uid, handle: uid),
);

/// Chooses a window from the header's pill (a phone).
Future<void> _choose(WidgetTester tester, String window) async {
  await tester.tap(find.byKey(const ValueKey('insights-window')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(window).last);
  await tester.pumpAndSettle();
}

/// How many days the chart draws.
int _drawn(WidgetTester tester) =>
    tester.widget<InsightsChart>(find.byType(InsightsChart)).values.length;

void main() {
  setUpAll(() async {
    if (_screenshots) await loadAppFonts();
  });

  testWidgets('flag off shows no placeholder rows and makes no call', (
    tester,
  ) async {
    final (repo, _) = await _pump(tester, flag: false);
    expect(find.text('Coming soon'), findsNothing);
    expect(find.byType(InsightsMetricTile), findsNothing);
    verifyNever(
      () => repo.load(
        windowDays: any(named: 'windowDays'),
        refresh: any(named: 'refresh'),
      ),
    );
  });

  for (final e in _sizes.entries) {
    testWidgets('flag on renders the analytics dashboard on ${e.key}', (
      tester,
    ) async {
      final (repo, _) = await _pump(tester, size: e.value);
      expect(find.text('Coming soon'), findsNothing);
      expect(find.byType(InsightsMetricTile), findsNWidgets(4));
      expect(find.text('1.2K'), findsOneWidget);
      // How each moved since the 14 days before, in words.
      expect(find.text('13% more'), findsNWidgets(2));
      expect(find.text('9 more'), findsOneWidget);
      expect(find.text('Unfollows'), findsOneWidget);
      expect(find.text('2 more'), findsOneWidget);
      expect(find.text('Profile visits'), findsNothing);
      expect(find.text(InsightsPanel.chartTitle), findsOneWidget);
      expect(find.text(TopPostsCard.title), findsOneWidget);
      expect(_drawn(tester), 14);
      Rect at(String key) => tester.getRect(find.byKey(ValueKey(key)));
      final views = at('insight-views');
      expect(views.top, at('insight-likes').top);
      final wide = e.value.width >= InsightsPanel.wideFrom;
      // Four numbers in one row from the tablet breakpoint, two by two on a
      // phone; there the account is left out and the posts are rows.
      if (wide) {
        expect(at('insight-followers').top, views.top);
      } else {
        expect(at('insight-followers').top, greaterThan(views.bottom));
      }
      expect(find.byType(AccountCard), wide ? findsOneWidget : findsNothing);
      expect(find.text('Replies'), wide ? findsOneWidget : findsNothing);
      expect(
        find.text('5.4K views, 12 likes'),
        wide ? findsNothing : findsOneWidget,
      );
      if (e.value.width >= 1024) {
        final chart = tester.getRect(find.byType(InsightsChart));
        final account = tester.getRect(find.byType(AccountCard));
        expect(account.left, greaterThan(chart.right));
      }
      expect(find.text('My best post'), findsOneWidget);
      expect(tester.takeException(), isNull);
      verify(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
          .called(1);
      if (_screenshots) {
        await tester.runAsync(() async {
          final image = await captureImage(
            tester.element(find.byType(MaterialApp)),
          );
          try {
            final bytes = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            final file = File('build/artifacts/studio/insights-${e.key}.png');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
      }
    });
  }

  testWidgets('the % change is hidden when absent', (tester) async {
    final (repo, _) = await _pump(tester);
    when(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
        .thenAnswer((_) async => insightsResponse(days: 7, pct: null));
    await _choose(tester, '7 days');
    await tester.pump();
    await tester.pump();
    expect(find.byType(InsightsMetricTile), findsNWidgets(4));
    expect(find.textContaining('%'), findsNothing);
  });

  testWidgets('only the windows the API supports are offered', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('insights-window')));
    await tester.pumpAndSettle();
    for (final days in kInsightsWindows) {
      expect(find.text('$days days'), findsWidgets);
    }
    expect(find.text('90 days'), findsNothing);
  });

  testWidgets('switching to 7 days reloads; switching back uses the cache', (
    tester,
  ) async {
    final (repo, _) = await _pump(tester);
    await _choose(tester, '7 days');
    await tester.pump();
    await tester.pump();
    verify(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
        .called(1);
    expect(_drawn(tester), 7);
    await _choose(tester, '14 days');
    await tester.pump();
    await tester.pump();
    verify(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
        .called(1);
  });

  testWidgets('pull to refresh fetches the window again', (tester) async {
    final (repo, _) = await _pump(tester);
    await tester.fling(
      find.byKey(const ValueKey('insights-scroll')),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();
    verify(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
        .called(2);
  });

  testWidgets('another account gets its own insights, never the last one\'s', (
    tester,
  ) async {
    final accounts = StreamController<OnboardingState>();
    addTearDown(accounts.close);
    final (repo, _) = await _pump(
      tester,
      uid: 'a',
      onboarding: accounts.stream,
    );
    verify(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
        .called(1);
    accounts.add(_onboarding(uid: 'b'));
    await tester.pump();
    await tester.pump();
    // A new cubit, so a new fetch: the cache of account a is gone with it.
    verify(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
        .called(1);
  });

  testWidgets('empty shows Not enough data yet', (tester) async {
    final (repo, _) = await _pump(tester);
    when(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
        .thenAnswer((_) async => emptyInsights());
    await _choose(tester, '7 days');
    await tester.pump();
    await tester.pump();
    expect(find.text('Not enough data yet'), findsOneWidget);
    expect(find.byType(InsightsMetricTile), findsNothing);
  });

  testWidgets('error shows a retry that reloads', (tester) async {
    final (repo, _) = await _pump(tester);
    when(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
        .thenThrow(const NetworkException('offline'));
    await _choose(tester, '7 days');
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('No connection'), findsOneWidget);
    when(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
        .thenAnswer((_) async => insightsResponse(days: 7));
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(InsightsMetricTile), findsNWidgets(4));
  });

  testWidgets('a failed pull to refresh keeps the numbers and says so', (
    tester,
  ) async {
    final (repo, _) = await _pump(tester);
    expect(find.byType(InsightsMetricTile), findsNWidgets(4));
    when(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
        .thenThrow(const NetworkException('offline'));
    await tester.fling(
      find.byKey(const ValueKey('insights-scroll')),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.byType(InsightsMetricTile), findsNWidgets(4));
    expect(find.textContaining('No connection'), findsNothing);
    expect(
      find.text("You're offline. Showing saved insights."),
      findsOneWidget,
    );
  });

  testWidgets('a failed refresh of an empty window shows the error view', (tester) async {
    final (repo, _) = await _pump(tester);
    when(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
        .thenAnswer((_) async => emptyInsights());
    await _choose(tester, '7 days');
    await tester.pump();
    await tester.pump();
    expect(find.text(InsightsPanel.emptyTitle), findsOneWidget);
    when(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
        .thenThrow(const NetworkException('offline'));
    await tester.fling(
      find.byKey(const ValueKey('insights-scroll')),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('No connection'), findsOneWidget);
    expect(find.text(InsightsPanel.emptyTitle), findsNothing);
  });

  testWidgets('Retry asks the server again for a cached window', (
    tester,
  ) async {
    final (repo, _) = await _pump(tester);
    when(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
        .thenAnswer((_) async => emptyInsights());
    await _choose(tester, '7 days');
    await tester.pump();
    await tester.pump();
    when(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
        .thenThrow(const NetworkException('offline'));
    await tester.fling(
      find.byKey(const ValueKey('insights-scroll')),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();
    clearInteractions(repo);
    when(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
        .thenAnswer((_) async => insightsResponse(days: 7));
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    verify(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
        .called(1);
    expect(find.byType(InsightsMetricTile), findsNWidgets(4));
  });

  testWidgets('tapping a top post opens it', (tester) async {
    await _pump(tester);
    await tester.ensureVisible(find.text('My best post'));
    await tester.tap(find.text('My best post'));
    await tester.pumpAndSettle();
    expect(find.text('post 1234567890123456789'), findsOneWidget);
  });

  test('a change in words, and which way it went', () {
    (String, bool?) said(MetricChange c) => (c.words, c.up);
    expect(said(MetricChange.percent(12.5)), ('13% more', true));
    expect(said(MetricChange.percent(3.25)), ('3.3% more', true));
    expect(said(MetricChange.percent(-3)), ('3% fewer', false));
    expect(said(MetricChange.percent(0)), ('Same as before', null));
    expect(said(MetricChange.count(2)), ('2 more', true));
    expect(said(MetricChange.count(-2)), ('2 fewer', false));
    expect(said(MetricChange.count(0)), ('Same as before', null));
  });

  test('the scale is three round steps that hold the best day', () {
    expect(InsightsChart.scaleTop(840), 900);
    expect(InsightsChart.scaleTop(35), 60);
    expect(InsightsChart.scaleTop(0), 3);
    for (final peak in [1, 4, 9, 10, 31, 99, 100, 101, 1234, 987654]) {
      final top = InsightsChart.scaleTop(peak);
      expect(top, greaterThanOrEqualTo(peak));
      expect(top % 3, 0);
      expect(top, lessThan(peak * 3 + 4), reason: 'the line fills the plot');
    }
  });

  group('Phase D', () {
    test('the chart summary names the total, the busiest day and today', () {
      final now = DateTime.now();
      final days = [
        for (var i = 2; i >= 0; i--) DateTime(now.year, now.month, now.day - i),
      ];
      final peak = days[1];
      final label = InsightsChart.semanticsLabel(days, [
        3,
        140,
        1,
      ], DateFormat.EEEE());
      expect(
        label,
        'Views per day over 3 days: 144 views. '
        'Most on ${DateFormat.EEEE().format(peak)} ${peak.day}, 140 views. '
        'Today, 1 view.',
      );
      expect(
        InsightsChart.semanticsLabel([days.last], [0], DateFormat.EEEE()),
        'Views per day over 1 day: 0 views. Today, 0 views.',
      );
    });

    testWidgets('no call until the uid is known, then exactly one', (
      tester,
    ) async {
      final accounts = StreamController<OnboardingState>();
      addTearDown(accounts.close);
      final (repo, _) = await _pump(
        tester,
        uid: null,
        onboarding: accounts.stream,
      );
      verifyNever(
        () => repo.load(
          windowDays: any(named: 'windowDays'),
          refresh: any(named: 'refresh'),
        ),
      );
      expect(find.byType(InsightsMetricTile), findsNothing);

      accounts.add(_onboarding(uid: 'creator'));
      await tester.pump();
      await tester.pump();
      verify(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
          .called(1);
      expect(find.byType(InsightsMetricTile), findsNWidgets(4));
    });

    testWidgets('pull to refresh asks past the server cache', (tester) async {
      final (repo, _) = await _pump(tester);
      await tester.fling(
        find.byKey(const ValueKey('insights-scroll')),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      verify(() => repo.load(windowDays: 14, refresh: false)).called(1);
      verify(() => repo.load(windowDays: 14, refresh: true)).called(1);
    });

    testWidgets('wide: every window is a button at least 44 px tall', (
      tester,
    ) async {
      await _pump(tester, size: _sizes['tablet']!);
      for (final days in kInsightsWindows) {
        expect(find.widgetWithText(AppTapArea, '$days days'), findsOneWidget);
      }
      final control = find.byKey(const ValueKey('insights-window'));
      expect(tester.getSize(control).height, greaterThanOrEqualTo(44));
    });

    testWidgets('the chart is one screen-reader stop with a summary', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester);
      expect(
        find.bySemanticsLabel(RegExp(r'^Views per day over 14 days: ')),
        findsOneWidget,
      );
      // No bar announces itself any more ("Mon, 12 views").
      expect(
        find.bySemanticsLabel(RegExp(r'^\w{3}, [\d.KM]+ views?$')),
        findsNothing,
      );
      semantics.dispose();
    });

    testWidgets('while the flags are unknown: a neutral skeleton, no overview, '
        'no call', (tester) async {
      final (repo, _) = await _pump(tester, flagsPending: true);
      expect(
        find.byKey(const ValueKey('creator-studio-pending')),
        findsOneWidget,
      );
      expect(find.byType(AccountCard), findsNothing);
      expect(find.byType(InsightsMetricTile), findsNothing);
      verifyNever(
        () => repo.load(
          windowDays: any(named: 'windowDays'),
          refresh: any(named: 'refresh'),
        ),
      );
    });
  });
}
