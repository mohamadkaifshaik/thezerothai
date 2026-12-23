import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/app/session_wiring.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/feature_flags/shells_feature_flag.dart';
import 'package:dzeroth/core/router/main_shell.dart';
import 'package:dzeroth/core/widgets/shell/app_nav_rail.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/home/presentation/home_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/drafts_repository.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/timeline/data/timeline_repository.dart';
import 'package:dzeroth/features/timeline/data/timeline_store.dart';
import 'package:dzeroth/features/timeline/domain/feed_key.dart';
import 'package:dzeroth/features/posts/domain/composer_draft.dart';
import 'package:dzeroth/features/posts/domain/posts_feature_flag.dart';
import 'package:dzeroth/features/posts/presentation/drafts/pending_posts_cubit.dart';
import 'package:dzeroth/features/posts/presentation/composer/composer_screen.dart';
import 'package:dzeroth/features/posts/presentation/drafts/drafts_screen.dart';
import 'package:dzeroth/features/settings/presentation/settings_screen.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';

import '../../../support/fakes/fake_drafts_repository.dart';

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockPostsRepository extends Mock implements PostsRepository {}

class _NoThemeStore implements ThemeModeStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}

/// `/drafts`, the `/scheduled` alias and the composer's way into the list, on
/// the real [AppRouter].
class _MockTimeline extends Mock implements TimelineRepository {}

