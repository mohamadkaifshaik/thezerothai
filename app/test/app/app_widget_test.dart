import 'dart:async';

import '../support/fakes/fake_network_type_service.dart';

import 'package:dzeroth/features/profile/presentation/bloc/user_summary_cubit.dart';
import 'package:dzeroth/features/premium/domain/subscription_repository.dart';
import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:dzeroth/features/premium/presentation/bloc/subscription_cubit.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart'
    as identity_pb;

import 'package:bloc_test/bloc_test.dart';
import 'package:drift/native.dart';
import 'package:dzeroth/features/settings/data/own_privacy_store.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/app/app_widget.dart';
import 'package:dzeroth/app/session_wiring.dart'
    show SessionCacheAccess, kTickCacheSettle, wireAuthSession;
import 'package:dzeroth/core/feature_flags/public_ids_feature_flag.dart';
import 'package:dzeroth/core/session/public_id_transition.dart';
import 'package:dzeroth/core/network/service_paused_cubit.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/widgets/layout/app_focus_reveal.dart';
import 'package:dzeroth/core/widgets/states/service_paused_view.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/features/account/data/account_repository.dart';
import 'package:dzeroth/features/auth/data/auth_repository.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/beacons/presentation/bloc/plans_session.dart';
import 'package:dzeroth/features/engagement/data/bookmarks_repository.dart';
import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/data/likes_repository.dart';
import 'package:dzeroth/features/engagement/data/poll_repository.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/poll_cubit.dart';
import 'package:dzeroth/core/feature_flags/service_feature_gate.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/gen/dzeroth/engagement/v1/engagement.pb.dart' as eng;
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/lists/data/home_tabs_repository.dart';
import 'package:dzeroth/features/lists/data/lists_repository.dart';
import 'package:dzeroth/gen/dzeroth/lists/v1/lists.pb.dart' as lists_pb;
import 'package:dzeroth/features/moderation/data/moderation_repository.dart';
import 'package:dzeroth/features/messages/data/messaging_repository.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_gate.dart';
import 'package:dzeroth/features/messages/data/messaging_store.dart';
import 'package:dzeroth/features/messages/presentation/bloc/conversations_session.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/data/push_messaging.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_opt_in_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/unread_badge_cubit.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/features/posts/domain/posts_feature_flag.dart';
import 'package:dzeroth/features/timeline/data/timeline_repository.dart';
import 'package:dzeroth/shared/media/media_link.dart';
import 'package:dzeroth/shared/widgets/post/card/post_card_link_preview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../support/fixtures/beacons_fixtures.dart';
import '../support/fakes/fake_beacons_server.dart';
import '../support/fakes/fake_push_messaging.dart';
import '../support/fakes/fake_transport.dart';
import '../support/fixtures/poll_fixtures.dart';
import '../support/fixtures/media_fixtures.dart' show MockMediaRepository;
import '../support/fixtures/notifications_fixtures.dart';
import '../support/fakes/fake_explore_feed_repository.dart';
import '../support/fakes/fake_search_repository.dart';
import '../support/fixtures/posts_fixtures.dart';
import '../support/fixtures/suggestions_fixtures.dart';

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class MockIdentityRepository extends Mock implements IdentityRepository {}

class MockGraphRepository extends Mock implements GraphRepository {}

class MockAccountRepository extends Mock implements AccountRepository {}

class MockAuthRepository extends Mock implements AuthRepository {}

class MockSubscriptionRepository extends Mock
    implements SubscriptionRepository {}

class MockPostsRepository extends Mock implements PostsRepository {}

class MockClaimDatabase extends Mock implements AppDatabase {}

class MockTimelineRepository extends Mock implements TimelineRepository {}

class MockMessagingRepository extends Mock implements MessagingRepository {
  MockMessagingRepository() {
    // The router listens to the gate; app_widget runs the probe.
    when(() => gate)
        .thenReturn(MessagingFeatureGate(isMessagingEnabled: () => false));
    when(probeAccess).thenAnswer((_) async {});
  }
}

class MockNotificationsRepository extends Mock
    implements NotificationsRepository {}

class MockModerationRepository extends Mock implements ModerationRepository {}

class MockEngagementRepository extends Mock implements EngagementRepository {}

class MockLikesRepository extends Mock implements LikesRepository {}

class MockBookmarksRepository extends Mock implements BookmarksRepository {
  /// `BookmarksCubit` listens to the repository's events when it is built.
  void stubEvents() {
    when(() => events).thenAnswer((_) => const Stream<BookmarkEvent>.empty());
  }
}

