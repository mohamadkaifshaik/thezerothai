import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/shared/widgets/user/follow_button.dart';
import 'package:dzeroth/features/timeline/presentation/widgets/new_posts_pill.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/shell/home_retap_signal.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/bloc/suggestions_cubit.dart';
import 'package:dzeroth/features/graph/presentation/widgets/user_list_row.dart';
import 'package:dzeroth/features/home/presentation/home_screen.dart';
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/data/push_messaging.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_opt_in_cubit.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/presentation/drafts/pending_posts_cubit.dart';
import 'package:dzeroth/features/timeline/data/timeline_repository.dart';
import 'package:dzeroth/features/timeline/data/timeline_store.dart';
import 'package:dzeroth/features/timeline/domain/feed_key.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_surface.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/helpers/dz_finders.dart';
import '../../../support/fakes/fake_push_messaging.dart';
import '../../../support/fakes/fake_push_opt_in_store.dart';
import '../../../support/helpers/geometry.dart';
import '../../../support/fixtures/posts_fixtures.dart';
import '../../../support/fixtures/suggestions_fixtures.dart';
import '../../../support/rigs/theme_harness.dart';
import '../../../support/fixtures/timeline_fixtures.dart';

class MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class MockNotificationsRepository extends Mock
    implements NotificationsRepository {}

class MockGraphRepository extends Mock implements GraphRepository {}