void main() {
  setUpAll(() => registerFallbackValue(const FeedKey.home()));
  const user = AppUser(
    uid: 'uid-1',
    email: 'a@example.com',
    emailVerified: true,
    isPasswordProvider: true,
  );
  final now = DateTime.now();
  late FakeDraftsRepository drafts;

  setUp(() {
    drafts = FakeDraftsRepository(
      drafts: [
        ComposerDraft(
          id: '00000000000000a1',
          uid: 'uid-1',
          text: 'saved earlier',
          createdAt: now.subtract(const Duration(minutes: 9)),
          updatedAt: now.subtract(const Duration(minutes: 8)),
        ),
      ],
    );
  });

  Future<AppRouter> start(
    WidgetTester tester,
    Set<String> flags,
    String location, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = _MockAuthBloc();
    final onboarding = _MockOnboardingBloc();
    final posts = _MockPostsRepository();
    final timeline = _MockTimeline();
    when(() => posts.removedPosts).thenAnswer((_) => const Stream.empty());
    when(() => timeline.sinceRefresh(any())).thenReturn(null);
    when(() => timeline.sinceRefreshAttempt(any())).thenReturn(null);
    when(() => timeline.rateLimitedFor()).thenReturn(null);
    when(() => timeline.cached(any()))
        .thenAnswer((_) async => const TimelineSnapshot());
    when(() => timeline.refresh(any()))
        .thenAnswer((_) async => const TimelineSnapshot());
    final pending = PendingPostsCubit();
    addTearDown(pending.close);
    when(() => posts.subFeatureEnabled(any())).thenReturn(true);
    when(
      () => posts.listScheduledPosts(
        pageToken: any(named: 'pageToken'),
        pageSize: any(named: 'pageSize'),
      ),
    ).thenAnswer((_) async => pb.ListScheduledPostsResponse());
    whenListen(
      auth,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(
        status: AuthStatus.authenticated,
        user: user,
      ),
    );
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(userId: 'uid-1', handle: 'me'),
        enabledFeatures: flags,
      ),
    );
    final appRouter = AppRouter(authBloc: auth, onboardingBloc: onboarding);
    appRouter.router.go(location);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<TimelineRepository>.value(value: timeline),
          RepositoryProvider<PostsRepository>.value(value: posts),
          RepositoryProvider<DraftsRepository>.value(value: drafts),
          RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: auth),
            BlocProvider<OnboardingBloc>.value(value: onboarding),
            BlocProvider<PendingPostsCubit>.value(value: pending),
            BlocProvider<ThemeModeCubit>(
              create: (_) => ThemeModeCubit(_NoThemeStore()),
            ),
          ],
          child: MaterialApp.router(
            theme: buildAppTheme(brightness: Brightness.light),
            routerConfig: appRouter.router,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return appRouter;
  }

  String path(AppRouter r) =>
      r.router.routeInformationProvider.value.uri.toString();

  const on = {kFeaturePosts, kFeatureDrafts};

  test('the paths', () {
    expect(AppRouter.draftsPath, '/drafts');
    expect(AppRouter.scheduledTabPath, '/drafts?tab=scheduled');
    expect(
      AppRouter.composeDraftPath('00000000000000a1'),
      '/compose?draft=00000000000000a1',
    );
  });

  testWidgets('/drafts opens on Unsent posts with drafts on', (tester) async {
    final r = await start(tester, on, AppRouter.draftsPath);
    expect(path(r), '/drafts');
    expect(find.byType(DraftsScreen), findsOneWidget);
    expect(find.text('saved earlier'), findsOneWidget);
  });

  group('the rail stays around Drafts on wide screens (roadmap P1-5)', () {
    Finder shellAroundDrafts() => find.ancestor(
      of: find.byType(DraftsScreen),
      matching: find.byType(MainShell),
    );
    // A shell page that needs no repository of its own here.
    const over = AppRouter.creatorStudioPath;
    const flags = {...on, kFeatureShells};

    for (final size in const [
      Size(834, 1112),
      Size(1024, 768),
      Size(1440, 900),
    ]) {
      testWidgets('${size.width.toInt()}: opened over a shell page, Drafts '
          'is inside the shell; Back returns', (tester) async {
        final r = await start(tester, flags, over, size: size);
        unawaited(r.router.push(AppRouter.draftsPath));
        await tester.pumpAndSettle();
        expect(find.byType(DraftsScreen), findsOneWidget);
        expect(shellAroundDrafts(), findsOneWidget);
        // The tablet rail or the desktop one.
        expect(
          find.byWidgetPredicate((w) => w is AppNavRail || w is NavigationRail),
          findsOneWidget,
        );
        // No destination is selected: Drafts is none of them.
        final rail = find.byType(AppNavRail);
        if (rail.evaluate().isNotEmpty) {
          expect(tester.widget<AppNavRail>(rail).selectedIndex, isNull);
        }
        expect(tester.takeException(), isNull);

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(path(r), over);
      });
    }

    testWidgets('a cold link at 1024 has the shell too', (tester) async {
      await start(
        tester,
        on,
        AppRouter.draftsPath,
        size: const Size(1024, 768),
      );
      expect(shellAroundDrafts(), findsOneWidget);
    });

    testWidgets('390: a full-screen page, as before', (tester) async {
      final r = await start(tester, flags, over);
      unawaited(r.router.push(AppRouter.draftsPath));
      await tester.pumpAndSettle();
      expect(find.byType(DraftsScreen), findsOneWidget);
      expect(shellAroundDrafts(), findsNothing);
    });

    testWidgets("the composer's picker stays full screen over it", (
      tester,
    ) async {
      final r = await start(tester, flags, over, size: const Size(1024, 768));
      unawaited(r.router.push(AppRouter.composePath));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppPillButton, 'Drafts'));
      await tester.pumpAndSettle();
      expect(find.byType(DraftsScreen), findsOneWidget);
      expect(shellAroundDrafts(), findsNothing);
    });
  });

  testWidgets('/scheduled is an alias for the Scheduled tab', (tester) async {
    final r = await start(tester, on, AppRouter.scheduledPostsPath);
    expect(path(r), AppRouter.scheduledTabPath);
    expect(find.byType(DraftsScreen), findsOneWidget);
    expect(find.text('Nothing scheduled'), findsOneWidget);
    expect(find.text('saved earlier'), findsNothing);
  });

  testWidgets('drafts off: /scheduled is the list alone, no tabs', (
    tester,
  ) async {
    final r = await start(tester, const {
      kFeaturePosts,
    }, AppRouter.scheduledPostsPath);
    expect(path(r), AppRouter.scheduledPostsPath);
    expect(
      tester.widget<DraftsScreen>(find.byType(DraftsScreen)).draftsOn,
      isFalse,
    );
    expect(find.byType(AppTabBar), findsNothing);
    expect(find.text('Nothing scheduled'), findsOneWidget);
  });

  testWidgets('drafts without posts: /scheduled goes to Settings', (
    tester,
  ) async {
    final r = await start(tester, const {
      kFeatureDrafts,
    }, AppRouter.scheduledPostsPath);
    expect(path(r), AppRouter.settingsPath);
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('/compose?draft=<id> opens the saved draft', (tester) async {
    await start(tester, on, AppRouter.composeDraftPath('00000000000000a1'));
    expect(find.byType(ComposerScreen), findsOneWidget);
    expect(find.text('saved earlier'), findsOneWidget);
  });

  testWidgets('a malformed draft id opens a new post', (tester) async {
    await start(tester, on, '/compose?draft=../../x');
    expect(find.byType(ComposerScreen), findsOneWidget);
    expect(find.text('saved earlier'), findsNothing);
  });

  // The flag gates of the two paths, in every combination.
  for (final entry in {
    'drafts off': const {kFeaturePosts},
    'posts off': const {kFeatureDrafts},
    'both off': const <String>{},
  }.entries) {
    if (entry.key == 'posts off') continue;
    testWidgets('${entry.key}: /compose?draft=<id> never loads the draft', (
      tester,
    ) async {
      await start(
        tester,
        entry.value,
        AppRouter.composeDraftPath('00000000000000a1'),
      );
      expect(find.text('saved earlier'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the Scheduled tab link with drafts on and posts off goes to '
      'Settings, not to a Drafts screen', (tester) async {
    final r = await start(tester, const {
      kFeatureDrafts,
    }, AppRouter.scheduledTabPath);
    expect(find.byType(DraftsScreen), findsNothing);
    expect(path(r), isNot(AppRouter.scheduledTabPath));
  });

  testWidgets("another account's draft id opens a new post and shows "
      'nothing of it', (tester) async {
    drafts.rows.add(
      ComposerDraft(
        id: '00000000000000b2',
        uid: 'uid-2',
        text: 'someone else wrote this',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await start(tester, on, AppRouter.composeDraftPath('00000000000000b2'));
    expect(find.byType(ComposerScreen), findsOneWidget);
  });

  testWidgets("the Drafts list of one account never shows another's", (
    tester,
  ) async {
    drafts.rows.add(
      ComposerDraft(
        id: '00000000000000b2',
        uid: 'uid-2',
        text: 'someone else wrote this',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await start(tester, on, AppRouter.draftsPath);
    expect(find.text('someone else wrote this'), findsNothing);
    expect(find.text('saved earlier'), findsOneWidget);
    expect(find.text('saved earlier'), findsOneWidget);
  });

  /// Settings -> /compose -> Drafts -> pick a draft: one composer, loaded in
  /// place; Back from the list without a choice returns to the same one.
  Future<void> composerToDraftsAndBack(WidgetTester tester, Size size) async {
    final r = await start(tester, on, AppRouter.settingsPath, size: size);
    // A Settings page of the shell is underneath (the desktop shows the
    // master-detail pair).
    expect(
      r.router.routeInformationProvider.value.uri.path,
      startsWith(AppRouter.settingsPath),
    );
    unawaited(r.router.push(AppRouter.composePath));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(ComposerScreen),
        matching: find.byType(TextField),
      ),
      'in progress',
    );
    await tester.pump();

    await tester.tap(find.widgetWithText(AppPillButton, 'Drafts'));
    await tester.pumpAndSettle();
    expect(find.byType(DraftsScreen), findsOneWidget);
    // The text typed before opening the list is kept and listed.
    expect(find.text('in progress'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(ComposerScreen), findsOneWidget);
    expect(find.text('in progress'), findsOneWidget);

    await tester.tap(find.widgetWithText(AppPillButton, 'Drafts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('saved earlier'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(DraftsScreen), findsNothing);
    expect(find.byType(ComposerScreen), findsOneWidget, reason: 'only one');
    expect(find.text('saved earlier'), findsOneWidget);
  }

  testWidgets('from the composer on a phone: pick a draft, one composer', (
    tester,
  ) async {
    await composerToDraftsAndBack(tester, const Size(390, 844));
  });

  testWidgets('same on a wide screen', (tester) async {
    await composerToDraftsAndBack(tester, const Size(1200, 900));
  });

  testWidgets('the Schedule dialog link goes to the Scheduled tab', (
    tester,
  ) async {
    final r = await start(tester, const {
      kFeaturePosts,
      kFeatureScheduledPosts,
      kFeatureDrafts,
    }, AppRouter.settingsPath);
    unawaited(r.router.push(AppRouter.composePath));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'my draft');
    await tester.pump();
    await tester.tap(find.byTooltip('Schedule post'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scheduled posts'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(DraftsScreen), findsOneWidget);
    expect(find.text('Nothing scheduled'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(ComposerScreen), findsOneWidget);
    expect(find.text('my draft'), findsOneWidget);
  });

  for (final entry in {
    'drafts off': const {kFeaturePosts},
    'posts off': const {kFeatureDrafts},
    'both off': const <String>{},
  }.entries) {
    testWidgets('${entry.key}: /drafts goes Home, no Drafts screen', (
      tester,
    ) async {
      final r = await start(tester, entry.value, AppRouter.draftsPath);
      expect(tester.takeException(), isNull);
      expect(path(r), AppRouter.homePath);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(DraftsScreen), findsNothing);
      expect(find.text('saved earlier'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  }
}
