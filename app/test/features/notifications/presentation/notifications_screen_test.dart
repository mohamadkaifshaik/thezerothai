import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/app/session_wiring.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as plans;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as posts;
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/data/notifications_store.dart';
import 'package:dzeroth/features/notifications/data/push_messaging.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_opt_in_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/unread_badge_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/notifications_screen.dart';
import 'package:dzeroth/features/notifications/presentation/widgets/follow_requests_row.dart';
import 'package:dzeroth/features/notifications/presentation/widgets/notification_row.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pb.dart'
    as pb;
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import 'package:dzeroth/shared/widgets/primitives/feedback/app_notice_banner.dart';
import 'package:dzeroth/shared/widgets/primitives/feedback/app_skeleton.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_surface.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:dzeroth/shared/widgets/user/follow_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/fakes/fake_beacons_server.dart';
import '../../../support/fakes/fake_push_messaging.dart';
import '../../../support/fakes/fake_push_opt_in_store.dart';
import '../../../support/fixtures/beacons_fixtures.dart';
import '../../../support/fixtures/notifications_fixtures.dart';

class MockNotificationsRepository extends Mock
    implements NotificationsRepository {}

class MockGraphRepository extends Mock implements GraphRepository {}

class MockPostsRepository extends Mock implements PostsRepository {}

class MockBeaconsRepository extends Mock implements BeaconsRepository {}

class MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

