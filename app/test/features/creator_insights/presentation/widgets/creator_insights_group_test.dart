import 'dart:io';
import 'dart:ui' as ui;

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/creator_insights/data/creator_insights_repository.dart';
import 'package:dzeroth/features/creator_insights/domain/creator_insights_feature_flag.dart';
import 'package:dzeroth/features/creator_insights/presentation/widgets/insights_metric_tile.dart';
import 'package:dzeroth/features/creator_insights/presentation/widgets/insights_panel.dart';
import 'package:dzeroth/features/creator_studio/presentation/creator_studio_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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
}) async {
  final repo = MockCreatorInsightsRepository();
  when(() => repo.load(windowDays: any(named: 'windowDays'))).thenAnswer(
    (i) async => insightsResponse(days: i.namedArguments[#windowDays] as int),
  );
  final bloc = _MockOnboardingBloc();
  whenListen(
    bloc,
    const Stream<OnboardingState>.empty(),
    initialState: OnboardingState(
      status: OnboardingStatus.ready,
      enabledFeatures: {if (flag) kFeatureCreatorInsights},
    ),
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
    verifyNever(() => repo.load(windowDays: any(named: 'windowDays')));
  });

  for (final e in _sizes.entries) {
    testWidgets('flag on renders the analytics dashboard on ${e.key}', (
      tester,
    ) async {
      final (repo, _) = await _pump(tester, size: e.value);
      expect(find.text('Coming soon'), findsNothing);
      expect(find.byType(InsightsMetricTile), findsNWidgets(4));
      expect(find.text('Daily'), findsOneWidget);
      expect(find.text('1.2K'), findsOneWidget);
      expect(find.text('+13%'), findsNWidgets(2));
      expect(find.text('9'), findsOneWidget);
      expect(find.text('Profile visits'), findsOneWidget);
      expect(find.text('Unavailable'), findsOneWidget);
      expect(find.text(InsightsPanel.topPostsTitle), findsOneWidget);
      expect(find.text(CreatorStudioScreen.footnote), findsOneWidget);
      final impressions = tester.getRect(
        find.byKey(const ValueKey('insight-impressions')),
      );
      final engagements = tester.getRect(
        find.byKey(const ValueKey('insight-engagements')),
      );
      expect(impressions.top, engagements.top);
      expect(impressions.right + 10, closeTo(engagements.left, 0.01));
      expect(find.text('My best post'), findsOneWidget);
      expect(tester.takeException(), isNull);
      verify(() => repo.load(windowDays: 28)).called(1);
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
    when(() => repo.load(windowDays: 7))
        .thenAnswer((_) async => insightsResponse(days: 7, pct: null));
    await tester.tap(find.text('7 days'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(InsightsMetricTile), findsNWidgets(4));
    expect(find.text('+13%'), findsNothing);
  });

  testWidgets('90 days is disabled while the API supports up to 28 days', (
    tester,
  ) async {
    final (repo, _) = await _pump(tester);
    final button = find.ancestor(
      of: find.text('90 days'),
      matching: find.byType(TextButton),
    );
    expect(tester.widget<TextButton>(button).onPressed, isNull);
    verifyNever(() => repo.load(windowDays: 90));
  });

  testWidgets('switching to 7 days reloads', (tester) async {
    final (repo, _) = await _pump(tester);
    await tester.tap(find.text('7 days'));
    await tester.pump();
    await tester.pump();
    verify(() => repo.load(windowDays: 7)).called(1);
  });

  testWidgets('empty shows Not enough data yet', (tester) async {
    final (repo, _) = await _pump(tester);
    when(() => repo.load(windowDays: 7))
        .thenAnswer((_) async => emptyInsights());
    await tester.tap(find.text('7 days'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Not enough data yet'), findsOneWidget);
    expect(find.byType(InsightsMetricTile), findsNothing);
  });

  testWidgets('error shows a retry that reloads', (tester) async {
    final (repo, _) = await _pump(tester);
    when(() => repo.load(windowDays: 7))
        .thenThrow(const NetworkException('offline'));
    await tester.tap(find.text('7 days'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('No connection'), findsOneWidget);
    when(() => repo.load(windowDays: 7))
        .thenAnswer((_) async => insightsResponse(days: 7));
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(InsightsMetricTile), findsNWidgets(4));
  });

  testWidgets('tapping a top post opens it', (tester) async {
    await _pump(tester);
    await tester.ensureVisible(find.text('My best post'));
    await tester.tap(find.text('My best post'));
    await tester.pumpAndSettle();
    expect(find.text('post 1234567890123456789'), findsOneWidget);
  });

  test('formatChangePct', () {
    expect(formatChangePct(12.5), '+13%');
    expect(formatChangePct(3.25), '+3.3%');
    expect(formatChangePct(-3), '-3%');
    expect(formatChangePct(0), '0%');
  });
}
