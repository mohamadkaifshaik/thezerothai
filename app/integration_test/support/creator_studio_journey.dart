// The Creator Studio journey that the nightly run drives in a real browser:
// open the studio, switch windows, refresh, lose the connection, open a top
// post and come back, then leave. The server side is a scripted repository,
// so the run needs no backend and fails only on the app's own behaviour.

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/creator_insights/data/creator_insights_repository.dart';
import 'package:dzeroth/features/creator_insights/domain/creator_insights_feature_flag.dart';
import 'package:dzeroth/features/creator_insights/presentation/widgets/insights_chart.dart';
import 'package:dzeroth/features/creator_insights/presentation/widgets/insights_metric_tile.dart';
import 'package:dzeroth/features/creator_studio/presentation/creator_studio_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as pb;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

const _studio = '/creator-studio';
const _topPostId = '1234567890123456789';

/// Answers like GetCreatorInsights and records every call. While [offline]
/// is set, calls fail as a dropped connection does.
class ScriptedInsightsRepository implements CreatorInsightsRepository {
  final calls = <int>[];
  bool offline = false;

  @override
  bool get enabled => true;

  @override
  Duration get timeout => kInsightsRequestTimeout;

  @override
  Future<pb.GetCreatorInsightsResponse> load({
    int windowDays = 28,
    bool refresh = false,
  }) async {
    calls.add(windowDays);
    if (offline) throw const NetworkException('offline');
    return _response(windowDays);
  }

  static pb.GetCreatorInsightsResponse _response(int days) =>
      pb.GetCreatorInsightsResponse(
        windowDays: days,
        current: pb.CreatorInsightsTotals(
          impressions: Int64(days * 100),
          engagements: Int64(days * 10),
          followersGained: Int64(days),
          followersLost: Int64(1),
        ),
        previous: pb.CreatorInsightsTotals(impressions: Int64(days * 80)),
        impressionsChangePct: 25,
        engagementsChangePct: 25,
        days: [
          for (var i = 0; i < days; i++)
            pb.CreatorInsightsDay(
              date: '202611${(i + 1).toString().padLeft(2, '0')}',
              impressions: Int64(100),
              engagements: Int64(10),
              followersGained: Int64(1),
            ),
        ],
        topPosts: [
          pb.CreatorTopPost(
            postId: _topPostId,
            text: 'My best post',
            viewCount: Int64(5400),
            likeCount: Int64(12),
          ),
        ],
      );
}

class _OnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// How many days the chart draws.
int _drawn(WidgetTester tester) =>
    tester.widget<InsightsChart>(find.byType(InsightsChart)).values.length;

Future<void> runCreatorStudioJourney(WidgetTester tester) async {
  final repo = ScriptedInsightsRepository();
  final onboarding = _OnboardingBloc();
  whenListen(
    onboarding,
    const Stream<OnboardingState>.empty(),
    initialState: OnboardingState(
      status: OnboardingStatus.ready,
      enabledFeatures: {kFeatureCreatorInsights},
      profile: pb.Profile(userId: 'creator', handle: 'creator'),
    ),
  );
  final router = GoRouter(
    initialLocation: '/home',
    routes: [
      GoRoute(
        path: '/home',
        builder: (context, state) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => context.push(_studio),
              child: const Text('Open Creator Studio'),
            ),
          ),
        ),
      ),
      GoRoute(
        path: _studio,
        builder: (context, state) =>
            const Scaffold(body: CreatorStudioScreen()),
      ),
      GoRoute(
        path: '/post/:id',
        builder: (context, state) => Scaffold(
          appBar: AppBar(),
          body: Text('post ${state.pathParameters['id']}'),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    BlocProvider<OnboardingBloc>.value(
      value: onboarding,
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
  await _settle(tester);

  // 1. Open: one call for the default 14 days, numbers on screen.
  await tester.tap(find.text('Open Creator Studio'));
  await _settle(tester);
  expect(repo.calls, [14], reason: 'opening the studio');
  expect(find.byType(InsightsMetricTile), findsNWidgets(4));
  expect(_drawn(tester), 14);

  // 2. 7 days fetches once; back to 14 comes from the cache with no call.
  await tester.tap(find.text('7 days'));
  await _settle(tester);
  expect(repo.calls, [14, 7], reason: 'switching to 7 days');
  expect(_drawn(tester), 7);
  await tester.tap(find.text('14 days'));
  await _settle(tester);
  expect(repo.calls, [14, 7], reason: 'back to 14 days uses the cache');
  expect(_drawn(tester), 14);

  // 3. Pull to refresh asks the server again.
  final scroll = find.byKey(const ValueKey('insights-scroll'));
  await tester.fling(scroll, const Offset(0, 400), 1000);
  await tester.pumpAndSettle();
  expect(repo.calls, [14, 7, 14], reason: 'pull to refresh');

  // 4. Offline refresh keeps the numbers and says so.
  repo.offline = true;
  await tester.fling(scroll, const Offset(0, 400), 1000);
  await tester.pumpAndSettle();
  expect(repo.calls, [14, 7, 14, 14], reason: 'offline refresh');
  expect(find.byType(InsightsMetricTile), findsNWidgets(4));
  expect(find.text("You're offline. Showing saved insights."), findsOneWidget);
  repo.offline = false;

  // 5. A top post opens, and Back returns to the same numbers with no call.
  await tester.ensureVisible(find.text('My best post'));
  await tester.tap(find.text('My best post'));
  await tester.pumpAndSettle();
  expect(find.text('post $_topPostId'), findsOneWidget);
  await tester.tap(find.byType(BackButton));
  await tester.pumpAndSettle();
  expect(find.byType(CreatorStudioScreen), findsOneWidget);
  expect(find.byType(InsightsMetricTile), findsNWidgets(4));
  expect(repo.calls, [14, 7, 14, 14], reason: 'back from the post');

  // 6. Back leaves the studio for Home. The system's Back: the nightly window
  // is wide, where the page's header has no Back of its own.
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  expect(find.text('Open Creator Studio'), findsOneWidget);
  expect(tester.takeException(), isNull);
}