void main() {
  late MockAuthBloc authBloc;
  late MockOnboardingBloc onboardingBloc;
  late MockNotificationsRepository notifications;
  late FakePushMessaging messaging;
  late PushCubit push;
  late UnreadBadgeCubit badge;
  late AppDatabase database;
  late FakeSuggestionsRepository suggestions;
  late StreamController<OnboardingState> onboardingStates;
  late StreamController<AuthState> authStates;

  const user = AppUser(
    uid: 'uid-1',
    email: 'a@example.com',
    emailVerified: true,
    isPasswordProvider: true,
  );

  OnboardingState ready({Set<String> flags = const {}, int unread = 0}) =>
      OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: flags,
        unreadNotificationCount: unread,
      );

  setUpAll(() {
    registerFallbackValue(const OnboardingRefreshRequested());
    registerFallbackValue(const OnboardingState());
  });

  setUp(() {
    authBloc = MockAuthBloc();
    onboardingBloc = MockOnboardingBloc();
    when(() => onboardingBloc.currentUid).thenReturn(user.uid);
    when(() => onboardingBloc.uidOf(any())).thenReturn(user.uid);
    notifications = MockNotificationsRepository();
    messaging = FakePushMessaging(
      currentPermission: PushPermission.notDetermined,
    );
    badge = UnreadBadgeCubit();
    database = AppDatabase.forTesting(NativeDatabase.memory());
    suggestions = FakeSuggestionsRepository(const []);
    onboardingStates = StreamController<OnboardingState>.broadcast();
    authStates = StreamController<AuthState>.broadcast();
    when(() => notifications.enabled).thenReturn(true);
    push = PushCubit(messaging: messaging, repository: notifications);
  });

  tearDown(() async {
    await push.close();
    await badge.close();
    await database.close();
    await onboardingStates.close();
    await authStates.close();
  });

  Future<void> pump(
    WidgetTester tester, {
    required OnboardingState onboarding,
    AuthState auth = const AuthState(status: AuthStatus.unauthenticated),
    ServicePausedCubit? servicePaused,
    SessionCacheAccess? cacheAccess,
    VoidCallback? onUsableRoute,
    PollRepository? pollRepository,
    ListsRepository? listsRepository,
    HomeTabsRepository? homeTabsRepository,
    PostsRepository? postsRepository,
    SearchRepository? searchRepository,
    ExploreFeedRepository? exploreFeedRepository,
    SubscriptionRepository? subscriptionRepository,
    BeaconsRepository? beaconsRepository,
    MessagingRepository? messagingRepository,
    OwnPrivacyStore? ownPrivacyStore,
    IdentityRepository? identityRepository,
  }) async {
    // These streams already broadcast. An extra asBroadcastStream adapter
    // would stay subscribed even after the last root listener is removed.
    when(() => authBloc.state).thenReturn(auth);
    when(() => authBloc.stream).thenAnswer(
      (_) => authStates.stream.map((state) {
        when(() => authBloc.state).thenReturn(state);
        return state;
      }),
    );
    when(() => onboardingBloc.state).thenReturn(onboarding);
    when(() => onboardingBloc.stream).thenAnswer(
      (_) => onboardingStates.stream.map((state) {
        when(() => onboardingBloc.state).thenReturn(state);
        return state;
      }),
    );
    await tester.pumpWidget(
      AppWidget(
        networkTypeService: FakeNetworkTypeService(),
        cacheAccess: cacheAccess,
        onUsableRoute: onUsableRoute,
        authBloc: authBloc,
        onboardingBloc: onboardingBloc,
        identityRepository: identityRepository ?? MockIdentityRepository(),
        graphRepository: MockGraphRepository(),
        suggestionsRepository: suggestions,
        accountRepository: MockAccountRepository(),
        authRepository: MockAuthRepository(),
        database: database,
        subscriptionRepository: subscriptionRepository,
        postsRepository: postsRepository ?? MockPostsRepository(),
        searchRepository: searchRepository,
        exploreFeedRepository: exploreFeedRepository,
        timelineRepository: MockTimelineRepository(),
        postsGate: PostsFeatureGate(isPostsEnabled: () => false),
        mediaRepository: MockMediaRepository(),
        notificationsRepository: notifications,
        messagingRepository: messagingRepository ?? MockMessagingRepository(),
        moderationRepository: MockModerationRepository(),
        engagementRepository: MockEngagementRepository(),
        bookmarksRepository: MockBookmarksRepository()..stubEvents(),
        likesRepository: MockLikesRepository(),
        pushCubit: push,
        unreadBadgeCubit: badge,
        servicePausedCubit: servicePaused,
        pollRepository: pollRepository,
        listsRepository: listsRepository,
        homeTabsRepository: homeTabsRepository,
        beaconsRepository: beaconsRepository,
        ownPrivacyStore: ownPrivacyStore,
      ),
    );
    await tester.pump();
  }

  testWidgets('replacing roots detaches push navigation and badge callbacks', (
    tester,
  ) async {
    for (var i = 0; i < 2; i++) {
      await pump(tester, onboarding: ready());
      expect(authStates.hasListener, isTrue);
      expect(onboardingStates.hasListener, isTrue);
      final old = push.onOpen!;
      await tester.pumpWidget(const SizedBox.shrink());
      expect([
        push.onOpen,
        push.onForeground,
        push.onSocialPush,
        push.onMessagePush,
      ], everyElement(isNull));
      expect(authStates.hasListener, isFalse);
      expect(onboardingStates.hasListener, isFalse);
      old('/post/77');
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('what Tab moves to is scrolled into view on every page', (
    tester,
  ) async {
    await pump(tester, onboarding: ready());
    expect(
      find.ancestor(
        of: find.byType(Navigator).first,
        matching: find.byType(AppFocusReveal),
      ),
      findsOneWidget,
    );
  });
  testWidgets('first usable route excludes the splash and fires once', (
    tester,
  ) async {
    var routes = 0;
    await pump(
      tester,
      onboarding: const OnboardingState(),
      auth: const AuthState(),
      onUsableRoute: () => routes++,
    );
    expect(routes, 0);
    authStates.add(const AuthState(status: AuthStatus.unauthenticated));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(routes, 1);
  });

  testWidgets('a timed-out live claim stays closed until retry joins it', (
    tester,
  ) async {
    final access = SessionCacheAccess();
    final claims = MockClaimDatabase();
    final pending = Completer<bool>();
    when(() => claims.claimCacheFor(user.uid))
        .thenAnswer((_) => pending.future);
    final bridge = wireAuthSession(
      authStates: authStates.stream,
      onboardingBloc: onboardingBloc,
      database: claims,
      timelineRepository: MockTimelineRepository(),
      initialUser: user,
      cacheAccess: access,
    );
    addTearDown(bridge.cancel);
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    final retry = access.retry!;
    pending.complete(false);
    await tester.pump();
    expect(access.allows(user.uid), isFalse);
    verifyNever(() => onboardingBloc.add(any()));
    retry();
    retry();
    await tester.pump();
    expect(access.allows(user.uid), isTrue);
    verify(() => claims.claimCacheFor(user.uid)).called(1);
    verify(() => onboardingBloc.add(any())).called(1);
  });

  testWidgets('a stalled optional relationship read cannot block onboarding', (
    tester,
  ) async {
    final access = SessionCacheAccess();
    final claims = MockClaimDatabase();
    final read = Completer<void>();
    when(() => claims.claimCacheFor(user.uid)).thenAnswer((_) async => false);
    final bridge = wireAuthSession(
      authStates: authStates.stream,
      onboardingBloc: onboardingBloc,
      database: claims,
      timelineRepository: MockTimelineRepository(),
      initialUser: user,
      restoredUid: user.uid,
      cacheAccess: access,
      primeRelationships: () => read.future,
    );
    addTearDown(bridge.cancel);
    await tester.pump();
    expect(access.allows(user.uid), isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(access.allows(user.uid), isTrue);
    read.complete();
    await tester.pump();
    verify(() => onboardingBloc.add(any())).called(1);
  });

  testWidgets('failed ownership blocks routes until one successful retry', (
    tester,
  ) async {
    final access = SessionCacheAccess();
    final claims = MockClaimDatabase();
    final pending = Completer<bool>();
    var attempts = 0;
    when(() => claims.claimCacheFor(user.uid)).thenAnswer((_) async {
      if (++attempts == 1) throw StateError('read-only');
      return pending.future;
    });
    final bridge = wireAuthSession(
      authStates: authStates.stream,
      onboardingBloc: onboardingBloc,
      database: claims,
      timelineRepository: MockTimelineRepository(),
      initialUser: user,
      cacheAccess: access,
      onUnexpectedError: (_, _) {},
    );
    addTearDown(bridge.cancel);
    await pump(
      tester,
      onboarding: const OnboardingState(),
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      cacheAccess: access,
    );
    expect(find.text('Couldn’t open your local storage'), findsOneWidget);
    verifyNever(() => onboardingBloc.add(any()));
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.text('Preparing your account…'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    verifyNever(() => onboardingBloc.add(any()));
    pending.complete(false); // No wipe needed, existing stamp is valid.
    await tester.pump();
    await tester.pump();
    expect(find.text('Preparing your account…'), findsNothing);
    expect(access.allows(user.uid), isTrue);
    verify(
      () => onboardingBloc.add(any(that: isA<OnboardingUserAuthenticated>())),
    ).called(1);
    expect(attempts, 2);
  });

  testWidgets(
    'pause isolates draft input, Back and tickers until keyboard recovery',
    (tester) async {
      var checks = 0;
      final paused = ServicePausedCubit(
        probe: () async {
          checks++;
          return false;
        },
      );
      addTearDown(paused.close);
      await pump(tester, onboarding: ready(), servicePaused: paused);
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      final field = FocusNode();
      final draft = TextEditingController(text: 'draft');
      addTearDown(field.dispose);
      addTearDown(draft.dispose);
      unawaited(
        navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => Scaffold(
              body: TextField(focusNode: field, controller: draft),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(field.hasFocus, isTrue);
      paused.markPaused();
      await tester.pump();
      await tester.pump();
      expect(field.canRequestFocus, isFalse);
      expect(field.hasFocus, isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(TickerMode.valuesOf(field.context!).enabled, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(ServicePausedView), findsOneWidget);
      expect(draft.text, 'draft');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(checks, 1);
      expect(find.byType(ServicePausedView), findsNothing);
      expect(field.hasFocus, isTrue);
      expect(draft.text, 'draft');
      expect(TickerMode.valuesOf(field.context!).enabled, isTrue);
    },
  );

  testWidgets('paused routes stop scheduling animation frames', (tester) async {
    final paused = ServicePausedCubit(probe: () async => false);
    addTearDown(paused.close);
    await pump(tester, onboarding: ready(), servicePaused: paused);
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    unawaited(
      navigator.push<void>(
        MaterialPageRoute(
          builder: (_) =>
              const Scaffold(body: Center(child: CircularProgressIndicator())),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    paused.markPaused();
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
    expect(tester.binding.transientCallbackCount, 0);
    await paused.recheck();
    await tester.pump();
    await tester.pump();
    expect(tester.binding.transientCallbackCount, greaterThan(0));
  });

  testWidgets('a different session cannot regain the previous editor focus', (
    tester,
  ) async {
    final paused = ServicePausedCubit(probe: () async => false);
    addTearDown(paused.close);
    await pump(
      tester,
      onboarding: ready(),
      servicePaused: paused,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
    );
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    final field = FocusNode();
    addTearDown(field.dispose);
    unawaited(
      navigator.push<void>(
        MaterialPageRoute(
          builder: (_) =>
              Scaffold(body: TextField(focusNode: field, autofocus: true)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(field.hasFocus, isTrue);
    paused.markPaused();
    await tester.pump();
    await tester.pump();
    authStates.add(
      AuthState(
        status: AuthStatus.authenticated,
        user: user.copyWith(uid: 'uid-2'),
      ),
    );
    await tester.pump();
    await paused.recheck();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(field.hasFocus, isFalse);
  });

  testWidgets('recovery never focuses a field on a covered route', (
    tester,
  ) async {
    final paused = ServicePausedCubit(probe: () async => false);
    addTearDown(paused.close);
    await pump(tester, onboarding: ready(), servicePaused: paused);
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    final field = FocusNode();
    addTearDown(field.dispose);
    unawaited(
      navigator.push<void>(
        MaterialPageRoute(
          builder: (_) =>
              Scaffold(body: TextField(focusNode: field, autofocus: true)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(field.hasFocus, isTrue);
    paused.markPaused();
    await tester.pump();
    await tester.pump();
    unawaited(
      navigator.push<void>(
        MaterialPageRoute(
          builder: (_) => const Scaffold(body: Text('Another page')),
        ),
      ),
    );
    await tester.pump();
    await paused.recheck();
    await tester.pumpAndSettle();
    expect(find.text('Another page'), findsOneWidget);
    expect(field.hasFocus, isFalse);
  });

  testWidgets('a newer refusal during resume keeps Retry on screen', (
    tester,
  ) async {
    final first = Completer<bool>();
    var probes = 0;
    final service = ServicePausedCubit(
      probe: () => ++probes == 1 ? first.future : Future.value(false),
    );
    addTearDown(service.close);
    await pump(tester, onboarding: ready(), servicePaused: service);
    service.markPaused();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    expect(service.state, ServicePauseStatus.checking);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    service.markPaused();
    await tester.tap(find.text('Retry'));
    expect(probes, 1);
    first.complete(false);
    await tester.pumpAndSettle();
    expect(find.byType(ServicePausedView), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(probes, 2);
    expect(find.byType(ServicePausedView), findsNothing);
  });

  testWidgets('a paused service replaces the app with the paused screen and '
      'Retry brings it back (ADR-0022)', (tester) async {
    var stillPaused = true;
    final servicePaused = ServicePausedCubit(probe: () async => stillPaused);
    addTearDown(servicePaused.close);
    await pump(tester, onboarding: ready(), servicePaused: servicePaused);
    expect(find.byType(ServicePausedView), findsNothing);

    servicePaused.markPaused();
    await tester.pump();
    await tester.pump();
    expect(find.byType(ServicePausedView), findsOneWidget);
    expect(find.text(ServicePausedView.title), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(ServicePausedView), findsOneWidget);

    stillPaused = false;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(ServicePausedView), findsNothing);
  });

  testWidgets('billing starts after onboarding and is cleared on sign-out', (
    tester,
  ) async {
    final billing = MockSubscriptionRepository();
    when(() => billing.getAccess(any())).thenAnswer(
      (call) async => SubscriptionAccess(
        uid: call.positionalArguments.first as String,
        tier: SubscriptionTier.free,
        verification: SubscriptionVerification.noSubscription,
      ),
    );
    await pump(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: const OnboardingState(status: OnboardingStatus.loading),
      subscriptionRepository: billing,
    );
    verifyNever(() => billing.getAccess(any()));
    onboardingStates.add(
      ready().copyWith(profile: identity_pb.Profile(userId: user.uid)),
    );
    await tester.pump();
    await tester.pump();
    verify(() => billing.getAccess(user.uid)).called(1);
    verify(billing.clearSession).called(1);
    authStates.add(const AuthState(status: AuthStatus.unauthenticated));
    await tester.pump();
    verify(billing.clearSession).called(1);
  });

  for (final publicIds in [false, true]) {
    testWidgets(
      'same profile reconnects billing once (public IDs: $publicIds)',
      (tester) async {
        const signedIn = AuthState(
          status: AuthStatus.authenticated,
          user: user,
        );
        final id = publicIds ? 'u0abcdefghijklmnopqrstuvw2' : user.uid;
        OnboardingState profile(String name) =>
            ready(flags: {if (publicIds) kFeaturePublicIds}).copyWith(
              profile: identity.Profile(userId: id, displayName: name),
            );
        final billing = MockSubscriptionRepository();
        when(() => billing.getAccess(user.uid)).thenAnswer((_) async {
          final now = DateTime.now().toUtc();
          return SubscriptionAccess(
            uid: user.uid,
            tier: SubscriptionTier.plus,
            verification: SubscriptionVerification.verified,
            verifiedAt: now,
            validUntil: now.add(const Duration(hours: 1)),
          );
        });
        final first = profile('First');
        await pump(
          tester,
          auth: signedIn,
          onboarding: first,
          subscriptionRepository: billing,
        );
        final context = tester.element(find.byType(MaterialApp));
        final subscription = context.read<SubscriptionCubit>();
        final summaries = context.read<UserSummaryCubit>();
        verify(() => billing.getAccess(user.uid)).called(1);
        expect(summaries.state[id]?.displayName, 'First');

        authStates.add(const AuthState(status: AuthStatus.unauthenticated));
        await tester.pump();
        onboardingStates.add(const OnboardingState());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump();
        expect(subscription.state.uid, isNull);
        expect(summaries.state, isEmpty);

        authStates.add(signedIn);
        await tester.pump();
        // The bloc revokes ownership of emissions from a prior login.
        when(() => onboardingBloc.uidOf(first)).thenReturn(null);
        onboardingStates.add(first);
        await tester.pump();
        verifyNever(() => billing.getAccess(any()));
        expect(summaries.state, isEmpty);
        onboardingStates.add(profile('Returning').copyWith(flagsPending: true));
        await tester.pump();
        onboardingStates.add(profile('Updated'));
        await tester.pump();
        verify(() => billing.getAccess(user.uid)).called(1);
        verifyNever(() => billing.getAccess(any()));
        expect(subscription.state.access?.tier, SubscriptionTier.plus);
        expect(summaries.state[id]?.displayName, 'Updated');
      },
    );
  }

  testWidgets('late readiness from A cannot initialize billing for B', (
    tester,
  ) async {
    const other = AppUser(
      uid: 'uid-2',
      emailVerified: true,
      isPasswordProvider: true,
    );
    final billing = MockSubscriptionRepository();
    when(() => billing.getAccess(any())).thenAnswer(
      (call) async => SubscriptionAccess(
        uid: call.positionalArguments.single as String,
        tier: SubscriptionTier.free,
        verification: SubscriptionVerification.noSubscription,
      ),
    );
    await pump(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: const OnboardingState(status: OnboardingStatus.loading),
      subscriptionRepository: billing,
    );
    authStates.add(
      const AuthState(status: AuthStatus.authenticated, user: other),
    );
    await tester.pump();
    onboardingStates.add(const OnboardingState());
    await tester.pump();
    when(() => onboardingBloc.currentUid).thenReturn(other.uid);
    onboardingStates.add(
      ready().copyWith(profile: identity.Profile(userId: user.uid)),
    );
    await tester.pump();
    verifyNever(() => billing.getAccess(any()));
    final current = ready().copyWith(
      profile: identity.Profile(userId: other.uid),
    );
    when(() => onboardingBloc.uidOf(current)).thenReturn(other.uid);
    onboardingStates.add(current);
    await tester.pump();
    verify(() => billing.getAccess(other.uid)).called(1);
  });

  group('your own tick follows your plan', () {
    late MockSubscriptionRepository billing;
    var paid = false;

    Future<SubscriptionCubit> signedInFree(WidgetTester tester) async {
      paid = false;
      billing = MockSubscriptionRepository();
      when(() => billing.getAccess(any())).thenAnswer((call) async {
        final uid = call.positionalArguments.first as String;
        final now = DateTime.now().toUtc();
        return paid
            ? SubscriptionAccess(
                uid: uid,
                tier: SubscriptionTier.plus,
                verification: SubscriptionVerification.verified,
                verifiedAt: now,
                validUntil: now.add(const Duration(hours: 1)),
              )
            : SubscriptionAccess(
                uid: uid,
                tier: SubscriptionTier.free,
                verification: SubscriptionVerification.noSubscription,
              );
      });
      when(() => billing.restore(any())).thenAnswer((_) async {
        paid = true;
        return const SubscriptionPurchaseResult(PurchaseDisposition.refreshed);
      });
      await pump(
        tester,
        auth: const AuthState(status: AuthStatus.authenticated, user: user),
        onboarding: const OnboardingState(status: OnboardingStatus.loading),
        subscriptionRepository: billing,
      );
      onboardingStates.add(
        ready().copyWith(profile: identity_pb.Profile(userId: user.uid)),
      );
      await tester.pump();
      await tester.pump();
      verify(() => billing.getAccess(user.uid)).called(1);
      clearInteractions(onboardingBloc);
      return tester.element(find.byType(MaterialApp)).read<SubscriptionCubit>();
    }

    testWidgets('a restore that finds Plus reloads the profile at once and '
        'once more after the tick cache', (tester) async {
      final subscription = await signedInFree(tester);
      unawaited(subscription.restore());
      await tester.pump();
      await tester.pump();
      verify(() => onboardingBloc.add(const OnboardingRefreshRequested()))
          .called(1);

      await tester.pump(kTickCacheSettle);
      verify(() => onboardingBloc.add(const OnboardingRefreshRequested()))
          .called(1);
    });

    testWidgets('signing out before the second reload cancels it', (
      tester,
    ) async {
      final subscription = await signedInFree(tester);
      unawaited(subscription.restore());
      await tester.pump();
      await tester.pump();
      verify(() => onboardingBloc.add(const OnboardingRefreshRequested()))
          .called(1);

      authStates.add(const AuthState(status: AuthStatus.unauthenticated));
      await tester.pump();
      await tester.pump(kTickCacheSettle);
      verifyNever(() => onboardingBloc.add(const OnboardingRefreshRequested()));
    });
  });

  testWidgets('billing starts at the cached-profile emit of a warm start '
      '(flags still pending), with either id kind', (tester) async {
    final billing = MockSubscriptionRepository();
    when(() => billing.getAccess(any())).thenAnswer(
      (call) async => SubscriptionAccess(
        uid: call.positionalArguments.first as String,
        tier: SubscriptionTier.free,
        verification: SubscriptionVerification.noSubscription,
      ),
    );
    await pump(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: const OnboardingState(status: OnboardingStatus.loading),
      subscriptionRepository: billing,
    );
    onboardingStates.add(
      OnboardingState(
        status: OnboardingStatus.ready,
        flagsPending: true,
        profile: identity_pb.Profile(userId: 'u0abcdefghijklmnopqrstuvw2'),
      ),
    );
    await tester.pump();
    await tester.pump();

    verify(() => billing.getAccess(user.uid)).called(1);
  });

  testWidgets('billing is bound to the Firebase account, not to the API user '
      'id: with public_ids on GetMe sends a public id and billing still '
      'starts', (tester) async {
    final billing = MockSubscriptionRepository();
    when(() => billing.getAccess(any())).thenAnswer(
      (call) async => SubscriptionAccess(
        uid: call.positionalArguments.first as String,
        tier: SubscriptionTier.free,
        verification: SubscriptionVerification.noSubscription,
      ),
    );
    await pump(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: const OnboardingState(status: OnboardingStatus.loading),
      subscriptionRepository: billing,
    );
    onboardingStates.add(
      ready(flags: {kFeaturePublicIds}).copyWith(
        profile: identity_pb.Profile(userId: 'u0abcdefghijklmnopqrstuvw2'),
      ),
    );
    await tester.pump();
    await tester.pump();

    verify(() => billing.getAccess(user.uid)).called(1);
    verifyNever(() => billing.getAccess('u0abcdefghijklmnopqrstuvw2'));
  });

  testWidgets('public_ids flipping forgets the id-bearing state (and only '
      'that: the badge keeps its count)', (tester) async {
    final likes = MockLikesRepository();
    final transition = PublicIdTransition(
      database: database,
      wipe: () async {},
    );
    addTearDown(transition.dispose);
    await tester.pumpWidget(const SizedBox());
    whenListen(
      authBloc,
      authStates.stream,
      initialState: const AuthState(
        status: AuthStatus.authenticated,
        user: user,
      ),
    );
    whenListen(
      onboardingBloc,
      onboardingStates.stream,
      initialState: ready(flags: {'graph', 'notifications'}, unread: 4),
    );
    await tester.pumpWidget(
      AppWidget(
        publicIdTransition: transition,
        networkTypeService: FakeNetworkTypeService(),
        authBloc: authBloc,
        onboardingBloc: onboardingBloc,
        identityRepository: MockIdentityRepository(),
        graphRepository: MockGraphRepository(),
        suggestionsRepository: suggestions,
        accountRepository: MockAccountRepository(),
        authRepository: MockAuthRepository(),
        database: database,
        postsRepository: MockPostsRepository(),
        timelineRepository: MockTimelineRepository(),
        postsGate: PostsFeatureGate(isPostsEnabled: () => false),
        mediaRepository: MockMediaRepository(),
        notificationsRepository: notifications,
        messagingRepository: MockMessagingRepository(),
        moderationRepository: MockModerationRepository(),
        engagementRepository: MockEngagementRepository(),
        bookmarksRepository: MockBookmarksRepository()..stubEvents(),
        likesRepository: likes,
        pushCubit: push,
        unreadBadgeCubit: badge,
      ),
    );
    await tester.pump();
    verifyNever(likes.clearSession);

    await tester.runAsync(() async {
      final epoch = database.sessionEpoch.value;
      await transition.onFlagSet({'graph'}, epoch);
      await transition.onFlagSet({'graph', kFeaturePublicIds}, epoch);
    });
    await tester.pump();

    verify(likes.clearSession).called(1);
    expect(badge.state, 4, reason: 'badges are not an id-bearing holder');
  });

  testWidgets('a ready GetMe with the flag on seeds the badge and starts push '
      '(never asking the OS)', (tester) async {
    await pump(tester, onboarding: ready(flags: {'notifications'}, unread: 4));

    expect(badge.state, 4);
    expect(messaging.permissionReads, 1);
    expect(messaging.permissionRequests, 0);
  });

  testWidgets('with the flag off nothing is seeded and push stays off', (
    tester,
  ) async {
    await pump(tester, onboarding: ready(unread: 4));

    expect(badge.state, 0);
    expect(messaging.permissionReads, 0);
  });

  testWidgets('a fresh GetMe (new flag-set instance) re-seeds the badge', (
    tester,
  ) async {
    await pump(tester, onboarding: ready(flags: {'notifications'}, unread: 4));

    onboardingStates.add(ready(flags: {'notifications'}, unread: 9));
    await tester.pump();

    expect(badge.state, 9);
  });

  testWidgets('the same flag-set instance does not re-seed (a local clear '
      'sticks)', (tester) async {
    // copyWith stores the flag set as one stable view (as every real GetMe
    // result is), so the same state keeps the same instance.
    final initial = ready(
      flags: {'notifications'},
      unread: 4,
    ).copyWith(handle: '');
    await pump(tester, onboarding: initial);
    badge.clear();

    onboardingStates.add(initial.copyWith(handle: 'typing'));
    await tester.pump();

    expect(badge.state, 0);
  });

  testWidgets('the flag turning off mid-session resets the badge and stops '
      'push (the token is kept)', (tester) async {
    await pump(tester, onboarding: ready(flags: {'notifications'}, unread: 4));
    expect(badge.state, 4);

    onboardingStates.add(ready(unread: 4));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();

    expect(badge.state, 0);
    expect(push.state.permission, PushPermission.notDetermined);
    expect(messaging.tokenDeletes, 0);
  });

  testWidgets('sign-out resets the badge and invalidates the push token', (
    tester,
  ) async {
    await pump(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: ready(flags: {'notifications'}, unread: 4),
    );
    expect(badge.state, 4);

    authStates.add(const AuthState(status: AuthStatus.unauthenticated));
    // stop() awaits real stream cancellations: let real async finish.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();

    expect(badge.state, 0);
    expect(messaging.tokenDeletes, 1);
  });

  testWidgets(
    'a switch waits for pending sign-out cleanup before registering B',
    (tester) async {
      final cleanup = Completer<String>();
      messaging.currentPermission = PushPermission.granted;
      when(() => notifications.existingDeviceId())
          .thenAnswer((_) => cleanup.future);
      when(() => notifications.deviceId(any()))
          .thenAnswer((_) async => 'device');
      final registrations = <String>[];
      when(
        () => notifications.registerDevice(
          idempotencyKey: any(named: 'idempotencyKey'),
          deviceId: 'device',
          fcmToken: any(named: 'fcmToken'),
          platform: messaging.platform,
        ),
      ).thenAnswer((call) async {
        registrations.add(call.namedArguments[#fcmToken] as String);
      });
      await pump(
        tester,
        auth: const AuthState(status: AuthStatus.authenticated, user: user),
        onboarding: ready(flags: {'notifications'}),
      );
      expect(registrations, ['fcm-token-1']);
      final unregistering = push.unregister();
      await tester.pump();
      authStates.add(
        const AuthState(
          status: AuthStatus.authenticated,
          user: AppUser(
            uid: 'b',
            emailVerified: true,
            isPasswordProvider: true,
          ),
        ),
      );
      await tester.pump();
      onboardingStates.add(ready(flags: {'notifications'}, unread: 2));
      await tester.pump();
      expect(registrations, ['fcm-token-1']);
      messaging.currentToken = 'b-token';
      cleanup.complete('');
      await tester.pump();
      await unregistering;
      // The messaging streams were created outside the fake widget clock.
      await tester.runAsync(() => pumpEventQueue());
      await tester.pump();
      expect(registrations, ['fcm-token-1', 'b-token']);
      expect(push.state.registered, isTrue);
      expect(badge.state, 2);
    },
  );

  testWidgets('sign-out forgets the "Who to follow" list (W3-19)', (
    tester,
  ) async {
    await pump(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: ready(),
    );
    expect(suggestions.clears, 0);

    authStates.add(const AuthState(status: AuthStatus.unauthenticated));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();

    expect(suggestions.clears, 1);
  });

  group('message privacy belongs to the account (R4)', () {
    for (final (label, next) in [
      ('sign-out', const AuthState(status: AuthStatus.unauthenticated)),
      (
        'a direct switch to another account',
        const AuthState(
          status: AuthStatus.authenticated,
          user: AppUser(
            uid: 'uid-2',
            email: 'b@example.com',
            emailVerified: true,
            isPasswordProvider: true,
          ),
        ),
      ),
    ]) {
      testWidgets('$label forgets the read receipts and DM policy', (
        tester,
      ) async {
        final store = OwnPrivacyStore()
          ..record(identity.Profile(userId: 'uid-1', readReceipts: true));
        await pump(
          tester,
          auth: const AuthState(status: AuthStatus.authenticated, user: user),
          onboarding: ready(),
          ownPrivacyStore: store,
        );
        expect(store.value?.readReceipts, isTrue);

        authStates.add(next);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();

        expect(store.value, isNull);
      });
    }
  });

  testWidgets('sign-out releases the posts and search rate-limit holds', (
    tester,
  ) async {
    final posts = MockPostsRepository();
    final search = FakeSearchRepository();
    await pump(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: ready(),
      postsRepository: posts,
      searchRepository: search,
    );
    expect(search.clears, 0);

    authStates.add(const AuthState(status: AuthStatus.unauthenticated));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();

    verify(posts.clearSession).called(1);
    expect(search.clears, 1);
  });

  group('what a post showed belongs to the account (audit 6B-22)', () {
    const postId = '1000000000000000001';
    const other = AppUser(
      uid: 'uid-2',
      email: 'b@example.com',
      emailVerified: true,
      isPasswordProvider: true,
    );

    for (final (label, next) in [
      ('sign-out', const AuthState(status: AuthStatus.unauthenticated)),
      (
        'a direct switch',
        const AuthState(status: AuthStatus.authenticated, user: other),
      ),
    ]) {
      testWidgets('$label forgets its media links and its link preview', (
        tester,
      ) async {
        final posts = MockPostsRepository();
        when(
          () => posts.getPost(postId),
        ).thenAnswer((_) async => postView(1, text: 'only for my followers'));
        Widget preview() => MaterialApp(
          home: ShareLinksScope(
            links: const ShareLinks(origin: 'https://dzeroth.com'),
            child: RepositoryProvider<PostsRepository?>.value(
              value: posts,
              child: PostLinkPreview(
                uri: Uri.parse('https://dzeroth.com/post/$postId'),
              ),
            ),
          ),
        );

        await tester.pumpWidget(preview());
        await tester.pumpAndSettle();
        expect(find.text('only for my followers'), findsOneWidget);
        await loadPostMedia(posts, postId);
        verify(() => posts.getPost(postId)).called(2);

        await pump(
          tester,
          auth: const AuthState(status: AuthStatus.authenticated, user: user),
          onboarding: ready(),
          postsRepository: posts,
        );
        authStates.add(next);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();

        // The next account may not see this post any more.
        when(
          () => posts.getPost(postId),
        ).thenAnswer((_) async => throw const NotFoundException('gone'));
        await expectLater(
          loadPostMedia(posts, postId),
          throwsA(isA<NotFoundException>()),
        );
        await tester.pumpWidget(preview());
        await tester.pumpAndSettle();
        expect(find.text('only for my followers'), findsNothing);
      });
    }
  });

  testWidgets('sign-out forgets what the server refused (audit P3-13)', (
    tester,
  ) async {
    final identity = MockIdentityRepository();
    await pump(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: ready(),
      identityRepository: identity,
    );
    verifyNever(identity.clearSession);

    authStates.add(const AuthState(status: AuthStatus.unauthenticated));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();

    verify(identity.clearSession).called(1);
  });

  testWidgets('sign-out forgets the Explore feed of the account', (
    tester,
  ) async {
    final feed = FakeExploreFeedRepository();
    await pump(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: ready(),
      exploreFeedRepository: feed,
    );
    expect(feed.clears, 0);

    authStates.add(const AuthState(status: AuthStatus.unauthenticated));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();

    expect(feed.clears, 1);
  });

  group('poll votes belong to the account (W6-19)', () {
    const other = AppUser(
      uid: 'uid-2',
      email: 'b@example.com',
      emailVerified: true,
      isPasswordProvider: true,
    );

    PollRepository pollRepo() => PollRepository(
      apiClient: ApiClient.withTransport(
        FakeTransport(
          (_, _) async => eng.VotePollResponse(
            post: pollPostView(
              1,
              poll: pollOf(votes: const [1, 0, 0], total: 1, visible: true),
              choice: 1,
            ),
          ),
        ),
      ),
      gate: ServiceFeatureGate(isEnabled: () => true),
      readPost: (_) async => pollPostView(1, poll: pollOf()),
    );

    Future<PollCubit> startVoted(WidgetTester tester) async {
      await pump(
        tester,
        auth: const AuthState(status: AuthStatus.authenticated, user: user),
        onboarding: ready(),
        pollRepository: pollRepo(),
      );
      final cubit = tester.element(find.byType(MaterialApp)).read<PollCubit>();
      await cubit.vote('1', 0);
      expect(cubit.state.entries, isNotEmpty, reason: 'the vote is overlaid');
      return cubit;
    }

    Future<void> settleAuth(WidgetTester tester) async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }

    testWidgets('sign-out forgets every vote overlay', (tester) async {
      final cubit = await startVoted(tester);
      authStates.add(const AuthState(status: AuthStatus.unauthenticated));
      await settleAuth(tester);
      expect(cubit.state.entries, isEmpty);
    });

    testWidgets('a direct switch to another account forgets them too', (
      tester,
    ) async {
      final cubit = await startVoted(tester);
      authStates.add(
        const AuthState(status: AuthStatus.authenticated, user: other),
      );
      await settleAuth(tester);
      expect(
        cubit.state.entries,
        isEmpty,
        reason: "the next account must not see uid-1's choice",
      );
    });
  });

  group('Lists state belongs to the account (W5-16)', () {
    const other = AppUser(
      uid: 'uid-2',
      email: 'b@example.com',
      emailVerified: true,
      isPasswordProvider: true,
    );

    late ListsRepository lists;
    late HomeTabsRepository tabs;

    setUp(() {
      final gate = ServiceFeatureGate(isEnabled: () => true);
      final api = ApiClient.withTransport(
        FakeTransport((_, _) async => throw StateError('no RPC expected')),
      );
      tabs = HomeTabsRepository(
        apiClient: api,
        gate: gate,
        epoch: database.sessionEpoch,
      );
      lists = ListsRepository(
        apiClient: api,
        gate: gate,
        epoch: database.sessionEpoch,
        onListSeen: tabs.noteListInfo,
      );
    });

    Future<void> startWithAHeader(WidgetTester tester) async {
      await pump(
        tester,
        auth: const AuthState(status: AuthStatus.authenticated, user: user),
        onboarding: ready(),
        listsRepository: lists,
        homeTabsRepository: tabs,
      );
      lists.noteListInfo(
        lists_pb.ListInfo(listId: '77', name: 'A private list'),
      );
      expect(lists.header('77'), isNotNull);
    }

    Future<void> settleAuth(WidgetTester tester) async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }

    testWidgets('sign-out forgets every list header', (tester) async {
      await startWithAHeader(tester);
      authStates.add(const AuthState(status: AuthStatus.unauthenticated));
      await settleAuth(tester);
      expect(lists.header('77'), isNull);
    });

    testWidgets('a direct switch to another account forgets list headers too', (
      tester,
    ) async {
      await startWithAHeader(tester);
      authStates.add(
        const AuthState(status: AuthStatus.authenticated, user: other),
      );
      await settleAuth(tester);
      expect(
        lists.header('77'),
        isNull,
        reason: "uid-2 must not be handed the name of uid-1's private list",
      );
    });
  });

  // Tablet T5: the `/plans` list is hoisted above the
  // router, so it is per-account state like the others.
  group('the hoisted Plans list belongs to the account (T5)', () {
    const other = AppUser(
      uid: 'uid-2',
      email: 'b@example.com',
      emailVerified: true,
      isPasswordProvider: true,
    );
    late FakeBeaconsServer beacons;

    setUp(() {
      beacons = FakeBeaconsServer()
        ..public.add(
          beaconView(startAt: DateTime.now().add(const Duration(hours: 1))),
        );
    });

    PlansSession session(WidgetTester tester) =>
        tester.element(find.byType(MaterialApp)).read<PlansSession>();

    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }

    Future<PlansSession> startWithAList(WidgetTester tester) async {
      await pump(
        tester,
        auth: const AuthState(status: AuthStatus.authenticated, user: user),
        onboarding: ready(flags: {'beacons'}),
        beaconsRepository: beacons,
      );
      final s = session(tester);
      await tester.runAsync(() => s.list.ensureLoaded());
      expect(s.list.state.views, hasLength(1));
      return s;
    }

    testWidgets('provided, and nothing is created or sent at app start', (
      tester,
    ) async {
      await pump(
        tester,
        auth: const AuthState(status: AuthStatus.authenticated, user: user),
        onboarding: ready(flags: {'beacons'}),
        beaconsRepository: beacons,
      );
      expect(session(tester).listIfCreated, isNull);
      expect(session(tester).yourPlansIfCreated, isNull);
      expect(beacons.calls, isEmpty);
    });

    testWidgets('without a beacons repository there is none', (tester) async {
      await pump(tester, onboarding: ready());
      expect(
        tester.element(find.byType(MaterialApp)).read<PlansSession?>(),
        isNull,
      );
    });

    testWidgets('sign-out closes and drops it', (tester) async {
      final s = await startWithAList(tester);
      final list = s.list;

      authStates.add(const AuthState(status: AuthStatus.unauthenticated));
      await settle(tester);

      expect(list.isClosed, isTrue);
      expect(s.listIfCreated, isNull);
    });

    testWidgets('a direct switch to another account drops it too', (
      tester,
    ) async {
      final s = await startWithAList(tester);
      final list = s.list;

      authStates.add(
        const AuthState(status: AuthStatus.authenticated, user: other),
      );
      await settle(tester);

      expect(
        list.isClosed,
        isTrue,
        reason: "uid-2 must not be shown uid-1's plans",
      );
      expect(s.listIfCreated, isNull);
    });

    testWidgets('beacons turning off in a fresh GetMe drops it', (
      tester,
    ) async {
      final s = await startWithAList(tester);
      final list = s.list;

      onboardingStates.add(ready());
      await settle(tester);

      expect(list.isClosed, isTrue);
      expect(s.listIfCreated, isNull);
    });

    testWidgets('a fresh GetMe that keeps beacons (and communities) keeps it', (
      tester,
    ) async {
      final s = await startWithAList(tester);
      final list = s.list;

      onboardingStates.add(ready(flags: {'beacons', 'notifications'}));
      await settle(tester);

      expect(s.list, same(list));
      expect(list.isClosed, isFalse);
    });
  });

  // Tablet T6: the inbox and Requests folders are hoisted
  // above the router, so they are per-account state like the others, and
  // go when Messages turns `hidden`.
  group('the hoisted Messages folders belong to the account (T6)', () {
    const other = AppUser(
      uid: 'uid-2',
      email: 'b@example.com',
      emailVerified: true,
      isPasswordProvider: true,
    );
    late MessagingFeatureGate gate;
    late MockMessagingRepository messagingRepo;

    setUpAll(() => registerFallbackValue(Folder.FOLDER_INBOX));

    setUp(() {
      // The gate follows the flag set, as the app's does.
      gate = MessagingFeatureGate(
        isMessagingEnabled: () =>
            onboardingBloc.state.enabledFeatures.contains('messaging'),
      );
      messagingRepo = MockMessagingRepository();
      when(() => messagingRepo.gate).thenReturn(gate);
      when(() => messagingRepo.rateLimitedFor()).thenReturn(null);
      when(() => messagingRepo.conversationsChanged)
          .thenAnswer((_) => const Stream<void>.empty());
      when(() => messagingRepo.cachedConversations(any()))
          .thenAnswer((_) async => const ConversationsSnapshot());
      when(() => messagingRepo.refreshConversations(any())).thenAnswer(
        (_) async => const ConversationsResult(ConversationsSnapshot()),
      );
    });

    ConversationsSession session(WidgetTester tester) =>
        tester.element(find.byType(MaterialApp)).read<ConversationsSession>();

    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }

    Future<ConversationsSession> startWithAnInbox(WidgetTester tester) async {
      await pump(
        tester,
        auth: const AuthState(status: AuthStatus.authenticated, user: user),
        onboarding: ready(flags: {'messaging'}),
        messagingRepository: messagingRepo,
      );
      final s = session(tester);
      await tester.runAsync(() => s.cubitFor(Folder.FOLDER_INBOX).open());
      s.cubitFor(Folder.FOLDER_REQUESTS);
      return s;
    }

    testWidgets('provided, and nothing is created or sent at app start', (
      tester,
    ) async {
      await pump(
        tester,
        auth: const AuthState(status: AuthStatus.authenticated, user: user),
        onboarding: ready(flags: {'messaging'}),
        messagingRepository: messagingRepo,
      );
      expect(session(tester).ifCreated(Folder.FOLDER_INBOX), isNull);
      expect(session(tester).ifCreated(Folder.FOLDER_REQUESTS), isNull);
      verifyNever(() => messagingRepo.refreshConversations(any()));
      verifyNever(() => messagingRepo.cachedConversations(any()));
    });

    testWidgets('sign-out closes and drops both folders', (tester) async {
      final s = await startWithAnInbox(tester);
      final inbox = s.cubitFor(Folder.FOLDER_INBOX);
      final requests = s.cubitFor(Folder.FOLDER_REQUESTS);

      authStates.add(const AuthState(status: AuthStatus.unauthenticated));
      await settle(tester);

      expect(inbox.isClosed, isTrue);
      expect(requests.isClosed, isTrue);
      expect(s.ifCreated(Folder.FOLDER_INBOX), isNull);
      expect(s.ifCreated(Folder.FOLDER_REQUESTS), isNull);
    });

    testWidgets('a direct switch to another account drops them too', (
      tester,
    ) async {
      final s = await startWithAnInbox(tester);
      final inbox = s.cubitFor(Folder.FOLDER_INBOX);

      authStates.add(
        const AuthState(status: AuthStatus.authenticated, user: other),
      );
      await settle(tester);

      expect(
        inbox.isClosed,
        isTrue,
        reason: "uid-2 must not be shown uid-1's conversations",
      );
      expect(s.ifCreated(Folder.FOLDER_INBOX), isNull);
    });

    testWidgets('messaging turning off (access hidden) in a fresh GetMe '
        'drops them', (tester) async {
      final s = await startWithAnInbox(tester);
      final inbox = s.cubitFor(Folder.FOLDER_INBOX);

      when(() => onboardingBloc.state).thenReturn(ready());
      onboardingStates.add(ready());
      await settle(tester);

      expect(inbox.isClosed, isTrue);
      expect(s.ifCreated(Folder.FOLDER_INBOX), isNull);
    });

    testWidgets('read-only access keeps them through a flag change', (
      tester,
    ) async {
      final s = await startWithAnInbox(tester);
      final inbox = s.cubitFor(Folder.FOLDER_INBOX);
      when(() => onboardingBloc.state).thenReturn(ready());
      // The caller left the rollout but holds conversations: read-only.
      await tester.runAsync(
        () => gate.probe(hasCached: () async => true, refresh: () async {}),
      );
      expect(gate.access, MessagingAccess.readOnly);

      onboardingStates.add(ready());
      await settle(tester);

      expect(s.ifCreated(Folder.FOLDER_INBOX), same(inbox));
      expect(inbox.isClosed, isFalse);
    });

    testWidgets('messaging found globally off (the gate) drops them', (
      tester,
    ) async {
      final s = await startWithAnInbox(tester);
      final inbox = s.cubitFor(Folder.FOLDER_INBOX);
      when(() => onboardingBloc.state).thenReturn(ready());
      await tester.runAsync(
        () => gate.probe(hasCached: () async => true, refresh: () async {}),
      );
      onboardingStates.add(ready());
      await settle(tester);
      expect(inbox.isClosed, isFalse);

      await tester.runAsync(() async {
        try {
          await gate.runRead<void>(
            () => throw const FeatureDisabledException('off'),
          );
        } on FeatureDisabledException {
          // Expected: the read is refused.
        }
      });
      await settle(tester);

      expect(gate.access, MessagingAccess.hidden);
      expect(inbox.isClosed, isTrue);
      expect(s.ifCreated(Folder.FOLDER_INBOX), isNull);
    });

    testWidgets('a fresh GetMe that keeps messaging keeps them', (
      tester,
    ) async {
      final s = await startWithAnInbox(tester);
      final inbox = s.cubitFor(Folder.FOLDER_INBOX);

      onboardingStates.add(ready(flags: {'messaging', 'notifications'}));
      await settle(tester);

      expect(s.ifCreated(Folder.FOLDER_INBOX), same(inbox));
      expect(inbox.isClosed, isFalse);
    });
  });

  testWidgets('the push opt-in record follows the signed-in account (W2-12)', (
    tester,
  ) async {
    await pump(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: ready(),
    );
    final optIn = BlocProvider.of<PushOptInCubit>(
      tester.element(find.byType(MaterialApp)),
    );
    // The record is read from the real in-memory database.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    expect(optIn.state.uid, 'uid-1');
    expect(optIn.state.loaded, isTrue);

    authStates.add(const AuthState(status: AuthStatus.unauthenticated));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    expect(optIn.state.uid, isNull);
    expect(optIn.state.canOffer, isFalse);
  });

  testWidgets('a failed sign-out offers Retry for the signed-in account', (
    tester,
  ) async {
    const signedIn = AuthState(status: AuthStatus.authenticated, user: user);
    await pump(tester, auth: signedIn, onboarding: ready());
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    authStates.add(signedIn.copyWith(isSigningOut: true));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(
      tester.state<NavigatorState>(find.byType(Navigator).first),
      same(navigator),
    );
    authStates.add(signedIn.copyWith(failure: AuthBloc.signOutFailure));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(
      tester.state<NavigatorState>(find.byType(Navigator).first),
      same(navigator),
    );
    expect(
      find.text('Sign-out failed. You’re still signed in.'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(SnackBarAction, 'Retry'));
    await tester.pump();
    verify(() => authBloc.add(const AuthSignOutRequested(uid: 'uid-1')))
        .called(1);
  });

  testWidgets('sign-out clears the snackbars: no stale Undo into the next '
      'session (W2-14 L-5)', (tester) async {
    await pump(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: ready(),
    );
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
        .showSnackBar(
          SnackBar(
            content: const Text('Removed from Saved'),
            action: SnackBarAction(label: 'Undo', onPressed: () {}),
          ),
        );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Undo'), findsOneWidget);

    authStates.add(const AuthState(status: AuthStatus.unauthenticated));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Removed from Saved'), findsNothing);
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('a signed-out re-emit (a failure shown then dismissed) keeps '
      'the snackbar: no wipe without a sign-out', (tester) async {
    await pump(tester, onboarding: ready());
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
        .showSnackBar(const SnackBar(content: Text('Incorrect email')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Incorrect email'), findsOneWidget);

    // AuthScreen dismisses the failure right after showing it: the status
    // stays unauthenticated, nobody signed out.
    authStates.add(const AuthState(status: AuthStatus.unauthenticated));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Incorrect email'), findsOneWidget);
  });

  testWidgets('a foreground push bumps the badge outside the list', (
    tester,
  ) async {
    await pump(tester, onboarding: ready(flags: {'notifications'}, unread: 4));
    await tester.pump();

    messaging.foreground.add(const PushMessage(type: 'like'));
    await tester.pump();

    expect(badge.state, 5);
  });

  testWidgets('a foreground push while the list is open does not bump the '
      'badge (the list refreshes and marks seen itself)', (tester) async {
    when(() => notifications.cached())
        .thenAnswer((_) async => snapshotOfNotifs([notif('a', minutesAgo: 1)]));
    when(() => notifications.sinceRefresh).thenReturn(const Duration());
    when(() => notifications.sinceRefreshAttempt).thenReturn(const Duration());
    when(() => notifications.rateLimitedFor()).thenReturn(null);
    when(() => notifications.markSeen(any())).thenAnswer((_) async => null);
    await pump(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: ready(flags: {'notifications'}, unread: 0),
    );
    final router = GoRouter.of(tester.element(find.byType(Navigator).first));

    router.go(AppRouter.notificationsPath);
    await tester.pump();
    await tester.pump();
    expect(
      router.routeInformationProvider.value.uri.path,
      AppRouter.notificationsPath,
    );

    messaging.foreground.add(const PushMessage(type: 'like'));
    await tester.pump();

    expect(badge.state, 0);
  });

  group('appearance (W0-8)', () {
    ThemeMode themeMode(WidgetTester tester) =>
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;

    // The drift read completes on the real event loop, not in fake async.
    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }

    testWidgets('follows the system theme by default', (tester) async {
      await pump(tester, onboarding: ready());
      await settle(tester);

      expect(themeMode(tester), ThemeMode.system);
    });

    testWidgets('applies the choice saved on the device at start', (
      tester,
    ) async {
      await tester.runAsync(
        () => database.writeSetting(DatabaseThemeModeStore.key, 'dark'),
      );
      await pump(tester, onboarding: ready());
      await settle(tester);

      expect(themeMode(tester), ThemeMode.dark);
    });

    testWidgets('choosing a mode switches the whole app at once', (
      tester,
    ) async {
      await pump(tester, onboarding: ready());
      await settle(tester);
      final cubit = BlocProvider.of<ThemeModeCubit>(
        tester.element(find.byType(MaterialApp)),
      );

      await cubit.select(ThemeMode.light);
      await tester.pump();

      expect(themeMode(tester), ThemeMode.light);
    });

    testWidgets('the app theme is pearl light / navy dark (ADR-0033)', (
      tester,
    ) async {
      await pump(tester, onboarding: ready());
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));

      expect(app.theme!.colorScheme.surface, AppPalette.pearl);
      expect(app.darkTheme!.colorScheme.surface, AppPalette.darkSurface);
    });
  });

  group('the explore feed repository', () {
    testWidgets('is provided below the app when one is given', (tester) async {
      final feed = FakeExploreFeedRepository();
      await pump(tester, onboarding: ready(), exploreFeedRepository: feed);

      expect(
        tester.element(find.byType(MaterialApp)).read<ExploreFeedRepository>(),
        same(feed),
      );
    });

    testWidgets('is absent when none is given', (tester) async {
      await pump(tester, onboarding: ready());

      expect(
        () => tester
            .element(find.byType(MaterialApp))
            .read<ExploreFeedRepository>(),
        throwsA(isA<ProviderNotFoundException>()),
      );
    });
  });
}
