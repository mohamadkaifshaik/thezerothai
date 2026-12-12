// Phase B gap tests for Creator Studio insights: what a return to the app does
// (InsightsScope's resume reload) and the 28-day chart on the narrowest phone
// with large text.

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/creator_insights/data/creator_insights_repository.dart';
import 'package:dzeroth/features/creator_insights/domain/creator_insights_feature_flag.dart';
import 'package:dzeroth/features/creator_insights/presentation/widgets/insights_metric_tile.dart';
import 'package:dzeroth/features/creator_studio/presentation/creator_studio_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/creator_insights_fixtures.dart';

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

Future<MockCreatorInsightsRepository> _pump(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  double textScale = 1,
  MockCreatorInsightsRepository? repository,
}) async {
  final repo = repository ?? MockCreatorInsightsRepository();
  if (repository == null) {
    when(
      () => repo.load(
        windowDays: any(named: 'windowDays'),
        refresh: any(named: 'refresh'),
      ),
    ).thenAnswer(
      (i) async => insightsResponse(days: i.namedArguments[#windowDays] as int),
    );
  }
  final bloc = _MockOnboardingBloc();
  whenListen(
    bloc,
    const Stream<OnboardingState>.empty(),
    initialState: OnboardingState(
      status: OnboardingStatus.ready,
      enabledFeatures: {kFeatureCreatorInsights},
      profile: identity.Profile(userId: 'creator', handle: 'creator'),
    ),
  );
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) =>
            const Scaffold(body: CreatorStudioScreen()),
      ),
    ],
  );
  addTearDown(router.dispose);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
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
  return repo;
}

/// Sends the app to the background and brings it back, as the OS does.
Future<void> _backgroundAndResume(WidgetTester tester) async {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pump();
  await tester.pump();
}

void main() {
  group('coming back to the app (Phase B)', () {
    testWidgets('inside the cache time it shows the same numbers, no call', (
      tester,
    ) async {
      final repo = await _pump(tester);
      verify(() => repo.load(windowDays: 28, refresh: any(named: 'refresh')))
          .called(1);

      await _backgroundAndResume(tester);

      verifyNever(
        () => repo.load(
          windowDays: any(named: 'windowDays'),
          refresh: any(named: 'refresh'),
        ),
      );
      expect(find.byType(InsightsMetricTile), findsNWidgets(4));
    });

    testWidgets('with nothing fetched yet it asks the server again', (
      tester,
    ) async {
      final repo = MockCreatorInsightsRepository();
      when(
        () => repo.load(
          windowDays: any(named: 'windowDays'),
          refresh: any(named: 'refresh'),
        ),
      ).thenThrow(const NetworkException('offline'));
      await _pump(tester, repository: repo);
      verify(() => repo.load(windowDays: 28, refresh: any(named: 'refresh')))
          .called(1);
      expect(find.byType(InsightsMetricTile), findsNothing);

      when(
        () => repo.load(
          windowDays: any(named: 'windowDays'),
          refresh: any(named: 'refresh'),
        ),
      ).thenAnswer((_) async => insightsResponse());
      await _backgroundAndResume(tester);

      verify(() => repo.load(windowDays: 28, refresh: any(named: 'refresh')))
          .called(1);
      expect(find.byType(InsightsMetricTile), findsNWidgets(4));
    });

    // The expired-cache case (resume after kInsightsCacheTtl) and a resume
    // during the first load are tested on the cubit (refreshIfStale, Phase D):
    // the resume check now uses the cubit's clock, which a test can move.
  });

  group('narrowest phone, text scale 2 (Phase B)', () {
    const narrow = Size(320, 640);

    testWidgets('the 28-day chart draws every day inside the screen', (
      tester,
    ) async {
      await _pump(tester, size: narrow, textScale: 2);
      expect(tester.takeException(), isNull);

      for (var i = 0; i < 28; i++) {
        final bar = find.byKey(ValueKey('insight-bar-$i'));
        expect(bar, findsOneWidget, reason: 'day $i');
        final r = tester.getRect(bar);
        expect(r.left, greaterThanOrEqualTo(0), reason: 'day $i');
        expect(r.right, lessThanOrEqualTo(narrow.width), reason: 'day $i');
      }
    });

    testWidgets('switching to 7 days and back still fits', (tester) async {
      await _pump(tester, size: narrow, textScale: 2);
      await tester.ensureVisible(find.text('7 days'));
      await tester.tap(find.text('7 days'));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('insight-bar-6')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('28 days'));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('insight-bar-27')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