void main() {
  late MockNotificationsRepository repo;
  late MockOnboardingBloc onboarding;
  late MockGraphRepository graphRepo;
  late UnreadBadgeCubit badge;
  late FakePushMessaging messaging;
  late PushCubit push;
  late PushOptInCubit optIn;
  late FakePushOptInStore optInStore;
  late List<String> visited;

  setUpAll(() {
    registerFallbackValue(DevicePlatform.DEVICE_PLATFORM_ANDROID);
    registerFallbackValue(<String>[]);
  });

  setUp(() {
    repo = MockNotificationsRepository();
    onboarding = MockOnboardingBloc();
    graphRepo = MockGraphRepository();
    when(() => graphRepo.followRequestsUnavailable).thenReturn(false);
    when(() => graphRepo.cached(any())).thenReturn(null);
    badge = UnreadBadgeCubit();
    messaging = FakePushMessaging(supported: false);
    push = PushCubit(messaging: messaging, repository: repo);
    optInStore = FakePushOptInStore();
    optIn = PushOptInCubit(store: optInStore, push: push);
    visited = [];
    when(() => repo.enabled).thenReturn(true);
    when(() => repo.sinceRefresh).thenReturn(null);
    when(() => repo.sinceRefreshAttempt).thenReturn(null);
    when(() => repo.rateLimitedFor()).thenReturn(null);
    when(() => repo.markSeen(any())).thenAnswer((_) async => kNotifBase);
  });

  tearDown(() async {
    await optIn.close();
    await push.close();
    await badge.close();
  });

  Future<void> open(
    WidgetTester tester, {
    Set<String> features = const {'notifications'},
    ThemeData? theme,
    Size size = const Size(400, 800),
    double textScale = 1,
    bool settle = true,
    PostsRepository? postsRepo,
    BeaconsRepository? plansRepo,
    TextDirection textDirection = TextDirection.ltr,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(enabledFeatures: features),
    );
    await optIn.close();
    optIn = PushOptInCubit(store: optInStore, push: push);
    await optIn.load('uid-a');
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const NotificationsScreen(),
        ),
        GoRoute(
          path: '/post/:id',
          builder: (context, state) {
            visited.add('/post/${state.pathParameters['id']}');
            return const Scaffold(body: Text('post page'));
          },
        ),
        GoRoute(
          path: '/follow-requests',
          builder: (context, state) {
            visited.add('/follow-requests');
            return const Scaffold(body: Text('requests page'));
          },
        ),
        GoRoute(
          path: '/u/:userId',
          builder: (context, state) {
            visited.add('/u/${state.pathParameters['userId']}');
            return const Scaffold(body: Text('profile page'));
          },
        ),
        GoRoute(
          path: '/plans/:id',
          builder: (context, state) {
            visited.add('/plans/${state.pathParameters['id']}');
            return const Scaffold(body: Text('plan page'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<NotificationsRepository>.value(value: repo),
          RepositoryProvider<GraphRepository>.value(value: graphRepo),
          if (postsRepo != null)
            RepositoryProvider<PostsRepository>.value(value: postsRepo),
          if (plansRepo != null)
            RepositoryProvider<BeaconsRepository>.value(value: plansRepo),
          RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(value: onboarding),
            BlocProvider<UnreadBadgeCubit>.value(value: badge),
            BlocProvider<PushCubit>.value(value: push),
            BlocProvider<PushOptInCubit>.value(value: optIn),
          ],
          child: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
            ),
            child: MaterialApp.router(
              theme: theme ?? appLightTheme,
              routerConfig: router,
              builder: (context, child) =>
                  Directionality(textDirection: textDirection, child: child!),
            ),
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

  void stubList(NotificationsSnapshot s, {NotificationsSnapshot? refreshed}) {
    when(() => repo.cached()).thenAnswer((_) async => s);
    when(() => repo.refresh()).thenAnswer((_) async => refreshed ?? s);
  }

  testWidgets('flag off: placeholder, no RPC', (tester) async {
    await open(tester, features: const {});

    expect(find.text("Notifications aren't available yet"), findsOneWidget);
    verifyNever(() => repo.cached());
    verifyNever(() => repo.refresh());
  });

  testWidgets('loading: skeleton while the first fetch runs', (tester) async {
    when(() => repo.cached()).thenAnswer((_) async => snapshotOfNotifs([]));
    final never = Completer<NotificationsSnapshot>();
    when(() => repo.refresh()).thenAnswer((_) => never.future);

    await open(tester, settle: false);

    expect(find.bySemanticsLabel('Loading notifications'), findsOneWidget);
  });

  testWidgets('empty: icon, title and guidance', (tester) async {
    stubList(snapshotOfNotifs([], since: 's'));

    await open(tester);

    expect(find.text('No notifications yet'), findsOneWidget);
    expect(find.textContaining('New followers'), findsOneWidget);
  });

  testWidgets('data: rows, collapsed likes, unread semantics', (tester) async {
    final seen = kNotifBase.subtract(const Duration(minutes: 30));
    stubList(
      snapshotOfNotifs([
        notif('a', minutesAgo: 5),
        notif(
          'b',
          minutesAgo: 60,
          type: NotificationType.NOTIFICATION_TYPE_LIKE,
          actorCount: 3,
          postId: '9',
          displayName: 'Bob',
          actorId: 'u3',
        ),
      ], seenAt: seen),
    );

    await open(tester);

    expect(find.text('Alice followed you'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Alice followed you, .* ago, unread')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('Bob and 2 others liked your post, .* ago')),
      findsOneWidget,
    );
    // The older row is not read as unread.
    expect(
      find.bySemanticsLabel(RegExp('Bob and 2 others liked your post.*unread')),
      findsNothing,
    );
  });

  group('responsive matrix (W1-9)', () {
    for (final entry in {
      'dark': appDarkTheme,
      'light': appLightTheme,
    }.entries) {
      for (final width in const [360.0, 600.0, 1200.0]) {
        for (final scale in const [1.0, 1.3, 2.0]) {
          testWidgets(
            '${entry.key} ${width.toInt()}dp x$scale: tabs and rows do not '
            'overflow; both tabs render',
            (tester) async {
              stubList(
                snapshotOfNotifs([
                  notif('a', minutesAgo: 1),
                  notif(
                    'b',
                    minutesAgo: 5,
                    type: NotificationType.NOTIFICATION_TYPE_MENTION,
                    postId: '7',
                    displayName: 'A rather long display name for a mention',
                    actorId: 'u5',
                  ),
                ], seenAt: kNotifBase),
              );
              await open(
                tester,
                theme: entry.value,
                size: Size(width, 1200),
                textScale: scale,
              );
              expect(tester.takeException(), isNull);

              await tester.tap(find.text('Mentions'));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              expect(find.textContaining('mentioned you'), findsOneWidget);
            },
          );
        }
      }
    }
  });

  group('All / Mentions tabs (W1-6)', () {
    List<pb.Notification> mixed() => [
      notif('f', minutesAgo: 1),
      notif(
        'm',
        minutesAgo: 2,
        type: NotificationType.NOTIFICATION_TYPE_MENTION,
        postId: '7',
        displayName: 'Mia',
        actorId: 'u5',
      ),
      notif(
        'r',
        minutesAgo: 3,
        type: NotificationType.NOTIFICATION_TYPE_REPLY,
        postId: '8',
        displayName: 'Rae',
        actorId: 'u6',
      ),
      notif(
        'l',
        minutesAgo: 4,
        type: NotificationType.NOTIFICATION_TYPE_LIKE,
        postId: '9',
        displayName: 'Lou',
        actorId: 'u7',
      ),
    ];

    testWidgets('All shows everything; Mentions filters the loaded rows with '
        'no extra RPC', (tester) async {
      stubList(snapshotOfNotifs(mixed(), seenAt: kNotifBase));
      await open(tester);

      expect(find.text('All'), findsOneWidget);
      expect(find.text('Mentions'), findsOneWidget);
      expect(find.text('Alice followed you'), findsOneWidget);
      clearInteractions(repo);

      await tester.tap(find.text('Mentions'));
      await tester.pumpAndSettle();

      expect(find.text('Mia mentioned you'), findsOneWidget);
      expect(find.text('Rae replied to you'), findsOneWidget);
      expect(find.text('Alice followed you'), findsNothing);
      expect(find.text('Lou liked your post'), findsNothing);
      verifyNoMoreInteractions(repo);

      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      expect(find.text('Lou liked your post'), findsOneWidget);
    });

    testWidgets('Mentions with none loaded: empty state, and a way to look '
        'further back when older pages exist', (tester) async {
      stubList(snapshotOfNotifs([notif('f')], older: 'p1', seenAt: kNotifBase));
      await open(tester);

      await tester.tap(find.text('Mentions'));
      await tester.pumpAndSettle();

      expect(find.text('No mentions yet'), findsOneWidget);
      expect(find.text('Look through older notifications'), findsOneWidget);
    });

    group('P1-10 a sparse filtered tab fetches older pages', () {
      List<pb.Notification> follows(String prefix, int n, int from) => [
        for (var i = 0; i < n; i++)
          notif('$prefix$i', minutesAgo: from + i, actorId: 'a$i'),
      ];

      testWidgets('at most 3 pages per visit, none on All', (tester) async {
        var loaded = follows('f', 3, 1);
        stubList(snapshotOfNotifs(loaded, older: 'p0', seenAt: kNotifBase));
        var pages = 0;
        when(() => repo.loadOlder()).thenAnswer((_) async {
          pages++;
          loaded = [...loaded, ...follows('o$pages-', 3, 100 * pages)];
          return snapshotOfNotifs(loaded, older: 'p$pages', seenAt: kNotifBase);
        });
        await open(tester);
        // All shows every row: nothing fetched on its own.
        verifyNever(() => repo.loadOlder());

        await tester.tap(find.text('Mentions'));
        await tester.pumpAndSettle();
        verify(() => repo.loadOlder()).called(3);
        expect(find.text('No mentions yet'), findsOneWidget);
        expect(find.text('Look through older notifications'), findsOneWidget);

        // A new visit may look again, with the same limit.
        await tester.tap(find.text('All'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mentions'));
        await tester.pumpAndSettle();
        verify(() => repo.loadOlder()).called(3);
      });

      testWidgets('it stops once enough rows match', (tester) async {
        List<pb.Notification> mentions(String prefix, int n, int from) => [
          for (var i = 0; i < n; i++)
            notif(
              '$prefix$i',
              minutesAgo: from + i,
              type: NotificationType.NOTIFICATION_TYPE_MENTION,
              postId: '$i',
              actorId: 'm$i',
            ),
        ];
        final first = mentions('m', 4, 1);
        stubList(snapshotOfNotifs(first, older: 'p0', seenAt: kNotifBase));
        when(() => repo.loadOlder()).thenAnswer(
          (_) async => snapshotOfNotifs(
            [...first, ...mentions('o', 8, 100)],
            older: 'p1',
            seenAt: kNotifBase,
          ),
        );
        await open(tester);
        await tester.tap(find.text('Mentions'));
        await tester.pumpAndSettle();
        verify(() => repo.loadOlder()).called(1);
      });

      testWidgets('a failed page stops it', (tester) async {
        stubList(
          snapshotOfNotifs(follows('f', 2, 1), older: 'p0', seenAt: kNotifBase),
        );
        when(() => repo.loadOlder())
            .thenThrow(const NetworkException('offline'));
        await open(tester);
        await tester.tap(find.text('Mentions'));
        await tester.pumpAndSettle();
        verify(() => repo.loadOlder()).called(1);
      });
    });

    testWidgets('the tabs are equal-width and announced as a group', (
      tester,
    ) async {
      stubList(snapshotOfNotifs(mixed(), seenAt: kNotifBase));
      final handle = tester.ensureSemantics();
      await open(tester);

      final bar = tester.getRect(find.byType(AppTabBar));
      expect(
        tester.getCenter(find.text('All')).dx,
        closeTo(bar.left + 12 + (bar.width - 24) / 4, 1),
      );
      expect(
        tester.getCenter(find.text('Mentions')).dx,
        closeTo(bar.right - 12 - (bar.width - 24) / 4, 1),
      );
      expect(find.bySemanticsLabel('Notifications timelines'), findsOneWidget);
      handle.dispose();
    });
  });

  testWidgets('excerpts and plan titles, read once across the tabs', (
    tester,
  ) async {
    const planId = '1234567890123456789';
    final postsRepo = MockPostsRepository();
    final plansRepo = MockBeaconsRepository();
    when(() => postsRepo.getPost('1')).thenAnswer(
      (_) async =>
          posts.PostView(post: posts.Post(text: 'Thanks   for stopping by.')),
    );
    when(() => postsRepo.getPost('2'))
        .thenThrow(const NotFoundException('Post unavailable'));
    when(
      () => plansRepo.listParticipants(
        beaconId: planId,
        filter: plans.ParticipantFilter.PARTICIPANT_FILTER_REQUESTED,
        limit: any(named: 'limit'),
      ),
    ).thenAnswer(
      (_) async => const ParticipantsPage(participants: [], nextPageToken: ''),
    );
    when(() => plansRepo.getBeacon(planId)).thenAnswer(
      (_) async => plans.BeaconView(
        beacon: plans.Beacon(title: 'Sunday morning cricket'),
      ),
    );
    stubList(
      snapshotOfNotifs([
        notif(
          'r',
          type: NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST,
          beaconId: planId,
        ),
        notif('a', type: NotificationType.NOTIFICATION_TYPE_REPLY, postId: '1'),
        notif(
          'l',
          type: NotificationType.NOTIFICATION_TYPE_LIKE,
          postId: '1',
          actorCount: 4,
        ),
        notif(
          'm',
          type: NotificationType.NOTIFICATION_TYPE_MENTION,
          postId: '2',
        ),
      ]),
    );

    await open(
      tester,
      features: const {'notifications', 'beacons', 'posts'},
      postsRepo: postsRepo,
      plansRepo: plansRepo,
    );

    expect(
      find.text('Alice asked to join Sunday morning cricket'),
      findsOneWidget,
    );
    expect(find.text('Alice and 3 others liked your post'), findsOneWidget);
    expect(find.text('Thanks for stopping by.'), findsNWidgets(2));
    expect(find.text('Alice mentioned you'), findsOneWidget);
    await tester.tap(find.text('Mentions'));
    await tester.pumpAndSettle();
    expect(find.text('Thanks for stopping by.'), findsOneWidget);
    expect(find.text('Alice mentioned you'), findsOneWidget);
    verify(() => postsRepo.getPost('1')).called(1);
    verify(() => postsRepo.getPost('2')).called(1);
    verify(() => plansRepo.getBeacon(planId)).called(1);
  });

  testWidgets('opening marks seen and clears the badge', (tester) async {
    badge.seed(4);
    stubList(snapshotOfNotifs([notif('a', minutesAgo: 1)]));

    await open(tester);

    verify(() => repo.markSeen(any())).called(1);
    expect(badge.state, 0);
  });

  testWidgets('a follow opens the actor profile, others open the post', (
    tester,
  ) async {
    stubList(
      snapshotOfNotifs([
        notif('f', minutesAgo: 1, actorId: 'u2'),
        notif(
          'r',
          minutesAgo: 2,
          type: NotificationType.NOTIFICATION_TYPE_REPLY,
          postId: '55',
        ),
      ], seenAt: kNotifBase),
    );
    await open(tester);

    await tester.tap(find.textContaining('Alice').first);
    await tester.pumpAndSettle();
    expect(visited, ['/u/u2']);

    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('replied').first);
    await tester.pumpAndSettle();
    expect(visited, ['/u/u2', '/post/55']);
  });

  testWidgets('follow_request opens the requests screen, follow_accepted the '
      'actor profile (W3-34)', (tester) async {
    stubList(
      snapshotOfNotifs([
        notif(
          'q',
          minutesAgo: 1,
          type: NotificationType.NOTIFICATION_TYPE_FOLLOW_REQUEST,
          actorId: 'u3',
          handle: 'bob',
          displayName: 'Bob',
        ),
        notif(
          'a',
          minutesAgo: 2,
          type: NotificationType.NOTIFICATION_TYPE_FOLLOW_ACCEPTED,
          actorId: 'u4',
          handle: 'cy',
          displayName: 'Cy',
        ),
      ], seenAt: kNotifBase),
    );
    final semantics = tester.ensureSemantics();
    await open(tester);

    expect(find.text('Bob wants to follow you'), findsOneWidget);
    expect(find.text('Cy accepted your follow request'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Bob wants to follow you, .* ago')),
      findsOneWidget,
    );

    await tester.tap(find.textContaining('wants to follow'));
    await tester.pumpAndSettle();
    expect(visited, ['/follow-requests']);

    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('accepted your'));
    await tester.pumpAndSettle();
    expect(visited, ['/follow-requests', '/u/u4']);
    semantics.dispose();
  });

  testWidgets('error with nothing cached shows a friendly retry', (
    tester,
  ) async {
    when(() => repo.cached()).thenAnswer((_) async => snapshotOfNotifs([]));
    when(() => repo.refresh()).thenThrow(const NetworkException('offline'));

    await open(tester);

    expect(find.textContaining('No connection'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('refresh failure over cached rows keeps them under a notice', (
    tester,
  ) async {
    when(() => repo.cached()).thenAnswer(
      (_) async => snapshotOfNotifs([notif('a')], seenAt: kNotifBase),
    );
    when(() => repo.refresh())
        .thenThrow(const RateLimitedException('x', limitName: 'search_daily'));

    await open(tester);

    expect(find.textContaining('Alice'), findsOneWidget);
    expect(find.textContaining("today's refresh limit"), findsOneWidget);
  });

  testWidgets('pagination footer: inline retry after a failed page', (
    tester,
  ) async {
    // Enough rows that the list scrolls and the prefetch fires.
    final rows = [for (var i = 0; i < 20; i++) notif('n$i', minutesAgo: i + 1)];
    stubList(snapshotOfNotifs(rows, older: 'p1', seenAt: kNotifBase));
    when(() => repo.loadOlder()).thenThrow(const NetworkException('offline'));
    await open(tester);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
    await tester.pumpAndSettle();

    expect(find.text("Couldn't load more. Retry"), findsOneWidget);
  });

  testWidgets('push prompt only where supported and not yet asked', (
    tester,
  ) async {
    messaging.supported = false;
    stubList(snapshotOfNotifs([], since: 's'));
    await open(tester);
    expect(find.text('Turn on'), findsNothing);
  });

  testWidgets('opt-in card asks the OS only on the tap', (tester) async {
    final supported = FakePushMessaging();
    final p = PushCubit(messaging: supported, repository: repo);
    addTearDown(p.close);
    push = p;
    when(() => repo.deviceId(any())).thenAnswer((_) async => 'd');
    when(
      () => repo.registerDevice(
        idempotencyKey: any(named: 'idempotencyKey'),
        deviceId: any(named: 'deviceId'),
        fcmToken: any(named: 'fcmToken'),
        platform: any(named: 'platform'),
      ),
    ).thenAnswer((_) async {});
    stubList(snapshotOfNotifs([], since: 's'));
    await p.start();

    await open(tester);

    expect(find.text('Turn on notifications'), findsOneWidget);
    expect(find.text('Turn on'), findsOneWidget);
    expect(supported.permissionRequests, 0);

    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();

    expect(supported.permissionRequests, 1);
    expect(find.text('Turn on'), findsNothing);
    expect(find.text('Turn on notifications'), findsNothing);
  });

  group('push opt-in card (W2-12)', () {
    setUp(() async {
      when(() => repo.deviceId(any())).thenAnswer((_) async => 'd');
      when(
        () => repo.registerDevice(
          idempotencyKey: any(named: 'idempotencyKey'),
          deviceId: any(named: 'deviceId'),
          fcmToken: any(named: 'fcmToken'),
          platform: any(named: 'platform'),
        ),
      ).thenAnswer((_) async {});
      stubList(snapshotOfNotifs([notif('a', minutesAgo: 1)], since: 's'));
      await push.close();
      messaging = FakePushMessaging();
      push = PushCubit(messaging: messaging, repository: repo);
      await push.start();
    });

    testWidgets('sits at the top, above the rows, below the tabs', (
      tester,
    ) async {
      await open(tester);

      final card = tester.getTopLeft(find.text('Turn on notifications')).dy;
      expect(card, greaterThan(tester.getBottomLeft(find.text('Mentions')).dy));
      expect(
        card,
        lessThan(tester.getTopLeft(find.byType(NotificationRow).first).dy),
      );
    });

    testWidgets('Not now removes it and stays removed for 30 days', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();

      expect(find.text('Turn on notifications'), findsNothing);
      expect(optInStore.records.keys, ['uid-a']);

      await open(tester);
      expect(find.text('Turn on notifications'), findsNothing);
    });

    testWidgets('a denial leaves the one-line settings hint', (tester) async {
      messaging.nextPermissionAnswer = PushPermission.denied;
      await open(tester);
      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();

      expect(find.text('Turn on notifications'), findsNothing);
      expect(
        find.text('Notifications are off in your device settings'),
        findsOneWidget,
      );
    });

    testWidgets('the notifications flag off: not even the screen builds it', (
      tester,
    ) async {
      await open(tester, features: const {});

      expect(find.text('Turn on notifications'), findsNothing);
    });

    for (final entry in {
      'dark': appDarkTheme,
      'light': appLightTheme,
    }.entries) {
      for (final width in const [360.0, 600.0, 1200.0]) {
        for (final scale in const [1.0, 1.3, 2.0]) {
          testWidgets(
            'responsive ${entry.key} ${width.toInt()}dp x$scale: one card '
            'above the rows, no overflow, inside the column',
            (tester) async {
              await open(
                tester,
                theme: entry.value,
                size: Size(width, 1200),
                textScale: scale,
              );

              expect(tester.takeException(), isNull);
              expect(find.text('Turn on notifications'), findsOneWidget);
              expect(
                tester.getSize(find.byType(AppSurface).first).width,
                lessThanOrEqualTo(AppBreakpoints.mobile),
              );
            },
          );
        }
      }
    }

    for (final dark in [false, true]) {
      testWidgets(
        '320dp, 2.0 text, ${dark ? 'dark' : 'light'}: card and rows without overflow',
        (tester) async {
          await open(
            tester,
            theme: dark ? appDarkTheme : appLightTheme,
            size: const Size(320, 640),
            textScale: 2,
          );

          expect(tester.takeException(), isNull);
          expect(find.text('Turn on notifications'), findsOneWidget);
        },
      );
    }
  });

  testWidgets('narrow width, 2x text and dark theme: no overflow', (
    tester,
  ) async {
    stubList(
      snapshotOfNotifs([
        notif(
          'a',
          minutesAgo: 1,
          displayName: 'A very long display name that must wrap or ellipsize',
          type: NotificationType.NOTIFICATION_TYPE_LIKE,
          actorCount: 12,
          postId: '1',
        ),
      ], seenAt: kNotifBase.subtract(const Duration(hours: 1))),
    );

    await open(
      tester,
      size: const Size(320, 640),
      textScale: 2,
      theme: appDarkTheme,
    );

    expect(tester.takeException(), isNull);
    expect(find.textContaining('and 11 others'), findsOneWidget);
  });

  testWidgets('rows have 48dp+ tap targets', (tester) async {
    stubList(snapshotOfNotifs([notif('a')], seenAt: kNotifBase));
    await open(tester);

    final rowTap = find.descendant(
      of: find.byType(NotificationRow),
      matching: find.byType(InkWell),
    );
    final size = tester.getSize(rowTap);
    expect(size.height, greaterThanOrEqualTo(AppSpacing.minTapTarget));
  });

  testWidgets('beacon rows read their verbs and open the plan', (tester) async {
    const id = '1234567890123456789';
    stubList(
      snapshotOfNotifs([
        notif(
          'r',
          minutesAgo: 1,
          type: NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST,
          beaconId: id,
        ),
        notif(
          'a',
          minutesAgo: 2,
          type: NotificationType.NOTIFICATION_TYPE_BEACON_ACCEPTED,
          actorId: 'u4',
          handle: 'cy',
          displayName: 'Cy',
          beaconId: id,
        ),
        notif(
          'c',
          minutesAgo: 3,
          type: NotificationType.NOTIFICATION_TYPE_BEACON_CANCELLED,
          actorId: 'u5',
          handle: 'di',
          displayName: 'Di',
          beaconId: id,
        ),
      ], seenAt: kNotifBase),
    );
    await open(tester);

    expect(find.text('Alice asked to join your plan'), findsOneWidget);
    expect(find.text('Cy accepted you into their plan'), findsOneWidget);
    expect(find.text('Di cancelled a plan you joined'), findsOneWidget);

    await tester.tap(find.textContaining('asked to join'));
    await tester.pumpAndSettle();
    expect(visited, ['/plans/$id']);
  });

  group('a request to join, answered in its row', () {
    late FakeBeaconsServer server;

    setUp(() {
      server = FakeBeaconsServer()
        ..mine.add(
          beaconView(
            startAt: DateTime.now().add(const Duration(days: 2)),
            title: 'Quiet study hour',
            canManage: true,
          ),
        )
        ..requests[kBeaconIdA] = [
          participant(userId: 'u2', handle: 'alice', note: 'In a corner.'),
        ];
      stubList(
        snapshotOfNotifs([
          notif(
            'r',
            minutesAgo: 1,
            type: NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST,
            beaconId: kBeaconIdA,
          ),
        ]),
      );
    });

    Future<void> openRequest(WidgetTester tester) => open(
      tester,
      features: const {'notifications', 'beacons'},
      plansRepo: server,
    );

    testWidgets('the note, and Accept in place', (tester) async {
      final semantics = tester.ensureSemantics();
      await openRequest(tester);
      expect(find.text('\u201CIn a corner.\u201D'), findsOneWidget);
      expect(find.bySemanticsLabel("Accept @alice's request"), findsOneWidget);
      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();
      expect(server.calls.last, 'respond:accept');
      expect(find.text('Accepted'), findsOneWidget);
      expect(find.text('Accept'), findsNothing);
      expect(find.text('Decline'), findsNothing);
      // The row itself did not open.
      expect(visited, isEmpty);
      semantics.dispose();
    });

    testWidgets('Decline asks first', (tester) async {
      await openRequest(tester);
      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      expect(find.text("Decline @alice's request?"), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(server.calls, isNot(contains('respond:decline')));

      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Decline').last);
      await tester.pumpAndSettle();
      expect(server.calls.last, 'respond:decline');
      expect(find.text('Declined'), findsOneWidget);
    });

    testWidgets('a full plan says so and keeps the buttons', (tester) async {
      server.mine.first.beacon.openSpots = 0;
      await openRequest(tester);
      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();
      expect(find.text('This plan is full.'), findsOneWidget);
      expect(find.text('Accept'), findsOneWidget);
    });

    testWidgets('answered before: no buttons, the row stays', (tester) async {
      server.requests[kBeaconIdA] = [];
      await openRequest(tester);
      expect(find.text('Accept'), findsNothing);
      expect(find.text('Alice asked to join Quiet study hour'), findsOneWidget);
    });

    testWidgets('a plan that is over has nothing to answer', (tester) async {
      server.mine.first.beacon.status =
          plans.BeaconStatus.BEACON_STATUS_CANCELLED;
      await openRequest(tester);
      expect(find.text('Accept'), findsNothing);
    });

    testWidgets('when the requests cannot be read: the way to them', (
      tester,
    ) async {
      // The cached page and the refresh both ask.
      server.refusals.addAll(List.filled(4, const NetworkException('offline')));
      await openRequest(tester);
      expect(find.text('Review request'), findsOneWidget);
    });

    testWidgets('double text on a narrow phone', (tester) async {
      await open(
        tester,
        features: const {'notifications', 'beacons'},
        plansRepo: server,
        size: const Size(320, 800),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Accept'), findsOneWidget);
    });
  });

  testWidgets('requests to follow share one row, which replaces the entry on '
      'top', (tester) async {
    stubList(
      snapshotOfNotifs([
        for (final (i, name) in ['Leela', 'Arjun', 'Nikhil'].indexed)
          notif(
            'q$i',
            type: NotificationType.NOTIFICATION_TYPE_FOLLOW_REQUEST,
            actorId: 'r$i',
            handle: 'r$i',
            displayName: name,
          ),
      ]),
    );
    await open(tester);
    expect(find.text('Leela and 2 others want to follow you'), findsOneWidget);
    expect(find.byType(NotificationRow), findsOneWidget);
    expect(find.byType(FollowRequestsRow), findsNothing);
  });

  group('Plans tab (F15)', () {
    List<pb.Notification> mixed() => [
      notif('f', minutesAgo: 1),
      notif(
        'm',
        minutesAgo: 2,
        type: NotificationType.NOTIFICATION_TYPE_MENTION,
        postId: '7',
        displayName: 'Mia',
        actorId: 'u5',
      ),
      for (final (i, type) in [
        NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST,
        NotificationType.NOTIFICATION_TYPE_BEACON_ACCEPTED,
        NotificationType.NOTIFICATION_TYPE_BEACON_CANCELLED,
        NotificationType.NOTIFICATION_TYPE_BEACON_UPDATED,
      ].indexed)
        notif(
          'b$i',
          minutesAgo: 3 + i,
          type: type,
          displayName: 'Plan$i',
          actorId: 'p$i',
          beaconId: '123456789012345678$i',
        ),
    ];

    testWidgets(
      'beacons on: All, Plans, Mentions (one order on every band), equal '
      'width; Plans filters the loaded rows with no extra RPC',
      (tester) async {
        stubList(snapshotOfNotifs(mixed(), seenAt: kNotifBase));
        await open(tester, features: const {'notifications', 'beacons'});

        final bar = tester.getRect(find.byType(AppTabBar));
        for (final (i, label) in ['All', 'Plans', 'Mentions'].indexed) {
          expect(
            tester.getCenter(find.text(label)).dx,
            closeTo(bar.left + 12 + (bar.width - 24) * (2 * i + 1) / 6, 1),
            reason: label,
          );
        }
        clearInteractions(repo);

        await tester.tap(find.text('Plans'));
        await tester.pumpAndSettle();
        expect(find.text('Plan0 asked to join your plan'), findsOneWidget);
        expect(find.text('Plan1 accepted you into their plan'), findsOneWidget);
        expect(find.text('Plan2 cancelled a plan you joined'), findsOneWidget);
        expect(find.text('Plan3 changed a plan you joined'), findsOneWidget);
        expect(find.text('Alice followed you'), findsNothing);
        expect(find.text('Mia mentioned you'), findsNothing);
        verifyNoMoreInteractions(repo);

        // A plan update opens the plan, as the other plan types do.
        await tester.tap(find.text('Plan3 changed a plan you joined'));
        await tester.pumpAndSettle();
        expect(visited, ['/plans/1234567890123456783']);
      },
    );

    testWidgets('beacons off: no Plans tab (All, Mentions only)', (
      tester,
    ) async {
      stubList(snapshotOfNotifs(mixed(), seenAt: kNotifBase));
      await open(tester);

      expect(find.text('Plans'), findsNothing);
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Mentions'), findsOneWidget);
    });

    testWidgets('Plans with none loaded: its own empty state, and a way to '
        'look further back', (tester) async {
      stubList(snapshotOfNotifs([notif('f')], older: 'p1', seenAt: kNotifBase));
      await open(tester, features: const {'notifications', 'beacons'});

      await tester.tap(find.text('Plans'));
      await tester.pumpAndSettle();

      expect(find.text('No plan updates yet'), findsOneWidget);
      expect(find.text('Look through older notifications'), findsOneWidget);
      expect(find.text('No mentions yet'), findsNothing);
    });

    for (final width in const [320.0, 360.0, 599.0]) {
      testWidgets('${width.toInt()}dp x2.0: three tabs, no overflow', (
        tester,
      ) async {
        stubList(snapshotOfNotifs(mixed(), seenAt: kNotifBase));
        await open(
          tester,
          features: const {'notifications', 'beacons'},
          size: Size(width, 900),
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
        final plans = find.text('Plans');
        await tester.ensureVisible(plans);
        await tester.pumpAndSettle();
        await tester.tap(plans.hitTestable());
        await tester.pumpAndSettle();
        final bar = tester.widget<AppTabBar>(find.byType(AppTabBar));
        expect(
          bar.selectedIndex,
          bar.tabs.indexWhere((tab) => tab.label == 'Plans'),
        );
        expect(tester.takeException(), isNull);
        expect(find.textContaining('asked to join'), findsOneWidget);
      });
    }
  });

  group('Follow back (F14)', () {
    const features = {'notifications', 'graph'};

    graph.Relationship rel(String id, graph.FollowState state) =>
        graph.Relationship(userId: id, followState: state);

    List<pb.Notification> page() => [
      notif('f1', minutesAgo: 1, actorId: 'u2'),
      notif(
        'f2',
        minutesAgo: 2,
        actorId: 'u3',
        handle: 'bob',
        displayName: 'Bob',
      ),
      // Collapsed: no single account to follow back.
      notif(
        'f3',
        minutesAgo: 3,
        actorId: 'u4',
        handle: 'cy',
        displayName: 'Cy',
        actorCount: 3,
      ),
      notif(
        'l',
        minutesAgo: 4,
        type: NotificationType.NOTIFICATION_TYPE_LIKE,
        postId: '9',
        actorId: 'u5',
        displayName: 'Lou',
      ),
    ];

    void stubRelationships({Map<String, graph.FollowState> states = const {}}) {
      when(() => graphRepo.relationshipsFor(any())).thenAnswer((call) async {
        final ids = call.positionalArguments.first as List<String>;
        return {
          for (final id in ids)
            id: rel(id, states[id] ?? graph.FollowState.FOLLOW_STATE_NONE),
        };
      });
    }

    testWidgets('one batched GetRelationships for the page; Follow back on '
        'single-actor follow rows only', (tester) async {
      stubRelationships(
        states: {'u3': graph.FollowState.FOLLOW_STATE_FOLLOWING},
      );
      stubList(snapshotOfNotifs(page(), seenAt: kNotifBase));
      final semantics = tester.ensureSemantics();
      await open(tester, features: features);

      expect(verify(() => graphRepo.relationshipsFor(captureAny())).captured, [
        ['u2', 'u3'],
      ]);
      // Alice: Follow back; Bob (already followed): Following; Cy (collapsed)
      // and Lou (a like): nothing.
      expect(find.text('Follow back'), findsOneWidget);
      expect(find.text('Following'), findsOneWidget);
      expect(find.byType(FollowButton), findsNWidgets(2));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('notification-f3')),
          matching: find.byType(FollowButton),
        ),
        findsNothing,
      );
      // Its own node, not swallowed by the row's sentence.
      expect(find.bySemanticsLabel('Follow back'), findsWidgets);
      semantics.dispose();
    });

    testWidgets('graph off: no control and no GetRelationships', (
      tester,
    ) async {
      stubRelationships();
      stubList(snapshotOfNotifs(page(), seenAt: kNotifBase));
      await open(tester);

      expect(find.byType(FollowButton), findsNothing);
      verifyNever(() => graphRepo.relationshipsFor(any()));
    });

    testWidgets('an older page costs one more call, for its new actors only', (
      tester,
    ) async {
      stubRelationships();
      final rows = [
        for (var i = 0; i < 20; i++)
          notif('n$i', minutesAgo: i + 1, actorId: 'a${i % 2}'),
      ];
      stubList(snapshotOfNotifs(rows, older: 'p1', seenAt: kNotifBase));
      when(() => repo.loadOlder()).thenAnswer(
        (_) async => snapshotOfNotifs([
          ...rows,
          notif('o1', minutesAgo: 60, actorId: 'a0'),
          notif('o2', minutesAgo: 61, actorId: 'z9'),
        ], seenAt: kNotifBase),
      );
      await open(tester, features: features);
      expect(verify(() => graphRepo.relationshipsFor(captureAny())).captured, [
        ['a0', 'a1'],
      ]);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -6000));
      await tester.pumpAndSettle();

      verify(() => repo.loadOlder()).called(1);
      expect(verify(() => graphRepo.relationshipsFor(captureAny())).captured, [
        ['z9'],
      ]);
    });

    testWidgets('Follow back updates the row optimistically to Following', (
      tester,
    ) async {
      stubRelationships();
      final answer = Completer<graph.Relationship>();
      when(
        () => graphRepo.follow(
          userId: any(named: 'userId'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer((_) => answer.future);
      stubList(
        snapshotOfNotifs([notif('f1', actorId: 'u2')], seenAt: kNotifBase),
      );
      await open(tester, features: features);

      await tester.tap(find.text('Follow back'));
      await tester.pump();
      verify(
        () => graphRepo.follow(
          userId: 'u2',
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).called(1);
      // Optimistic: no longer offered while the call is out.
      expect(find.text('Follow back'), findsNothing);
      answer.complete(rel('u2', graph.FollowState.FOLLOW_STATE_FOLLOWING));
      await tester.pumpAndSettle();
      expect(find.text('Following'), findsOneWidget);
      // Never a second GetRelationships for the row.
      verify(() => graphRepo.relationshipsFor(any())).called(1);
    });

    testWidgets('a refused follow rolls back with a message', (tester) async {
      stubRelationships();
      when(
        () => graphRepo.follow(
          userId: any(named: 'userId'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenThrow(const NetworkException('offline'));
      stubList(
        snapshotOfNotifs([notif('f1', actorId: 'u2')], seenAt: kNotifBase),
      );
      await open(tester, features: features);

      await tester.tap(find.text('Follow back'));
      await tester.pumpAndSettle();
      expect(find.text('Follow back'), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('a failed GetRelationships draws no control and no banner', (
      tester,
    ) async {
      when(() => graphRepo.relationshipsFor(any()))
          .thenThrow(const NetworkException('offline'));
      stubList(snapshotOfNotifs(page(), seenAt: kNotifBase));
      await open(tester, features: features);

      expect(find.byType(FollowButton), findsNothing);
      expect(find.byKey(const ValueKey('follow-back-pending')), findsNothing);
      expect(find.byType(AppNoticeBanner), findsNothing);
      expect(find.text('Alice followed you'), findsOneWidget);
    });

    testWidgets('while the answer is out the row keeps the 48 dp line', (
      tester,
    ) async {
      final answer = Completer<Map<String, graph.Relationship>>();
      when(() => graphRepo.relationshipsFor(any()))
          .thenAnswer((_) => answer.future);
      stubList(
        snapshotOfNotifs([notif('f1', actorId: 'u2')], seenAt: kNotifBase),
      );
      await open(tester, features: features);

      final pending = find.byKey(const ValueKey('follow-back-pending'));
      expect(pending, findsOneWidget);
      expect(tester.getSize(pending).height, AppSpacing.minTapTarget);
      // UX review R8-4: not a blank line, a pill skeleton in it.
      final pill = find.descendant(
        of: pending,
        matching: find.byType(AppSkeletonBlock),
      );
      expect(pill, findsOneWidget);
      expect(tester.getSize(pill), const Size(77, 32));
      expect(
        find.descendant(of: pending, matching: find.byType(AppSkeletonScope)),
        findsOneWidget,
      );
      final row = find.byKey(const ValueKey('notification-f1'));
      final rowHeight = tester.getSize(row).height;

      answer.complete({'u2': rel('u2', graph.FollowState.FOLLOW_STATE_NONE)});
      await tester.pumpAndSettle();
      expect(find.text('Follow back'), findsOneWidget);
      expect(tester.getSize(row).height, rowHeight);
    });

    testWidgets('a blocked actor is not offered a follow', (tester) async {
      when(() => graphRepo.relationshipsFor(any())).thenAnswer(
        (_) async => {'u2': graph.Relationship(userId: 'u2', blocking: true)},
      );
      stubList(
        snapshotOfNotifs([notif('f1', actorId: 'u2')], seenAt: kNotifBase),
      );
      await open(tester, features: features);

      expect(find.byType(FollowButton), findsNothing);
      expect(find.text('Unblock'), findsNothing);
    });

    for (final (width, dir) in [
      (320.0, TextDirection.ltr),
      (360.0, TextDirection.ltr),
      (360.0, TextDirection.rtl),
      (600.0, TextDirection.ltr),
      (1200.0, TextDirection.rtl),
    ]) {
      testWidgets('${width.toInt()}dp x2.0 ${dir.name}: Follow back fits, '
          '48 dp, never ellipsized', (tester) async {
        stubRelationships();
        stubList(
          snapshotOfNotifs([
            notif(
              'f1',
              actorId: 'u2',
              displayName: 'A rather long display name that wraps',
            ),
          ], seenAt: kNotifBase),
        );
        await open(
          tester,
          features: features,
          size: Size(width, 1000),
          textScale: 2,
          textDirection: dir,
        );

        expect(tester.takeException(), isNull);
        final button = find.byType(FollowButton);
        expect(button, findsOneWidget);
        expect(
          tester.getSize(button).height,
          greaterThanOrEqualTo(AppSpacing.minTapTarget),
        );
        final label = tester.renderObject<RenderParagraph>(
          find.descendant(of: button, matching: find.byType(RichText)),
        );
        expect(label.didExceedMaxLines, isFalse);
        final tile = tester.getRect(
          find.descendant(
            of: find.byKey(const ValueKey('notification-f1')),
            matching: find.byType(AppAvatar),
          ),
        );
        final rect = tester.getRect(button);
        if (dir == TextDirection.rtl) {
          expect(rect.right, lessThanOrEqualTo(tile.left));
        } else {
          expect(rect.left, greaterThanOrEqualTo(tile.right));
        }
      });
    }
  });

  group('UX review fixes', () {
    // R8-1: the three tabs never ellipsize; when the scaled labels do not
    // fit their equal share the bar sizes them and scrolls.
    for (final width in const [320.0, 360.0]) {
      for (final scale in const [1.3, 2.0]) {
        testWidgets('${width.toInt()}dp x$scale: no tab label ellipsizes', (
          tester,
        ) async {
          stubList(snapshotOfNotifs([notif('a')], seenAt: kNotifBase));
          await open(
            tester,
            features: const {'notifications', 'beacons'},
            size: Size(width, 900),
            textScale: scale,
          );

          for (final label in ['All', 'Plans', 'Mentions']) {
            final finder = find.descendant(
              of: find.byType(AppTabBar),
              matching: find.text(label),
            );
            await tester.ensureVisible(finder);
            await tester.pumpAndSettle();
            final paragraph = tester.renderObject<RenderParagraph>(finder);
            expect(paragraph.didExceedMaxLines, isFalse, reason: label);
          }
          expect(tester.takeException(), isNull);
        });
      }
    }

    // UI batch 2: one tab order on every band, so rotating a tablet or
    // resizing a window never reorders the tabs.
    for (final size in const [
      Size(360, 800),
      Size(390, 844),
      Size(768, 1024),
      Size(1024, 768),
      Size(1440, 900),
    ]) {
      testWidgets('${size.width.toInt()}x${size.height.toInt()}: '
          'All, Plans, Mentions', (tester) async {
        stubList(snapshotOfNotifs([notif('a')], seenAt: kNotifBase));
        await open(
          tester,
          features: const {'notifications', 'beacons'},
          size: size,
        );
        double x(String label) => tester
            .getCenter(
              find.descendant(
                of: find.byType(AppTabBar),
                matching: find.text(label),
              ),
            )
            .dx;
        expect(x('All'), lessThan(x('Plans')));
        expect(x('Plans'), lessThan(x('Mentions')));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('where the labels fit, the tabs keep their equal shares', (
      tester,
    ) async {
      stubList(snapshotOfNotifs([notif('a')], seenAt: kNotifBase));
      await open(
        tester,
        features: const {'notifications', 'beacons'},
        size: const Size(600, 900),
        textScale: 1.3,
      );
      final bar = tester.getRect(find.byType(AppTabBar));
      final innerWidth =
          bar.width - 24; // AppTabTokens.rowPadding: 12 each side
      // One tab order on every band: All, Plans, Mentions.
      expect(
        tester.getCenter(find.text('Plans')).dx,
        closeTo(bar.left + 12 + innerWidth * 3 / 6, 1),
      );
      expect(
        tester.getCenter(find.text('Mentions')).dx,
        closeTo(bar.left + 12 + innerWidth * 5 / 6, 1),
      );
    });

    // R8-2: a failed batch is asked again by the next page only, never by a
    // rebuild.
    testWidgets('one failed GetRelationships and several rebuilds: one call', (
      tester,
    ) async {
      when(() => graphRepo.relationshipsFor(any()))
          .thenThrow(const NetworkException('offline'));
      // One page only: the cache is fresh, so no refresh lands after it.
      when(() => repo.sinceRefresh).thenReturn(const Duration(seconds: 1));
      stubList(
        snapshotOfNotifs([notif('f1', actorId: 'u2')], seenAt: kNotifBase),
      );
      await open(tester, features: const {'notifications', 'graph'});

      for (final label in ['Mentions', 'All', 'Mentions', 'All']) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }
      verify(() => graphRepo.relationshipsFor(any())).called(1);
    });
  });

  // The header floats back on a short pull down, which is how the tab bar is
  // reached from the middle of the list.
  for (final width in [400.0, 1000.0]) {
    testWidgets('a tab keeps its scroll when it is switched with the header '
        'showing (${width.toInt()} dp)', (tester) async {
      stubList(
        snapshotOfNotifs([
          for (var i = 0; i < 60; i++)
            notif('n$i', minutesAgo: i, actorId: 'u$i'),
        ], seenAt: kNotifBase),
      );
      await open(tester, size: Size(width, 800));
      final list = find
          .descendant(
            of: find.byKey(const PageStorageKey('notifications-all')),
            matching: find.byType(Scrollable),
          )
          .first;
      double pixels() => tester.state<ScrollableState>(list).position.pixels;

      await tester.drag(list, const Offset(0, -900));
      await tester.pumpAndSettle();
      final offset = pixels();
      expect(offset, greaterThan(300));
      await tester.drag(list, const Offset(0, 60));
      await tester.pumpAndSettle();
      expect(pixels(), offset);

      await tester.tap(find.text('Mentions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();

      expect(pixels(), offset);
    });
  }
}