void main() {
  const feed = FeedKey.home();
  late MockTimelineRepository timeline;
  late MockPostsRepository posts;
  late MockOnboardingBloc onboardingBloc;
  late PendingPostsCubit pending;
  late FakePushMessaging pushMessaging;
  late FakePushOptInStore optInStore;
  late PushCubit push;
  late PushOptInCubit optIn;
  Duration? since;

  setUpAll(() {
    registerFallbackValue(DevicePlatform.DEVICE_PLATFORM_ANDROID);
  });

  setUp(() {
    since = null;
    timeline = MockTimelineRepository();
    posts = MockPostsRepository();
    onboardingBloc = MockOnboardingBloc();
    pending = PendingPostsCubit();
    pushMessaging = FakePushMessaging();
    optInStore = FakePushOptInStore();
    final notifications = MockNotificationsRepository();
    when(() => notifications.enabled).thenReturn(true);
    when(() => notifications.deviceId(any())).thenAnswer((_) async => 'd');
    when(
      () => notifications.registerDevice(
        idempotencyKey: any(named: 'idempotencyKey'),
        deviceId: any(named: 'deviceId'),
        fcmToken: any(named: 'fcmToken'),
        platform: any(named: 'platform'),
      ),
    ).thenAnswer((_) async {});
    push = PushCubit(messaging: pushMessaging, repository: notifications);
    optIn = PushOptInCubit(store: optInStore, push: push);
    when(() => timeline.sinceRefresh(feed)).thenAnswer((_) => since);
    when(() => timeline.sinceRefreshAttempt(feed)).thenAnswer((_) => since);
    when(() => timeline.rateLimitedFor()).thenReturn(null);
    when(() => posts.removedPosts).thenAnswer((_) => const Stream.empty());
  });

  tearDown(() async {
    await pending.close();
    await optIn.close();
    await push.close();
  });

  TransitionBuilder scaled(double textScale) =>
      (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      );

  void stubCached(TimelineSnapshot s) {
    when(() => timeline.cached(feed)).thenAnswer((_) async => s);
  }

  void stubRefresh(TimelineSnapshot s) {
    when(() => timeline.refresh(feed)).thenAnswer((_) async => s);
  }

  Future<void> open(
    WidgetTester tester, {
    Set<String> features = const {'posts'},
    ThemeData? theme,
    bool settle = true,
    GoRouter? router,
    String avatarThumbUrl = '',
    Stream<OnboardingState> states = const Stream<OnboardingState>.empty(),
    double textScale = 1,
    SuggestionsCubit? suggestions,
    HomeRetapSignal? retap,
  }) async {
    whenListen(
      onboardingBloc,
      states,
      initialState: OnboardingState(
        enabledFeatures: features,
        profile: identity.Profile(
          userId: 'me',
          handle: 'me',
          avatarThumbUrl: avatarThumbUrl,
        ),
      ),
    );
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<TimelineRepository>.value(value: timeline),
          RepositoryProvider<PostsRepository>.value(value: posts),
          if (retap != null)
            RepositoryProvider<HomeRetapSignal>.value(value: retap),
          if (suggestions != null)
            RepositoryProvider<GraphRepository>.value(
              value: MockGraphRepository(),
            ),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(value: onboardingBloc),
            BlocProvider<PendingPostsCubit>.value(value: pending),
            BlocProvider<PushCubit>.value(value: push),
            BlocProvider<PushOptInCubit>.value(value: optIn),
            if (suggestions != null)
              BlocProvider<SuggestionsCubit>.value(value: suggestions),
          ],
          child: router == null
              ? MaterialApp(
                  theme: theme ?? appLightTheme,
                  builder: scaled(textScale),
                  home: const HomeScreen(),
                )
              : MaterialApp.router(
                  theme: theme ?? appLightTheme,
                  builder: scaled(textScale),
                  routerConfig: router,
                ),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
    }
  }

  testWidgets('posts flag off: the placeholder remains, no RPC', (
    tester,
  ) async {
    await open(tester, features: const {});

    expect(find.text('Posts'), findsOneWidget);
    expect(find.text('Your timeline is coming soon.'), findsOneWidget);
    expect(findDz(DzIcons.document), findsOneWidget);
    verifyNever(() => timeline.cached(feed));
    verifyNever(() => timeline.refresh(feed));
  });

  group('top bar (PR 3.3)', () {
    testWidgets('the DZEROTH wordmark, still the "Posts" '
        'header for assistive technology', (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      stubCached(snapshotOf([2, 1]));
      stubRefresh(snapshotOf([2, 1]));

      await open(tester, features: const {'posts'});

      expect(find.text('DZEROTH'), findsOneWidget);
      expect(find.text('Posts'), findsNothing);
      expect(
        tester.getSemantics(find.text('DZEROTH')),
        isSemantics(label: 'Posts', isHeader: true),
      );
      expect(tester.takeException(), isNull);
      handle.dispose();
    });

    testWidgets('one timeline: no tab bar; the phone header leaves and '
        'returns', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final snapshot = snapshotOf(List.generate(24, (i) => 24 - i));
      stubCached(snapshot);
      stubRefresh(snapshot);

      await open(tester, features: const {'posts'});

      final feed = find.byType(CustomScrollView);
      final wordmark = find.text('DZEROTH');
      expect(wordmark.hitTestable(), findsOneWidget);
      expect(find.byType(AppTabBar), findsNothing);
      expect(find.text('Following'), findsNothing);

      await tester.drag(feed, const Offset(0, -620));
      await tester.pumpAndSettle();
      expect(wordmark.hitTestable(), findsNothing);

      await tester.drag(feed, const Offset(0, 90));
      await tester.pumpAndSettle();
      expect(wordmark.hitTestable(), findsOneWidget);
      expect(find.text("What's your plan?").hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('renders the cache first, then offers the new post in a pill', (
    tester,
  ) async {
    stubCached(snapshotOf([2, 1]));
    final refreshed = Completer<TimelineSnapshot>();
    when(() => timeline.refresh(feed)).thenAnswer((_) => refreshed.future);

    await open(tester, settle: false);

    // The cache is on screen while the refresh is still in flight.
    expect(find.text('post 2'), findsOneWidget);
    expect(find.text('post 1'), findsOneWidget);
    expect(find.textContaining('new post'), findsNothing);
    final before = tester.getTopLeft(find.text('post 2'));

    refreshed.complete(snapshotOf([3, 2, 1], since: 's2'));
    await tester.pumpAndSettle();

    expect(find.text('Show 1 new post'), findsOneWidget);
    // The button has a row of its own over the first post.
    expect(
      tester.getTopLeft(find.text('post 2')),
      before + const Offset(0, NewPostsPill.rowHeight),
    );
    expect(
      tester.getRect(find.text('Show 1 new post')).top,
      greaterThan(AppHeaderTokens.rowPhone),
    );
    expect(find.text('post 3'), findsNothing);

    await tester.tap(find.text('Show 1 new post'));
    await tester.pumpAndSettle();

    expect(find.text('post 3'), findsOneWidget);
    expect(find.text('Show 1 new post'), findsNothing);
    // The row goes with the button.
    expect(tester.getTopLeft(find.text('post 3')), before);
  });

  testWidgets('further down, the button floats and the posts stay', (
    tester,
  ) async {
    stubCached(snapshotOf(List.generate(24, (i) => 24 - i)));
    final refreshed = Completer<TimelineSnapshot>();
    when(() => timeline.refresh(feed)).thenAnswer((_) => refreshed.future);
    await open(tester, settle: false);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pump(const Duration(seconds: 1));
    final text = [for (var n = 24; n > 0; n--) 'post $n']
        .firstWhere((t) => find.text(t).hitTestable().evaluate().isNotEmpty);
    expect(text, isNot('post 24'));
    final before = tester.getTopLeft(find.text(text));

    refreshed.complete(
      snapshotOf(List.generate(25, (i) => 25 - i), since: 's2'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Show 1 new post'), findsOneWidget);
    expect(tester.getTopLeft(find.text(text)), before);
  });

  testWidgets('empty feed suggests following people', (tester) async {
    stubCached(const TimelineSnapshot());
    stubRefresh(const TimelineSnapshot(sinceToken: 's'));

    await open(tester);

    expect(find.text('Your calm feed starts here'), findsOneWidget);
    expect(find.textContaining('Follow people'), findsOneWidget);
  });

  testWidgets('loading: skeleton rows while the first page is fetched', (
    tester,
  ) async {
    stubCached(const TimelineSnapshot());
    final never = Completer<TimelineSnapshot>();
    when(() => timeline.refresh(feed)).thenAnswer((_) => never.future);

    final handle = tester.ensureSemantics();
    await open(tester, settle: false);

    expect(find.bySemanticsLabel('Loading posts'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    handle.dispose();
    never.complete(const TimelineSnapshot());
    await tester.pumpAndSettle();
  });

  testWidgets('a short page with more posts loads the next one by itself', (
    tester,
  ) async {
    // Two rows leave nothing to scroll, so no scroll would ever ask.
    stubCached(snapshotOf([2, 1], older: 'o1'));
    since = const Duration(seconds: 1);
    when(() => timeline.loadOlder(feed))
        .thenAnswer((_) async => snapshotOf([2, 1]));

    await open(tester);

    verify(() => timeline.loadOlder(feed)).called(1);
    expect(find.text('Your calm feed starts here'), findsNothing);
  });

  testWidgets('no row but more posts: skeleton, not the empty state', (
    tester,
  ) async {
    stubCached(const TimelineSnapshot());
    stubRefresh(const TimelineSnapshot(sinceToken: 's', olderPageToken: 'o'));
    final page = Completer<TimelineSnapshot>();
    when(() => timeline.loadOlder(feed)).thenAnswer((_) => page.future);

    final handle = tester.ensureSemantics();
    await open(tester, settle: false);
    await tester.pump();
    await tester.pump();

    expect(find.text('Your calm feed starts here'), findsNothing);
    expect(find.bySemanticsLabel('Loading posts'), findsWidgets);
    verify(() => timeline.loadOlder(feed)).called(1);
    handle.dispose();
    page.complete(snapshotOf([1]));
    await tester.pumpAndSettle();
    expect(find.text('post 1'), findsOneWidget);
  });

  testWidgets('error with nothing cached: friendly message and Retry', (
    tester,
  ) async {
    stubCached(const TimelineSnapshot());
    when(() => timeline.refresh(feed))
        .thenAnswer((_) async => throw const NetworkException('offline'));

    await open(tester);

    expect(
      find.text('No connection. Check your network and try again.'),
      findsOneWidget,
    );

    stubRefresh(snapshotOf([1]));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('post 1'), findsOneWidget);
  });

  testWidgets('daily read limit: banner over the cache, no retry storm', (
    tester,
  ) async {
    stubCached(snapshotOf([2, 1]));
    when(() => timeline.refresh(feed)).thenAnswer(
      (_) async => throw const RateLimitedException(
        'limited',
        retryAfter: Duration(hours: 3),
        limitName: 'search_daily',
      ),
    );

    await open(tester);

    expect(find.textContaining("today's refresh limit"), findsOneWidget);
    expect(find.text('post 2'), findsOneWidget);

    when(() => timeline.rateLimitedFor()).thenReturn(
      const RateLimitedException(
        'limited',
        retryAfter: Duration(hours: 3),
        limitName: 'search_daily',
      ),
    );
    await tester.pump(const Duration(seconds: 125));
    verify(() => timeline.refresh(feed)).called(1);
  });

  testWidgets('offline over cached posts: banner with Retry that refreshes', (
    tester,
  ) async {
    stubCached(snapshotOf([2, 1]));
    var calls = 0;
    when(() => timeline.refresh(feed)).thenAnswer((_) async {
      calls++;
      if (calls == 1) throw const NetworkException('offline');
      return snapshotOf([2, 1]);
    });

    await open(tester);

    expect(find.text("You're offline. Showing saved posts."), findsOneWidget);
    expect(find.text('post 2'), findsOneWidget);

    await tester.tap(find.widgetWithText(AppPillButton, 'Retry'));
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(find.text("You're offline. Showing saved posts."), findsNothing);
  });

  testWidgets('a rate limit banner offers no Retry', (tester) async {
    stubCached(snapshotOf([2, 1]));
    when(() => timeline.refresh(feed)).thenAnswer(
      (_) async => throw const RateLimitedException(
        'limited',
        retryAfter: Duration(hours: 3),
        limitName: 'search_daily',
      ),
    );

    await open(tester);

    expect(find.textContaining("today's refresh limit"), findsOneWidget);
    expect(find.widgetWithText(AppPillButton, 'Retry'), findsNothing);
  });

  testWidgets('a gap row loads once with its token and is replaced', (
    tester,
  ) async {
    final gap = gapEntry(4);
    stubCached(snapshotOf([5, 4], gapAfter: {4: gap}));
    since = const Duration(seconds: 1);
    when(() => timeline.fillGap(feed, gap.itemKey))
        .thenAnswer((_) async => snapshotOf([5, 4, 3, 2]));

    await open(tester);
    expect(find.text('Show more posts'), findsOneWidget);

    await tester.tap(find.text('Show more posts'));
    await tester.pumpAndSettle();

    verify(() => timeline.fillGap(feed, gap.itemKey)).called(1);
    expect(find.text('Show more posts'), findsNothing);
    expect(find.text('post 3'), findsOneWidget);
    expect(find.text('post 2'), findsOneWidget);
  });

  testWidgets('scrolling past 70% loads the next page once', (tester) async {
    stubCached(snapshotOf([for (var i = 30; i >= 1; i--) i], older: 'o1'));
    since = const Duration(seconds: 1);
    when(() => timeline.loadOlder(feed))
        .thenAnswer((_) async => snapshotOf([for (var i = 30; i >= 1; i--) i]));

    await open(tester);
    verifyNever(() => timeline.loadOlder(feed));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -4000));
    await tester.pumpAndSettle();

    verify(() => timeline.loadOlder(feed)).called(1);
  });

  testWidgets(
    'an older page arriving during upward scrolling keeps the visible post in place',
    (tester) async {
      final ids = [for (var i = 50; i >= 21; i--) i];
      stubCached(snapshotOf(ids, older: 'page-two'));
      since = const Duration(seconds: 1);
      final page = Completer<TimelineSnapshot>();
      when(() => timeline.loadOlder(feed)).thenAnswer((_) => page.future);
      await open(tester);

      final scroll = find.byType(CustomScrollView);
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      final distance = position.maxScrollExtent * 0.42;
      await tester.drag(scroll, Offset(0, -distance));
      await tester.pump();
      await tester.drag(scroll, Offset(0, -distance));
      await tester.pump();
      verify(() => timeline.loadOlder(feed)).called(1);
      await tester.drag(scroll, const Offset(0, 150));
      await tester.pump();

      final visible = ids.firstWhere(
        (id) => find.text('post $id').hitTestable().evaluate().isNotEmpty,
      );
      final row = find.text('post $visible');
      final before = tester.getTopLeft(row);
      page.complete(snapshotOf([...ids, for (var i = 20; i > 0; i--) i]));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(row), before);
    },
  );

  testWidgets('pull-to-refresh shows new posts directly', (tester) async {
    stubCached(snapshotOf([2, 1]));
    stubRefresh(snapshotOf([2, 1]));
    await open(tester);

    stubRefresh(snapshotOf([3, 2, 1], since: 's2'));
    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();

    verify(() => timeline.refresh(feed)).called(2);
    expect(find.text('post 3'), findsOneWidget);
    expect(find.textContaining('new post'), findsNothing);
  });

  group('Home tapped again (HomeRetapSignal)', () {
    List<int> ids() => [for (var i = 30; i >= 1; i--) i];

    double offset(WidgetTester tester) => tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;

    testWidgets('scrolled down: animates to the top, no refresh', (
      tester,
    ) async {
      final retap = HomeRetapSignal();
      addTearDown(retap.dispose);
      stubCached(snapshotOf(ids()));
      stubRefresh(snapshotOf(ids()));
      since = const Duration(seconds: 1);
      await open(tester, retap: retap);
      verifyNever(() => timeline.refresh(feed));

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
      await tester.pumpAndSettle();
      expect(offset(tester), greaterThan(500));

      retap.retap();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // Animating, not jumped.
      expect(offset(tester), greaterThan(0));
      await tester.pumpAndSettle();
      expect(offset(tester), 0);
      verifyNever(() => timeline.refresh(feed));
    });

    testWidgets('reduced motion: jumps to the top at once', (tester) async {
      final retap = HomeRetapSignal();
      addTearDown(retap.dispose);
      stubCached(snapshotOf(ids()));
      since = const Duration(seconds: 1);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await open(tester, retap: retap);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
      await tester.pumpAndSettle();
      expect(offset(tester), greaterThan(500));

      retap.retap();
      await tester.pump();
      expect(offset(tester), 0);
    });

    testWidgets('already at the top: refreshes and shows the new posts', (
      tester,
    ) async {
      final retap = HomeRetapSignal();
      addTearDown(retap.dispose);
      stubCached(snapshotOf([2, 1]));
      stubRefresh(snapshotOf([2, 1]));
      await open(tester, retap: retap);
      verify(() => timeline.refresh(feed)).called(1);

      stubRefresh(snapshotOf([3, 2, 1], since: 's2'));
      retap.retap();
      await tester.pumpAndSettle();

      verify(() => timeline.refresh(feed)).called(1);
      expect(find.text('post 3'), findsOneWidget);
    });
  });

  testWidgets('a refresh that removed a post makes its card disappear', (
    tester,
  ) async {
    stubCached(snapshotOf([3, 2, 1]));
    stubRefresh(snapshotOf([3, 2, 1]));
    await open(tester);
    expect(find.text('post 2'), findsOneWidget);

    // removed_ids dropped post 2 from the cache; no extra RPC beyond the pull.
    stubRefresh(snapshotOf([3, 1], since: 's2'));
    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();

    expect(find.text('post 2'), findsNothing);
    expect(find.text('post 3'), findsOneWidget);
    verify(() => timeline.refresh(feed)).called(2);
  });

  group('foreground refresh', () {
    testWidgets('resume refreshes only after the throttle, never in the '
        'background', (tester) async {
      stubCached(snapshotOf([2, 1]));
      stubRefresh(snapshotOf([2, 1]));
      await open(tester);
      verify(() => timeline.refresh(feed)).called(1);

      // Backgrounded: the foreground tick stops.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      since = const Duration(minutes: 5);
      await tester.pump(const Duration(seconds: 125));
      verifyNever(() => timeline.refresh(feed));

      // Resume 20 s after the last refresh: nothing is sent.
      since = const Duration(seconds: 20);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      verifyNever(() => timeline.refresh(feed));

      // 61 s: one refresh.
      since = const Duration(seconds: 61);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      verify(() => timeline.refresh(feed)).called(1);
    });

    testWidgets('the 30 s tick refreshes at most once per 60 s', (
      tester,
    ) async {
      stubCached(snapshotOf([2, 1]));
      stubRefresh(snapshotOf([2, 1]));
      await open(tester);
      clearInteractions(timeline);

      since = const Duration(seconds: 30);
      await tester.pump(const Duration(seconds: 31));
      verifyNever(() => timeline.refresh(feed));

      since = const Duration(seconds: 61);
      await tester.pump(const Duration(seconds: 30));
      verify(() => timeline.refresh(feed)).called(1);
    });
  });

  PendingPost pendingPost(
    String text, {
    PendingPostStatus status = PendingPostStatus.sending,
    String? error,
    int photosTotal = 0,
    int photosDone = 0,
    bool uploading = false,
  }) => PendingPost(
    localId: 'k1',
    text: text,
    author: common.AuthorSnapshot(userId: 'me', handle: 'me'),
    createdAt: DateTime.now(),
    status: status,
    error: error,
    photosTotal: photosTotal,
    photosDone: photosDone,
    uploading: uploading,
    draftId: 'd1',
  );

  // The sending row's progress bar animates forever, so these open without
  // settling (two pumps) instead of pumpAndSettle.
  testWidgets('shows the optimistic post above the feed', (tester) async {
    stubCached(snapshotOf([2, 1]));
    since = const Duration(seconds: 1);
    pending.add(pendingPost('on its way'));

    await open(tester, settle: false);

    expect(find.text('on its way'), findsOneWidget);
    expect(find.text('Posting...'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });

  testWidgets('a failed post shows its error (no actions without a sender)', (
    tester,
  ) async {
    stubCached(snapshotOf([2, 1]));
    since = const Duration(seconds: 1);
    pending.add(
      pendingPost(
        'lost',
        status: PendingPostStatus.failed,
        error: 'No connection.',
      ),
    );

    await open(tester);

    expect(find.text('No connection.'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('an upload shows which photo it is on', (tester) async {
    stubCached(snapshotOf([2, 1]));
    since = const Duration(seconds: 1);
    pending.add(
      pendingPost('pics', photosTotal: 3, photosDone: 1, uploading: true),
    );

    await open(tester, settle: false);

    expect(find.text('Uploading 2 of 3 photos...'), findsOneWidget);
  });

  testWidgets('deleting an own post removes it from the list at once', (
    tester,
  ) async {
    stubCached(
      TimelineSnapshot(
        entries: [
          postEntry(2, authorId: 'me'),
          postEntry(1),
        ],
        sinceToken: 's',
      ),
    );
    since = const Duration(seconds: 1);
    when(
      () => posts.deletePost(
        postId: postId(2),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async {});

    await open(tester);
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppPillButton, 'Delete'));
    await tester.pumpAndSettle();

    verify(
      () => posts.deletePost(
        postId: postId(2),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).called(1);
    expect(find.text('post 2'), findsNothing);
    expect(find.text('post 1'), findsOneWidget);
  });

  testWidgets('a failed delete brings the post back with a snackbar', (
    tester,
  ) async {
    stubCached(
      TimelineSnapshot(
        entries: [postEntry(2, authorId: 'me')],
        sinceToken: 's',
      ),
    );
    since = const Duration(seconds: 1);
    when(
      () => posts.deletePost(
        postId: postId(2),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async => throw const NetworkException('offline'));

    await open(tester);
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppPillButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('post 2'), findsOneWidget);
    expect(find.textContaining("Couldn't delete the post"), findsOneWidget);
  });

  testWidgets('dark mode: the feed renders with 48dp pill target', (
    tester,
  ) async {
    stubCached(snapshotOf([2, 1]));
    stubRefresh(snapshotOf([3, 2, 1]));

    await open(tester, theme: appDarkTheme);

    final pill = tester.getSize(
      find.byWidgetPredicate((widget) => widget is AppPillButton),
    );
    expect(pill.height, greaterThanOrEqualTo(48));
  });

  testWidgets('wide screens cap the feed width without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    stubCached(snapshotOf([2, 1]));
    since = const Duration(seconds: 1);

    await open(tester);

    expect(tester.takeException(), isNull);
    final width = tester.getSize(find.byType(PostCard).first).width;
    expect(width, AppBreakpoints.mobile);
  });

  group('responsive matrix (W1-9)', () {
    for (final entry in {
      'dark': appDarkTheme,
      'light': appLightTheme,
    }.entries) {
      for (final width in const [360.0, 600.0, 1200.0]) {
        for (final scale in const [1.0, 1.3, 2.0]) {
          testWidgets(
            '${entry.key} ${width.toInt()}dp x$scale: header, row and '
            'posts do not overflow; feed <= 600dp',
            (tester) async {
              tester.view.physicalSize = Size(width, 1600);
              tester.view.devicePixelRatio = 1;
              addTearDown(tester.view.reset);
              stubCached(snapshotOf([3, 2, 1]));
              stubRefresh(snapshotOf([3, 2, 1]));

              await open(tester, theme: entry.value, textScale: scale);

              expect(tester.takeException(), isNull);
              expect(
                find.text(width < 600 ? 'DZEROTH' : 'Home'),
                findsOneWidget,
              );
              expect(find.text('post 3'), findsOneWidget);
              expect(
                tester.getSize(find.byType(PostCard).first).width,
                lessThanOrEqualTo(AppBreakpoints.mobile),
              );
            },
          );
        }
      }
    }
  });

  group('push opt-in card (W2-12)', () {
    const title = 'Turn on notifications';
    const on = {'posts', 'notifications'};

    Future<void> ready() async {
      stubCached(snapshotOf([2, 1]));
      stubRefresh(snapshotOf([2, 1]));
      await push.start();
      await optIn.load('uid-a');
    }

    testWidgets('shows once under the header, above the feed', (tester) async {
      await ready();
      await open(tester, features: on);

      expect(find.text(title), findsOneWidget);
      final card = tester.getTopLeft(find.text(title)).dy;
      expect(card, greaterThan(tester.getBottomLeft(find.text('Home')).dy));
      expect(card, lessThan(tester.getTopLeft(find.text('post 2')).dy));
    });

    testWidgets('a refresh does not add a second card', (tester) async {
      await ready();
      await open(tester, features: on);

      stubRefresh(snapshotOf([3, 2, 1], since: 's2'));
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(find.text('post 3'), findsOneWidget);
      expect(find.text(title), findsOneWidget);
    });

    testWidgets('the notifications flag off: no card', (tester) async {
      await ready();
      await open(tester);

      expect(find.text(title), findsNothing);
    });

    testWidgets('Not now hides it', (tester) async {
      await ready();
      await open(tester, features: on);

      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();

      expect(find.text(title), findsNothing);
      expect(optInStore.records.keys, ['uid-a']);
    });

    testWidgets('a denial shows nothing on Home, not even the hint', (
      tester,
    ) async {
      pushMessaging.nextPermissionAnswer = PushPermission.denied;
      await ready();
      await open(tester, features: on);

      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();

      expect(find.text(title), findsNothing);
      expect(find.textContaining('device settings'), findsNothing);
    });

    for (final entry in {
      'dark': appDarkTheme,
      'light': appLightTheme,
    }.entries) {
      for (final width in const [360.0, 600.0, 1200.0]) {
        for (final scale in const [1.0, 1.3, 2.0]) {
          testWidgets(
            'responsive ${entry.key} ${width.toInt()}dp x$scale: one card, no '
            'overflow, inside the feed column',
            (tester) async {
              tester.view.physicalSize = Size(width, 1600);
              tester.view.devicePixelRatio = 1;
              addTearDown(tester.view.reset);
              await ready();

              await open(
                tester,
                features: on,
                theme: entry.value,
                textScale: scale,
              );

              expect(tester.takeException(), isNull);
              expect(find.text(title), findsOneWidget);
              expect(find.text('post 2'), findsOneWidget);
              expect(
                tester.getSize(find.byType(AppSurface).first).width,
                lessThanOrEqualTo(AppBreakpoints.mobile),
              );
            },
          );
        }
      }
    }

    testWidgets('320dp, 2.0 text: no overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await ready();
      await open(tester, features: on, textScale: 2);

      expect(tester.takeException(), isNull);
      expect(find.text(title), findsOneWidget);
    });
  });

  group("no 'What's your plan?' row", () {
    testWidgets('posts flag off: placeholder only, no tabs', (tester) async {
      await open(tester, features: const {});

      expect(find.text("What's your plan?"), findsNothing);
      expect(find.byType(AppTabBar), findsNothing);
      expect(find.text('Your timeline is coming soon.'), findsOneWidget);
    });

    for (final width in const [360.0, 800.0, 1440.0]) {
      testWidgets('at ${width.toInt()} dp the feed starts under the header', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 900);
        addTearDown(tester.view.reset);
        stubCached(snapshotOf([2, 1]));
        stubRefresh(snapshotOf([2, 1]));
        await open(tester);

        expect(find.text("What's your plan?"), findsNothing);
        expect(find.byType(AppTabBar), findsNothing);
        expect(find.text('post 2'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('who to follow card (W3-19)', () {
    const title = 'Who to follow';
    const on = {'posts', 'notifications', 'graph', 'follow_suggestions'};
    late FakeSuggestionsRepository suggestionRepo;
    late SuggestionsCubit suggestions;

    setUp(() {
      suggestionRepo = FakeSuggestionsRepository([
        for (var i = 1; i <= 5; i++) suggestedUser(i),
      ]);
      suggestions = SuggestionsCubit(repository: suggestionRepo);
      stubCached(snapshotOf([2, 1]));
      stubRefresh(snapshotOf([2, 1]));
    });

    tearDown(() => suggestions.close());

    testWidgets('sits once under the header and the opt-in card, above '
        'the feed', (tester) async {
      // Tall enough to build the header and the feed below the card.
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(600, 1600);
      addTearDown(tester.view.reset);
      await push.start();
      await optIn.load('uid-a');
      await open(tester, features: on, suggestions: suggestions);

      expect(find.text(title), findsOneWidget);
      // Home shows one suggestion at a time; the rest come as it is acted on.
      expect(find.byType(UserListRow), findsOneWidget);
      final card = tester.getTopLeft(find.text(title)).dy;
      expect(card, greaterThan(tester.getBottomLeft(find.text('Home')).dy));
      expect(
        card,
        greaterThan(tester.getTopLeft(find.text('Turn on notifications')).dy),
      );
      expect(card, lessThan(tester.getTopLeft(find.text('post 2')).dy));
      expect(suggestionRepo.calls, 1);
    });

    testWidgets('a refresh keeps one card and does not ask again', (
      tester,
    ) async {
      await open(tester, features: on, suggestions: suggestions);

      stubRefresh(snapshotOf([3, 2, 1], since: 's2'));
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(find.text('post 3'), findsOneWidget);
      expect(find.text(title), findsOneWidget);
      expect(suggestionRepo.calls, 1);
    });

    testWidgets('the flag off: no card and nothing asked, even with the '
        'cubit in scope', (tester) async {
      await open(
        tester,
        features: const {'posts', 'graph'},
        suggestions: suggestions,
      );

      expect(find.text(title), findsNothing);
      expect(suggestionRepo.calls, 0);
      expect(find.text('post 2'), findsOneWidget);
    });

    testWidgets('no suggestions: the header is unchanged', (tester) async {
      suggestionRepo.rows = const [];
      await open(tester, features: on, suggestions: suggestions);

      expect(find.text(title), findsNothing);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('post 2'), findsOneWidget);
    });

    testWidgets('at 1200dp the side column carries it: no card on Home', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 900);
      addTearDown(tester.view.reset);
      await open(tester, features: on, suggestions: suggestions);

      expect(tester.takeException(), isNull);
      expect(find.text(title), findsNothing);
    });

    for (final width in [360.0, 600.0]) {
      testWidgets('lays out at ${width.toInt()}dp without overflow', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 900);
        addTearDown(tester.view.reset);
        await open(tester, features: on, suggestions: suggestions);

        expect(tester.takeException(), isNull);
        expect(find.text(title), findsOneWidget);
        expect(
          tester.getRect(find.byType(UserListRow).first).right,
          lessThanOrEqualTo(width),
        );
      });
    }

    // Every cell of the matrix below the desktop side column, with the
    // targets the ui-catalog demands (Follow, the x).
    forEachThemeAndWidth(
      'matrix: the card fits and its targets are 48dp',
      (tester, env) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(env.size.width, 1200);
        addTearDown(tester.view.reset);
        await open(
          tester,
          features: on,
          suggestions: suggestions,
          theme: env.isDark ? appDarkTheme : appLightTheme,
          textScale: env.textScale,
        );

        expect(tester.takeException(), isNull);
        expect(find.text(title), findsOneWidget);
        expect(find.byType(UserListRow), findsOneWidget);
        expectInsideHorizontally(
          tester,
          find.byType(UserListRow),
          env.size.width,
        );
        expectMinTarget(tester, find.byType(FollowButton).first);
        expect(find.text('Show more'), findsNothing);
      },
      widths: const [360, 600],
      textScales: kMatrixTextScalesLarge,
    );
  });
}
