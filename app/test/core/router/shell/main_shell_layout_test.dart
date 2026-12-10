import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/feature_flags/ui_shell_feature_flag.dart';
import 'package:dzeroth/core/router/main_shell.dart';
import 'package:dzeroth/core/widgets/shell/home_retap_signal.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/core/widgets/states/app_account_chip.dart';
import 'package:dzeroth/core/widgets/shell/app_bottom_bar.dart';
import 'package:dzeroth/core/widgets/shell/app_drawer.dart';
import 'package:dzeroth/core/widgets/shell/app_nav_rail.dart';
import 'package:dzeroth/core/widgets/shell/app_top_bar.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/bloc/suggestions_cubit.dart';
import 'package:dzeroth/features/graph/presentation/widgets/user_list_row.dart';
import 'package:dzeroth/features/graph/presentation/widgets/who_to_follow_card.dart';
import 'package:dzeroth/features/messages/presentation/bloc/messages_badge_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/unread_badge_cubit.dart';
import 'package:dzeroth/features/search/data/recent_searches_store.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/onboarding/presentation/widgets/account_refresh_banner.dart';
import 'package:dzeroth/features/settings/presentation/settings_screen.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/widgets/primitives/display/app_badge.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_menu_item_row.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_side_column.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import '../../../support/helpers/ui_tooltip_finder.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/helpers/contrast.dart';
import '../../../support/helpers/dz_finders.dart';
import '../../../support/fakes/fake_search_repository.dart';
import '../../../support/helpers/geometry.dart';
import '../../../support/rigs/search_field_rig.dart';
import '../../../support/fixtures/suggestions_fixtures.dart';
import '../../../support/rigs/theme_harness.dart';

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MemoryThemeStore implements ThemeModeStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockGraph extends Mock implements GraphRepository {}

/// The shell's layout rules: which navigation, compose control and
/// drawer each width gets, and where each destination leads.
void main() {
  late _MockOnboardingBloc onboarding;
  late _MockAuthBloc auth;

  setUpAll(() {
    registerFallbackValue(const AuthSignOutRequested());
    registerFallbackValue(const OnboardingUserSignedOut());
  });

  setUp(() {
    onboarding = _MockOnboardingBloc();
    auth = _MockAuthBloc();
    whenListen(
      auth,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(status: AuthStatus.authenticated),
    );
  });

  Future<void> pump(
    WidgetTester tester, {
    String location = '/home',
    double width = 360,
    Set<String> flags = const {'posts', 'notifications'},
    UnreadBadgeCubit? badge,
    bool profile = true,
    bool newShell = true,
    SuggestionsCubit? suggestions,
    Widget? body,
    Brightness brightness = Brightness.light,
    double textScale = 1,
    bool refreshFailed = false,
    double height = 900,
    int pendingFollowRequests = 0,
    GraphRepository? graph,
    EdgeInsets padding = EdgeInsets.zero,
    HomeRetapSignal? retap,
  }) async {
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        refreshFailed: refreshFailed,
        pendingFollowRequestCount: pendingFollowRequests,
        enabledFeatures: {...flags, if (newShell) kFeatureUiShell},
        profile: profile
            ? identity.Profile(
                userId: 'u-alice',
                handle: 'alice',
                displayName: 'Alice A',
              )
            : null,
      ),
    );
    Widget page(String path, String text, {Uri? uri}) => MainShell(
      location: path,
      uri: uri,
      child: Scaffold(
        appBar: const AppTopBar(title: 'Page'),
        body: body ?? Center(child: Text(text)),
      ),
    );
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: '/home',
          builder: (context, state) => page('/home', 'home body'),
        ),
        GoRoute(
          path: '/notifications',
          builder: (context, state) =>
              page('/notifications', 'notifications body'),
        ),
        GoRoute(
          path: '/lists',
          builder: (context, state) => page('/lists', 'lists body'),
        ),
        GoRoute(
          path: '/communities',
          builder: (context, state) => page('/communities', 'communities body'),
        ),
        GoRoute(
          path: '/plans',
          builder: (context, state) => page('/plans', 'plans body'),
        ),
        GoRoute(
          path: '/rankings',
          builder: (context, state) => page('/rankings', 'rankings body'),
        ),
        GoRoute(
          path: '/bookmarks',
          builder: (context, state) => page('/bookmarks', 'bookmarks body'),
        ),
        GoRoute(
          path: '/profile/:handle',
          builder: (context, state) => page(
            '/profile/${state.pathParameters['handle']}',
            'profile body',
          ),
        ),
        GoRoute(
          path: '/u/:handle',
          builder: (context, state) =>
              page('/u/${state.pathParameters['handle']}', 'user body'),
        ),
        GoRoute(
          path: '/settings',
          builder: (context, state) =>
              page('/settings', 'settings body', uri: state.uri),
        ),
        GoRoute(
          path: '/settings/blocked',
          builder: (context, state) =>
              page('/settings/blocked', 'blocked body'),
        ),
        GoRoute(
          path: '/settings/handle',
          builder: (context, state) => page('/settings/handle', 'handle body'),
        ),
        GoRoute(
          path: '/compose',
          builder: (context, state) => const Text('compose page'),
        ),
      ],
    );
    // The shell reads the cubit whenever the notifications flag is on.
    final effectiveBadge = badge ?? UnreadBadgeCubit(0);
    if (badge == null) addTearDown(effectiveBadge.close);
    final messagesBadge = MessagesBadgeCubit();
    addTearDown(messagesBadge.close);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, height);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<OnboardingBloc>.value(value: onboarding),
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<UnreadBadgeCubit>.value(value: effectiveBadge),
          BlocProvider<MessagesBadgeCubit>.value(value: messagesBadge),
          if (suggestions != null)
            BlocProvider<SuggestionsCubit>.value(value: suggestions),
          BlocProvider<ThemeModeCubit>(
            create: (_) => ThemeModeCubit(_MemoryThemeStore()),
          ),
        ],
        child: MultiRepositoryProvider(
          providers: [
            if (retap != null)
              RepositoryProvider<HomeRetapSignal>.value(value: retap),
            RepositoryProvider<GraphRepository>.value(
              value: graph ?? _MockGraph(),
            ),
            // The side column's search pill (Explore on, 1200dp and up).
            RepositoryProvider<SearchRepository>.value(
              value: FakeSearchRepository(),
            ),
            RepositoryProvider<RecentSearchesStore>.value(
              value: FakeRecentSearchesStore(),
            ),
          ],
          child: MaterialApp.router(
            theme: buildAppTheme(brightness: brightness),
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
                padding: padding,
                viewPadding: padding,
              ),
              child: child!,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('Home destination tapped again', () {
    testWidgets('on Home: tells the feed, does not navigate', (tester) async {
      final retap = HomeRetapSignal();
      addTearDown(retap.dispose);
      var fired = 0;
      retap.addListener(() => fired++);
      await pump(tester, retap: retap);

      await tester.tap(find.byUiTooltip('Home'));
      await tester.pumpAndSettle();

      expect(fired, 1);
      expect(find.text('home body'), findsOneWidget);
    });

    testWidgets('from another tab: goes Home, no signal', (tester) async {
      final retap = HomeRetapSignal();
      addTearDown(retap.dispose);
      var fired = 0;
      retap.addListener(() => fired++);
      await pump(tester, retap: retap, location: '/rankings');

      await tester.tap(find.byUiTooltip('Home'));
      await tester.pumpAndSettle();

      expect(fired, 0);
      expect(find.text('home body'), findsOneWidget);
    });

    testWidgets('the rail (tablet) does the same', (tester) async {
      final retap = HomeRetapSignal();
      addTearDown(retap.dispose);
      var fired = 0;
      retap.addListener(() => fired++);
      await pump(
        tester,
        retap: retap,
        width: 834,
        height: 1194,
        flags: {'posts', kFeatureUiTablet},
      );

      await tester.tap(
        find.descendant(
          of: find.byType(AppNavRail),
          matching: find.text('Home'),
        ),
      );
      await tester.pumpAndSettle();

      expect(fired, 1);
    });
  });

  group('account refresh banner (A10)', () {
    testWidgets('a failed refresh behind a cached profile shows a '
        'non-blocking Retry over the page', (tester) async {
      await pump(tester, refreshFailed: true);

      expect(find.text(kAccountRefreshFailedMessage), findsOneWidget);
      // The page stays usable underneath.
      expect(find.text('home body'), findsOneWidget);
      expect(find.byType(AppBottomBar), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pump();
      verify(() => onboarding.add(any(that: isA<OnboardingRefreshRequested>())))
          .called(1);
    });

    testWidgets('no banner after a successful refresh', (tester) async {
      await pump(tester);

      expect(find.text(kAccountRefreshFailedMessage), findsNothing);
      expect(find.text('Retry'), findsNothing);
    });
  });

  group('ui_shell flag off (legacy chrome)', () {
    testWidgets('phone: four destinations incl. Settings, no drawer, FAB on '
        'Home', (tester) async {
      await pump(tester, newShell: false);

      expect(find.byType(AppBottomBar), findsOneWidget);
      expect(byNavIcon(Icons.settings_outlined), findsOneWidget);
      expect(find.byType(AppDrawer), findsNothing);
      expect(find.byUiTooltip('New post'), findsOneWidget);
    });

    testWidgets('phone: the docked 56dp icon bar, never the floating pill; '
        'the badge keeps its digits and the FAB its 56dp', (tester) async {
      final badge = UnreadBadgeCubit(7);
      addTearDown(badge.close);
      await pump(tester, newShell: false, badge: badge);

      expect(find.byType(AppFloatingBottomBar), findsNothing);
      final bar = tester.getRect(find.byType(AppBottomBar));
      expect(bar, const Rect.fromLTRB(0, 900 - 56, 360, 900));
      // No labels, no tooltips on the cells.
      expect(
        find.descendant(
          of: find.byType(AppBottomBar),
          matching: find.byType(Text),
        ),
        findsOneWidget,
      );
      expect(find.text('7'), findsOneWidget);
      expect(find.byType(AppUnreadDot), findsNothing);
      expectSize(
        tester,
        find.byType(FloatingActionButton),
        width: 56,
        height: 56,
        tolerance: 0,
      );
      // The FAB sits above the docked bar with the Material margin.
      expect(
        tester.getRect(find.byType(FloatingActionButton)).bottom,
        900 - 56 - 16,
      );
    });

    testWidgets('Settings opens without the bottom bar', (tester) async {
      await pump(tester, location: '/settings', newShell: false);

      expect(find.byType(AppBottomBar), findsNothing);
      expect(find.text('settings body'), findsOneWidget);
      expect(find.byUiTooltip('New post'), findsNothing);
    });

    testWidgets('tapping Settings goes to /settings', (tester) async {
      await pump(tester, newShell: false);

      await tester.tap(byNavIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();

      expect(find.byType(AppBottomBar), findsNothing);
      expect(find.text('settings body'), findsOneWidget);
    });

    testWidgets('wide: no account chip', (tester) async {
      await pump(tester, width: 1300, newShell: false);

      expect(find.byType(AppAccountChip), findsNothing);
      expect(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: byNavIcon(Icons.settings_outlined),
        ),
        findsOneWidget,
      );
    });
  });

  group('phone (360dp)', () {
    testWidgets('bottom bar with Home, Plans and Rankings only: no '
        'Profile, no Settings', (tester) async {
      await pump(tester);

      expect(find.byType(AppBottomBar), findsOneWidget);
      expect(byNavIcon(Icons.home), findsOneWidget);
      expect(byNavIcon(Icons.track_changes), findsOneWidget);
      expect(byNavIcon(Icons.emoji_events_outlined), findsOneWidget);
      // The only person glyph left is the avatar fallback in the top bar.
      expect(
        find.descendant(
          of: find.byType(AppBottomBar),
          matching: byNavIcon(Icons.person_outline),
        ),
        findsNothing,
      );
      expect(byNavIcon(Icons.settings_outlined), findsNothing);
      expect(byNavIcon(Icons.settings), findsNothing);
    });

    testWidgets('Notifications is absent with its flag off', (tester) async {
      await pump(tester, flags: {'posts'});

      expect(byNavIcon(Icons.notifications_none), findsNothing);
    });

    testWidgets('the selected tab follows the location', (tester) async {
      await pump(tester, location: '/rankings');
      expect(byNavIcon(Icons.emoji_events), findsOneWidget);
      expect(byNavIcon(Icons.home), findsNothing);

      // Profile is not in the phone bar: no cell is selected on it.
      await pump(tester, location: '/profile/alice');
      expect(byNavIcon(Icons.person), findsNothing);
      expect(byNavIcon(Icons.home), findsNothing);
      expect(byNavIcon(Icons.emoji_events), findsNothing);
    });

    testWidgets('Settings uses the full phone viewport', (tester) async {
      await pump(tester, location: '/settings');

      expect(byNavIcon(Icons.home), findsNothing);
      expect(byNavIcon(Icons.notifications), findsNothing);
      expect(byNavIcon(Icons.person), findsNothing);
      expect(find.byType(AppBottomBar), findsNothing);
    });

    testWidgets('tapping the tabs navigates', (tester) async {
      await pump(tester);

      await tester.tap(byNavIcon(Icons.emoji_events_outlined));
      await tester.pumpAndSettle();
      expect(find.text('rankings body'), findsOneWidget);

      await tester.tap(byNavIcon(Icons.home_outlined));
      await tester.pumpAndSettle();
      expect(find.text('home body'), findsOneWidget);
    });

    testWidgets('the drawer carries the secondaries: Profile, Lists, '
        'Communities, History', (tester) async {
      await pump(
        tester,
        flags: const {'posts', 'lists', 'communities', 'bookmarks'},
      );
      await tester.tap(find.bySemanticsLabel('Open account menu'));
      await tester.pumpAndSettle();

      final drawer = find.byType(AppDrawer);
      for (final label in ['Profile', 'Lists', 'Communities', 'History']) {
        expect(
          find.descendant(of: drawer, matching: find.text(label)),
          findsOneWidget,
          reason: label,
        );
      }
    });

    testWidgets('Profile is reached through the drawer, not the bar', (
      tester,
    ) async {
      await pump(tester);

      await tester.tap(find.bySemanticsLabel('Open account menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();

      expect(find.text('profile body'), findsOneWidget);
      expect(find.byType(AppDrawer), findsNothing);
    });

    testWidgets('on the rail, Profile goes home when there is no profile '
        'yet', (tester) async {
      await pump(tester, width: 800, profile: false);

      await tester.tap(
        find.descendant(
          of: find.byType(AppNavRail),
          matching: byNavIcon(Icons.person_outline),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('home body'), findsOneWidget);
    });

    testWidgets('unread activity does not add Notifications to the phone bar, '
        'and shows on the rail', (tester) async {
      final handle = tester.ensureSemantics();
      final badge = UnreadBadgeCubit(7);
      addTearDown(badge.close);
      await pump(tester, badge: badge);

      expect(
        find.descendant(
          of: find.byType(AppBottomBar),
          matching: find.byType(AppUnreadDot),
        ),
        findsNothing,
      );
      expect(find.text('7'), findsNothing);

      await pump(tester, width: 1400, badge: badge);
      expect(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text('7'),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('the bar is the floating pill, icon-only; Notifications is '
        'spoken in full', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);

      expect(find.byType(AppFloatingBottomBar), findsOneWidget);
      final pill = tester.getRect(
        find.descendant(
          of: find.byType(AppFloatingBottomBar),
          matching: find.byType(Material),
        ),
      );
      expect(pill, const Rect.fromLTRB(16, 900 - 14 - 64, 344, 900 - 14));
      // Two cells (Home, Notifications), icons only.
      final bar = find.byType(AppBottomBar);
      expect(
        find.descendant(of: bar, matching: find.text('Home')),
        findsNothing,
      );
      expect(find.byUiTooltip('Home'), findsOneWidget);
      expect(
        find.descendant(of: bar, matching: find.text('Rankings')),
        findsNothing,
      );
      expect(find.bySemanticsLabel('Rankings'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('x2.0: the bar is icon-only with tooltips', (tester) async {
      await pump(tester, textScale: 2);

      expect(find.byUiTooltip('Rankings'), findsOneWidget);
      expect(find.byUiTooltip('Home'), findsOneWidget);
    });

    testWidgets('on the rail the destination is still "Notifications"', (
      tester,
    ) async {
      await pump(tester, width: 1400);

      expect(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text('Notifications'),
        ),
        findsOneWidget,
      );
    });

    group('compose button rule (D2)', () {
      testWidgets('shown on Home, and opens the composer', (tester) async {
        await pump(tester, location: '/home');
        expect(find.byType(FloatingActionButton), findsOneWidget);

        await tester.tap(find.byUiTooltip('New post'));
        await tester.pumpAndSettle();
        expect(find.text('compose page'), findsOneWidget);
      });

      testWidgets('hidden on Notifications and Settings', (tester) async {
        await pump(tester, location: '/notifications');
        expect(find.byType(FloatingActionButton), findsNothing);
        await pump(tester, location: '/settings');
        expect(find.byType(FloatingActionButton), findsNothing);
      });

      testWidgets('none on a profile (pages offer their own)', (tester) async {
        await pump(tester, location: '/profile/alice');
        expect(find.byType(FloatingActionButton), findsNothing);
      });

      testWidgets('none on Home with the posts flag off', (tester) async {
        await pump(tester, location: '/home', flags: {});
        expect(find.byType(FloatingActionButton), findsNothing);
      });
    });

    testWidgets('the avatar button in the top bar opens the drawer', (
      tester,
    ) async {
      await pump(tester);

      await tester.tap(find.bySemanticsLabel('Open account menu'));
      await tester.pumpAndSettle();

      expect(find.byType(AppDrawer), findsOneWidget);
      expect(find.text('Alice A'), findsOneWidget);
    });

    testWidgets('Settings is reachable from the drawer', (tester) async {
      await pump(tester);
      await tester.tap(find.bySemanticsLabel('Open account menu'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Settings and Privacy'));
      await tester.pumpAndSettle();

      expect(find.text('settings body'), findsOneWidget);
      expect(find.byType(AppDrawer), findsNothing);
    });
  });

  group('tablet (800dp)', () {
    testWidgets('icon rail, round compose button and the avatar chip', (
      tester,
    ) async {
      await pump(tester, width: 800);

      expect(find.byType(AppNavRail), findsOneWidget);
      expect(find.byType(AppBottomBar), findsNothing);
      expect(find.byUiTooltip('New post'), findsOneWidget);
      expect(find.byType(AppAccountChip), findsOneWidget);
      // The collapsed chip is the avatar alone.
      expect(find.text('@alice'), findsNothing);
      // No avatar button / drawer on wide layouts.
      expect(find.bySemanticsLabel('Open account menu'), findsNothing);
    });

    testWidgets('the compose control is on every page, Home included', (
      tester,
    ) async {
      await pump(tester, width: 800, location: '/home');
      expect(find.byUiTooltip('New post'), findsOneWidget);
      await pump(tester, width: 800, location: '/settings');
      expect(find.byUiTooltip('New post'), findsNothing);
    });
  });

  group('desktop (1400dp)', () {
    // The side column repeats the viewer's name and a Settings link, so the
    // rail and its chip menu are looked up on their own.
    Finder inRail(Finder f) =>
        find.descendant(of: find.byType(NavigationRail), matching: f);
    Finder menuItem(String label) => find.descendant(
      of: find.byWidgetPredicate((w) => w is PopupMenuItem),
      matching: find.text(label),
    );

    testWidgets('labelled rail, Post pill, account chip with name', (
      tester,
    ) async {
      await pump(tester, width: 1400);

      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.extended, isTrue);
      expect(find.text('Home'), findsOneWidget);
      expect(find.widgetWithText(AppPillButton, 'Post'), findsOneWidget);
      expect(inRail(find.text('Alice A')), findsOneWidget);
      expect(inRail(find.text('@alice')), findsOneWidget);
    });

    testWidgets('the chip menu offers Profile, Settings and Sign out', (
      tester,
    ) async {
      await pump(tester, width: 1400);

      await tester.tap(find.byType(AppAccountChip));
      await tester.pumpAndSettle();
      expect(menuItem('Profile'), findsOneWidget);
      expect(menuItem('Settings'), findsOneWidget);
      expect(menuItem('Sign out'), findsOneWidget);

      await tester.tap(menuItem('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Select a setting'), findsOneWidget);
    });

    testWidgets('Sign out in the chip menu dispatches the sign-out event', (
      tester,
    ) async {
      await pump(tester, width: 1400);

      await tester.tap(find.byType(AppAccountChip));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();

      verify(() => auth.add(const AuthSignOutRequested())).called(1);
    });

    testWidgets('the chip menu opens the profile', (tester) async {
      await pump(tester, width: 1400);

      await tester.tap(find.byType(AppAccountChip));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profile').last);
      await tester.pumpAndSettle();

      expect(find.text('profile body'), findsOneWidget);
    });

    testWidgets('no account chip without a profile', (tester) async {
      await pump(tester, width: 1400, profile: false);

      expect(find.byType(AppAccountChip), findsOneWidget);
      expect(find.text('Alice A'), findsNothing);
    });
  });

  group('side column (desktop)', () {
    testWidgets('absent below 1200dp', (tester) async {
      await pump(tester, width: 1199);
      expect(find.byType(AppSideColumn), findsNothing);
      expect(find.text('@alice'), findsNothing);
    });

    for (final width in [1200.0, 1280.0, 1440.0]) {
      testWidgets('present at ${width.toInt()}dp with the profile card and '
          'real links only', (tester) async {
        await pump(tester, width: width);
        expect(find.byType(AppSideColumn), findsOneWidget);
        expect(find.text('Alice A'), findsWidgets);
        expect(find.text('@alice'), findsWidgets);
        expect(
          find.descendant(
            of: find.byType(AppSideColumn),
            matching: find.text('Privacy Policy'),
          ),
          findsOneWidget,
        );
        // No placeholder for a feature that has no route.
        for (final text in [
          'Trends',
          'Who to follow',
          'Subscriptions',
          'Terms',
        ]) {
          expect(find.textContaining(text), findsNothing, reason: text);
        }
      });
    }

    testWidgets('the profile card opens the own profile', (tester) async {
      await pump(tester, width: 1280);
      await tester.tap(
        find.descendant(
          of: find.byType(AppSideColumn),
          matching: find.text('@alice'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('profile body'), findsOneWidget);
    });

    testWidgets('no loaded profile: no card, nothing fetched', (tester) async {
      await pump(tester, width: 1280, profile: false);
      expect(find.byType(AppSideColumn), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppSideColumn),
          matching: find.textContaining('@'),
        ),
        findsNothing,
      );
      verifyNever(() => onboarding.add(any()));
    });

    testWidgets('quick link Settings navigates to /settings', (tester) async {
      await pump(tester, width: 1280);
      await tester.tap(
        find.descendant(
          of: find.byType(AppSideColumn),
          matching: find.text('Settings'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Select a setting'), findsOneWidget);
    });
  });

  group('You might like (W3-19)', () {
    const flags = {'posts', 'graph', 'follow_suggestions'};
    late FakeSuggestionsRepository repo;
    late SuggestionsCubit cubit;

    setUp(() {
      repo = FakeSuggestionsRepository([
        for (var i = 1; i <= 5; i++) suggestedUser(i),
      ]);
      cubit = SuggestionsCubit(repository: repo);
    });

    tearDown(() => cubit.close());

    Finder inColumn(Finder finder) =>
        find.descendant(of: find.byType(AppSideColumn), matching: finder);

    testWidgets('1200dp, new shell, both flags: the card sits between the '
        'profile card and the quick links', (tester) async {
      await pump(tester, width: 1200, flags: flags, suggestions: cubit);

      expect(inColumn(find.text('You might like')), findsOneWidget);
      expect(inColumn(find.byType(UserListRow)), findsNWidgets(3));
      expect(find.text('Who to follow'), findsNothing);
      final profile = tester.getTopLeft(inColumn(find.text('@alice'))).dy;
      final card = tester.getTopLeft(inColumn(find.text('You might like'))).dy;
      final link = tester.getTopLeft(inColumn(find.text('Settings'))).dy;
      expect(profile, lessThan(card));
      expect(card, lessThan(link));
      expect(repo.calls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Show more opens all five inside the column', (tester) async {
      await pump(tester, width: 1280, flags: flags, suggestions: cubit);

      await tester.tap(inColumn(find.text('Show more')));
      await tester.pumpAndSettle();

      expect(inColumn(find.byType(UserListRow)), findsNWidgets(5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('without ui_shell the column shows no card and asks '
        'nothing', (tester) async {
      await pump(
        tester,
        width: 1280,
        flags: flags,
        newShell: false,
        suggestions: cubit,
      );

      expect(find.byType(AppSideColumn), findsOneWidget);
      expect(find.text('You might like'), findsNothing);
      expect(repo.calls, 0);
    });

    for (final missing in ['graph', 'follow_suggestions']) {
      testWidgets('without $missing the column shows no card and asks '
          'nothing', (tester) async {
        await pump(
          tester,
          width: 1280,
          flags: {...flags}..remove(missing),
          suggestions: cubit,
        );

        expect(find.text('You might like'), findsNothing);
        expect(repo.calls, 0);
      });
    }

    testWidgets('below 1200dp there is no column and nothing is asked', (
      tester,
    ) async {
      await pump(tester, width: 1199, flags: flags, suggestions: cubit);

      expect(find.byType(AppSideColumn), findsNothing);
      expect(find.text('You might like'), findsNothing);
      expect(repo.calls, 0);
    });

    testWidgets('no suggestions: the column is unchanged, no gap', (
      tester,
    ) async {
      repo.rows = const [];
      await pump(tester, width: 1280, flags: flags, suggestions: cubit);

      expect(find.text('You might like'), findsNothing);
      expect(inColumn(find.byType(WhoToFollowCard)), findsOneWidget);
      expect(tester.getSize(inColumn(find.byType(WhoToFollowCard))).height, 0);
    });

    testWidgets('a dismissal in the column is gone from the Home card too: '
        'one shared list', (tester) async {
      await pump(
        tester,
        width: 1280,
        flags: flags,
        suggestions: cubit,
        body: const SingleChildScrollView(child: WhoToFollowCard()),
      );
      expect(find.text('User 2'), findsNWidgets(2));

      await tester.tap(inColumn(find.byUiTooltip('Dismiss @user2')));
      await tester.pumpAndSettle();

      expect(find.text('User 2'), findsNothing);
      expect(find.text('Who to follow'), findsOneWidget);
      expect(find.text('You might like'), findsOneWidget);
    });

    // The card in the real right column at every cell of the matrix
    // (the column exists from 1200dp; below it nothing is drawn or asked).
    forEachThemeAndWidth(
      '1200dp: the card fits the column and its targets '
      'are 48dp',
      (tester, env) async {
        await pump(
          tester,
          width: env.size.width,
          flags: flags,
          suggestions: cubit,
          brightness: env.brightness,
          textScale: env.textScale,
        );

        expect(tester.takeException(), isNull);
        final column = tester.getRect(find.byType(AppSideColumn));
        final card = tester.getRect(inColumn(find.byType(WhoToFollowCard)));
        expect(card.left, greaterThanOrEqualTo(column.left));
        expect(card.right, lessThanOrEqualTo(column.right + 0.5));
        expect(inColumn(find.byType(UserListRow)), findsNWidgets(3));
        for (var i = 1; i <= 3; i++) {
          expectMinTarget(
            tester,
            inColumn(find.byUiTooltip('Dismiss @user$i')),
            reason: 'Dismiss @user$i',
          );
        }
        expectMinTarget(
          tester,
          inColumn(find.widgetWithText(TextButton, 'Show more')),
          reason: 'Show more',
        );
        await tester.tap(inColumn(find.text('Show more')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(inColumn(find.byType(UserListRow)), findsNWidgets(5));
      },
      widths: const [1200],
      textScales: kMatrixTextScalesLarge,
    );

    forEachThemeAndWidth(
      '360 and 600dp: no column, nothing asked, no '
      'overflow',
      (tester, env) async {
        await pump(
          tester,
          width: env.size.width,
          flags: flags,
          suggestions: cubit,
          brightness: env.brightness,
          textScale: env.textScale,
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(AppSideColumn), findsNothing);
        expect(find.text('You might like'), findsNothing);
        expect(repo.calls, 0);
      },
      widths: const [360, 600],
      textScales: kMatrixTextScalesLarge,
    );
  });

  group('Settings master-detail (W1-7)', () {
    // The pane's category rows (the desktop master); the flags only gate
    // which categories have rows.
    Finder inMaster(Finder finder) => find.descendant(
      of: find.byType(SettingsCategoriesPane),
      matching: finder,
    );

    testWidgets('>= 1200dp: the categories beside the Your account page', (
      tester,
    ) async {
      await pump(
        tester,
        width: 1400,
        location: '/settings',
        flags: {'posts', 'graph', 'profile_snapshot'},
      );

      expect(find.text('Select a setting'), findsNothing);
      expect(inMaster(find.text('Search settings')), findsOneWidget);
      expect(inMaster(find.text('Display')), findsOneWidget);
      final list = tester.getRect(inMaster(find.text('Display')));
      final detail = tester.getRect(find.text('PROFILE'));
      expect(list.right, lessThan(detail.left));
      expect(find.text('Edit profile'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('>= 1200dp: nothing in Your account, the placeholder beside '
        'the master', (tester) async {
      await pump(tester, width: 1400, location: '/settings');

      expect(find.text('Select a setting'), findsOneWidget);
      expect(inMaster(find.text('Display')), findsOneWidget);
      final list = tester.getRect(inMaster(find.text('Display')));
      final detail = tester.getRect(find.text('Select a setting'));
      expect(list.right, lessThan(detail.left));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a row opens its page in the detail pane, the master stays, '
        'its category is selected', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        width: 1400,
        location: '/settings',
        flags: {'posts', 'graph'},
      );

      await tester.tap(inMaster(find.text('Privacy & safety')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Blocked & Muted Accounts'));
      await tester.pumpAndSettle();

      expect(find.text('blocked body'), findsOneWidget);
      expect(inMaster(find.text('Display')), findsOneWidget);
      expect(find.text('Select a setting'), findsNothing);
      expect(
        tester.getSemantics(
          // "<label>", a new line, "<summary>".
          inMaster(find.bySemanticsLabel(RegExp(r'^Privacy & safety(\n|$)'))),
        ),
        isSemantics(isButton: true, isSelected: true),
      );
      handle.dispose();
    });

    testWidgets('a deep link opens the page with the master beside it', (
      tester,
    ) async {
      await pump(
        tester,
        width: 1400,
        location: '/settings/blocked',
        flags: {'posts', 'graph'},
      );

      expect(find.text('blocked body'), findsOneWidget);
      expect(inMaster(find.text('Display')), findsOneWidget);
    });

    testWidgets('< 1200dp: no master pane, the page is the page', (
      tester,
    ) async {
      await pump(tester, width: 1100, location: '/settings');

      expect(find.text('settings body'), findsOneWidget);
      expect(find.text('Select a setting'), findsNothing);
    });

    testWidgets('flag off: the page, never a master pane', (tester) async {
      await pump(tester, width: 1400, location: '/settings', newShell: false);

      expect(find.text('settings body'), findsOneWidget);
    });
  });

  group('Lists entry (W5-11)', () {
    for (final width in [600.0, 1300.0]) {
      testWidgets('${width.toInt()}dp: a rail destination that opens /lists', (
        tester,
      ) async {
        await pump(tester, width: width, flags: const {'lists'});

        final labels = width >= AppBreakpoints.desktop
            ? tester
                  .widget<NavigationRail>(find.byType(NavigationRail))
                  .destinations
                  .map(
                    (d) =>
                        ((d.label is Semantics
                                    ? (d.label as Semantics).child
                                    : d.label)
                                as Text)
                            .data,
                  )
                  .toList()
            : tester
                  .widget<AppNavRail>(find.byType(AppNavRail))
                  .destinations
                  .map((d) => d.label)
                  .toList();
        expect(labels, [
          'Home',
          'Plans',
          'Rankings',
          'Lists',
          'Profile',
          if (width < AppBreakpoints.desktop) 'More',
        ]);

        await tester.tap(byNavIcon(Icons.list_alt_outlined));
        await tester.pumpAndSettle();
        expect(find.text('lists body'), findsOneWidget);
        final selected = width >= AppBreakpoints.desktop
            ? tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex
            : tester.widget<AppNavRail>(find.byType(AppNavRail)).selectedIndex;
        expect(selected, 3);
      });
    }

    testWidgets('absent with lists off or ui_shell off; never in the phone '
        'bottom bar', (tester) async {
      for (final width in [360.0, 600.0, 1300.0]) {
        await pump(tester, width: width, flags: const {'posts'});
        expect(byNavIcon(Icons.list_alt_outlined), findsNothing);
        await pump(
          tester,
          width: width,
          flags: const {'lists'},
          newShell: false,
        );
        expect(byNavIcon(Icons.list_alt_outlined), findsNothing);
      }
      await pump(tester, flags: const {'lists'});
      expect(byNavIcon(Icons.list_alt_outlined), findsNothing);
    });
  });

  group('Communities entry (W5-31)', () {
    for (final width in [600.0, 1300.0]) {
      testWidgets('${width.toInt()}dp: a rail destination that opens '
          '/communities', (tester) async {
        await pump(tester, width: width, flags: const {'communities'});

        final labels = width >= AppBreakpoints.desktop
            ? tester
                  .widget<NavigationRail>(find.byType(NavigationRail))
                  .destinations
                  .map(
                    (d) =>
                        ((d.label is Semantics
                                    ? (d.label as Semantics).child
                                    : d.label)
                                as Text)
                            .data,
                  )
                  .toList()
            : tester
                  .widget<AppNavRail>(find.byType(AppNavRail))
                  .destinations
                  .map((d) => d.label)
                  .toList();
        expect(labels, [
          'Home',
          'Plans',
          'Rankings',
          'Communities',
          'Profile',
          if (width < AppBreakpoints.desktop) 'More',
        ]);

        await tester.tap(byNavIcon(Icons.groups_outlined));
        await tester.pumpAndSettle();
        expect(find.text('communities body'), findsOneWidget);
        final selected = width >= AppBreakpoints.desktop
            ? tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex
            : tester.widget<AppNavRail>(find.byType(AppNavRail)).selectedIndex;
        expect(selected, 3);
      });
    }

    testWidgets('absent with communities off or ui_shell off; never in the '
        'phone bottom bar', (tester) async {
      for (final width in [360.0, 600.0, 1300.0]) {
        await pump(tester, width: width, flags: const {'posts'});
        expect(byNavIcon(Icons.groups_outlined), findsNothing);
        await pump(
          tester,
          width: width,
          flags: const {'communities'},
          newShell: false,
        );
        expect(byNavIcon(Icons.groups_outlined), findsNothing);
      }
      await pump(tester, flags: const {'communities'});
      expect(byNavIcon(Icons.groups_outlined), findsNothing);
    });
  });

  group('Plans entry (always there, ADR-0034 section 4)', () {
    // The chrome that carries the destinations at this width.
    Finder chrome(double width) => find.byType(
      width < 600
          ? AppBottomBar
          : width < AppBreakpoints.desktop
          ? AppNavRail
          : NavigationRail,
    );

    for (final beacons in [true, false]) {
      final flags = {'communities', if (beacons) 'beacons'};
      for (final width in [600.0, 1300.0]) {
        testWidgets('${width.toInt()}dp, beacons ${beacons ? 'on' : 'off'}: '
            'a rail destination after Home that opens /plans', (tester) async {
          await pump(tester, width: width, flags: flags);

          final labels = width >= AppBreakpoints.desktop
              ? tester
                    .widget<NavigationRail>(find.byType(NavigationRail))
                    .destinations
                    .map(
                      (d) =>
                          ((d.label is Semantics
                                      ? (d.label as Semantics).child
                                      : d.label)
                                  as Text)
                              .data,
                    )
                    .toList()
              : tester
                    .widget<AppNavRail>(find.byType(AppNavRail))
                    .destinations
                    .map((d) => d.label)
                    .toList();
          expect(labels, [
          'Home',
          'Plans',
          'Rankings',
          'Communities',
          'Profile',
          if (width < AppBreakpoints.desktop) 'More',
        ]);

          await tester.tap(byNavIcon(Icons.track_changes));
          await tester.pumpAndSettle();
          expect(find.text('plans body'), findsOneWidget);
          // The Plans page selects the Plans tab (its filled icon shows).
          final selected = width >= AppBreakpoints.desktop
              ? tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex
              : tester.widget<AppNavRail>(find.byType(AppNavRail)).selectedIndex;
          expect(selected, 1);
          expect(byNavIcon(Icons.adjust), findsOneWidget);
        });
      }

      testWidgets('phone, beacons ${beacons ? 'on' : 'off'}: a bar cell that '
          'opens /plans', (tester) async {
        await pump(tester, flags: flags);

        await tester.tap(
          find.descendant(
            of: find.byType(AppBottomBar),
            matching: byNavIcon(Icons.track_changes),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('plans body'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AppBottomBar),
            matching: byNavIcon(Icons.adjust),
          ),
          findsOneWidget,
        );
      });
    }

    testWidgets('present with beacons off at 360, 834 and 1440, whatever '
        'else is on', (tester) async {
      for (final width in [360.0, 834.0, 1440.0]) {
        for (final flags in [
          const <String>{},
          const {'posts'},
          const {'posts', 'search', 'notifications', 'messaging'},
        ]) {
          await pump(tester, width: width, flags: flags);
          expect(
            find.descendant(
              of: chrome(width),
              matching: byNavIcon(Icons.track_changes),
            ),
            findsOneWidget,
            reason: '$flags at ${width}dp',
          );
        }
      }
    });

    testWidgets('legacy chrome (ui_shell off): no Plans destination, with '
        'beacons on or off', (tester) async {
      for (final width in [360.0, 600.0, 834.0, 1300.0, 1440.0]) {
        for (final flags in [
          const {'posts'},
          const {'posts', 'beacons'},
        ]) {
          await pump(tester, width: width, flags: flags, newShell: false);
          for (final icon in [
            Icons.track_changes,
            Icons.adjust,
            Icons.event_outlined,
            Icons.event,
          ]) {
            expect(
              byNavIcon(icon),
              findsNothing,
              reason: '$flags at ${width}dp',
            );
          }
          expect(find.text('Plans'), findsNothing);
        }
      }
    });

    testWidgets('legacy chrome on /plans: no cell is the Plans tab and the '
        'page shows', (tester) async {
      await pump(
        tester,
        location: '/plans',
        flags: const {'posts', 'notifications', 'beacons'},
        newShell: false,
      );

      expect(find.text('plans body'), findsOneWidget);
      expect(byNavIcon(Icons.adjust), findsNothing);
      expect(byNavIcon(Icons.track_changes), findsNothing);
    });
  });

  group('Bookmarks entry (W2-7)', () {
    const on = {'posts', 'bookmarks'};

    for (final width in [600.0, 1300.0]) {
      testWidgets('${width.toInt()}dp: a rail destination between Home and '
          'Profile that opens /bookmarks', (tester) async {
        await pump(tester, width: width, flags: on);

        final rail = find.byType(
          width >= AppBreakpoints.desktop ? NavigationRail : AppNavRail,
        );
        expect(
          find.descendant(of: rail, matching: byNavIcon(Icons.bookmark_border)),
          findsOneWidget,
        );
        final labels = width >= AppBreakpoints.desktop
            ? tester
                  .widget<NavigationRail>(rail)
                  .destinations
                  .map(
                    (d) =>
                        ((d.label is Semantics
                                    ? (d.label as Semantics).child
                                    : d.label)
                                as Text)
                            .data,
                  )
                  .toList()
            : tester
                  .widget<AppNavRail>(rail)
                  .destinations
                  .map((d) => d.label)
                  .toList();
        expect(labels, ['Home', 'Plans', 'Rankings', 'History', 'Profile', 'More']);

        await tester.tap(byNavIcon(Icons.bookmark_border));
        await tester.pumpAndSettle();
        expect(find.text('bookmarks body'), findsOneWidget);
        // And it is the selected one there.
        final selected = width >= AppBreakpoints.desktop
            ? tester.widget<NavigationRail>(rail).selectedIndex
            : tester.widget<AppNavRail>(rail).selectedIndex;
        expect(selected, 3);
        expect(byNavIcon(Icons.bookmark), findsOneWidget);
      });
    }

    testWidgets('Bookmarks opens without the phone bar', (tester) async {
      await pump(tester, flags: on, location: '/bookmarks');
      expect(find.text('bookmarks body'), findsOneWidget);
      expect(find.byType(AppBottomBar), findsNothing);
    });

    testWidgets('phone: no compose button on the page', (tester) async {
      await pump(tester, flags: on, location: '/bookmarks');

      expect(find.byUiTooltip('New post'), findsNothing);
    });

    testWidgets('absent with bookmarks off, with posts off and with ui_shell '
        'off, at every width', (tester) async {
      for (final width in [360.0, 600.0, 1300.0]) {
        for (final (flags, newShell) in [
          (const {'posts'}, true),
          (const {'bookmarks'}, true),
          (on, false),
        ]) {
          await pump(tester, width: width, flags: flags, newShell: newShell);
          expect(
            byNavIcon(Icons.bookmark_border),
            findsNothing,
            reason: '$flags shell=$newShell ${width}dp',
          );
        }
      }
    });
  });

  group('destination model (ADR-0034)', () {
    // The destinations behind flags, in the order the bar and rail show them.
    // Plans sits between Explore and Notifications and is behind no flag:
    // `beacons` is in the mask only to prove it changes nothing here.
    const gated = <(String, IconData?, String)>[
      ('search', Icons.search, 'Explore'),
      ('beacons', null, 'Plans'),
      ('notifications', Icons.notifications_none, 'Notifications'),
      ('messaging', Icons.mail_outline, 'Messages'),
    ];

    List<IconData> barIcons(WidgetTester tester) =>
        navGlyphsIn(tester, find.byType(AppBottomBar));

    int? railSelectedIndex(WidgetTester tester) {
      final appRail = find.byType(AppNavRail);
      if (appRail.evaluate().isNotEmpty) {
        return tester.widget<AppNavRail>(appRail).selectedIndex;
      }
      return tester
          .widget<NavigationRail>(find.byType(NavigationRail))
          .selectedIndex;
    }

    List<String> railLabels(WidgetTester tester) {
      final appRail = find.byType(AppNavRail);
      if (appRail.evaluate().isNotEmpty) {
        return tester
            .widget<AppNavRail>(appRail)
            .destinations
            .map((d) => d.label)
            .toList();
      }
      return tester
          .widget<NavigationRail>(find.byType(NavigationRail))
          .destinations
          .map(
            (d) =>
                ((d.label is Semantics ? (d.label as Semantics).child : d.label)
                        as Text)
                    .data!,
          )
          .toList();
    }

    testWidgets('phone: the bar shows the remaining primaries for every '
        'flag set, in order, never Profile', (tester) async {
      for (var mask = 0; mask < 1 << gated.length; mask++) {
        final on = [
          for (var i = 0; i < gated.length; i++)
            if (mask & (1 << i) != 0) gated[i],
        ];
        final flags = {for (final g in on) g.$1};
        await pump(tester, flags: flags);
        expect(barIcons(tester), [
          Icons.home,
          if (flags.contains('search')) Icons.search,
          Icons.track_changes,
          Icons.emoji_events_outlined,
          if (flags.contains('messaging')) Icons.mail_outline,
        ], reason: 'flags $flags');
      }
    });

    for (final width in [834.0, 1440.0]) {
      testWidgets('${width.toInt()}dp: the rail lists the primaries, then '
          'Notifications, Lists, Communities, History, Profile, More', (
        tester,
      ) async {
        await pump(
          tester,
          width: width,
          flags: const {
            'posts',
            'search',
            'beacons',
            'notifications',
            'messaging',
            'lists',
            'communities',
            'bookmarks',
          },
        );

        expect(railLabels(tester), [
          'Home',
          'Explore',
          'Plans',
          'Rankings',
          'Messages',
          'Notifications',
          'Lists',
          'Communities',
          'History',
          'Profile',
          'More',
        ]);
        expect(find.byType(AppBottomBar), findsNothing);
      });

      testWidgets('${width.toInt()}dp: with the optional primaries off the '
          'rail keeps Home, Plans, Rankings and Profile', (tester) async {
        await pump(tester, width: width, flags: const {});

        expect(railLabels(tester), [
          'Home',
          'Plans',
          'Rankings',
          'Profile',
          if (width < AppBreakpoints.desktop) 'More',
        ]);
      });

      testWidgets('${width.toInt()}dp: beacons off changes nothing on the '
          'rail', (tester) async {
        await pump(
          tester,
          width: width,
          flags: const {'posts', 'search', 'notifications', 'messaging'},
        );

        expect(railLabels(tester), [
          'Home',
          'Explore',
          'Plans',
          'Rankings',
          'Messages',
          'Notifications',
          'Profile',
          'More',
        ]);
      });
    }

    testWidgets('selection: your own Profile and /u/ select the Profile '
        'rail item; no phone bar cell is selected', (tester) async {
      const flags = {'search', 'notifications'};
      for (final path in ['/profile/alice', '/profile/ALICE', '/u/u-alice']) {
        await pump(tester, width: 834, location: path, flags: flags);
        expect(
          railSelectedIndex(tester),
          railLabels(tester).indexOf('Profile'),
          reason: path,
        );

        await pump(tester, location: path, flags: flags);
        expect(find.byType(AppBottomBar), findsNothing, reason: path);
      }
    });

    testWidgets("selection: someone else's profile selects no rail item", (
      tester,
    ) async {
      const flags = {'search', 'notifications'};
      for (final path in ['/profile/bob', '/u/u-bob']) {
        await pump(tester, width: 834, location: path, flags: flags);
        expect(railSelectedIndex(tester), isNull, reason: path);
      }
    });

    testWidgets('selection: a primary tab is filled on the bar and indexed '
        'on the rail', (tester) async {
      const flags = {'search', 'beacons', 'notifications'};
      for (final set in [
        flags,
        const {'search', 'notifications'},
      ]) {
        await pump(tester, location: '/plans', flags: set);
        expect(barIcons(tester), [
          Icons.home_outlined,
          Icons.search,
          Icons.adjust,
          Icons.emoji_events_outlined,
        ], reason: '$set');
      }

      await pump(tester, width: 834, location: '/notifications', flags: flags);
      expect(railSelectedIndex(tester), 4);
    });

    testWidgets('legacy chrome (ui_shell off) keeps its destinations and '
        'order, Profile included', (tester) async {
      const flags = {
        'posts',
        'search',
        'beacons',
        'notifications',
        'messaging',
        'lists',
        'communities',
        'bookmarks',
      };
      await pump(tester, newShell: false, flags: flags);
      expect(barIcons(tester), [
        Icons.home,
        Icons.notifications_none,
        Icons.person_outline,
        Icons.settings_outlined,
      ]);

      await pump(tester, width: 1300, newShell: false, flags: flags);
      // (More is the shell-entries menu; unchanged by the new destination
      // model.)
      expect(railLabels(tester), [
        'Home',
        'Notifications',
        'Profile',
        'Settings',
        'More',
      ]);
    });
  });

  group('rail, compose and account chip style (PR 3.5)', () {
    const allFlags = {
      'posts',
      'search',
      'beacons',
      'notifications',
      'messaging',
      'lists',
      'communities',
      'bookmarks',
    };
    const primaries = ['Home', 'Explore', 'Plans', 'Rankings', 'Messages'];
    Finder inRail(Finder f) {
      final appRail = find.byType(AppNavRail);
      return find.descendant(
        of: appRail.evaluate().isNotEmpty ? appRail : find.byType(NavigationRail),
        matching: f,
      );
    }
    NavigationRail rail(WidgetTester tester) =>
        tester.widget<NavigationRail>(find.byType(NavigationRail));
    int? railSelectedIndex(WidgetTester tester) {
      final appRail = find.byType(AppNavRail);
      if (appRail.evaluate().isNotEmpty) {
        return tester.widget<AppNavRail>(appRail).selectedIndex;
      }
      return rail(tester).selectedIndex;
    }
    List<String> railLabels(WidgetTester tester) {
      final appRail = find.byType(AppNavRail);
      if (appRail.evaluate().isNotEmpty) {
        return [
          for (final d in tester.widget<AppNavRail>(appRail).destinations)
            d.label,
        ];
      }
      return [
        for (final d in rail(tester).destinations)
          ((d.label is Semantics ? (d.label as Semantics).child : d.label)
                  as Text)
              .data!,
      ];
    }
    Color painted(WidgetTester tester, Finder f) => tester
        .widget<RichText>(
          find.descendant(of: f, matching: find.byType(RichText)).first,
        )
        .text
        .style!
        .color!;

    for (final width in [834.0, 1440.0]) {
      final w = '${width.toInt()}dp';
      final desktop = width >= AppBreakpoints.desktop;

      testWidgets('$w: the primary five, then the secondaries; no group '
          'divider on the NavigationRail (ui_tablet off); the rail is '
          'styled', (tester) async {
        await pump(tester, width: width, flags: allFlags);

        final labels = railLabels(tester);
        expect(labels.take(5), primaries);
        expect(labels.skip(5), [
          'Notifications',
          'Lists',
          'Communities',
          'History',
          'Profile',
          'More',
        ]);
        if (desktop) {
          expect(inRail(find.byType(Divider)), findsNothing);
          final r = rail(tester);
          expect(r.indicatorShape, const StadiumBorder());
          expect(r.indicatorColor, AppColors.light.selectedIndicator);
        } else {
          expect(find.byType(AppNavRail), findsOneWidget);
          expect(inRail(find.byType(Divider)), findsOneWidget);
        }
      });

      testWidgets('$w: the selected destination is announced as selected', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await pump(
          tester,
          width: width,
          location: '/notifications',
          flags: allFlags,
        );

        expect(
          railSelectedIndex(tester),
          railLabels(tester).indexOf('Notifications'),
        );
        expect(
          tester.getSemantics(inRail(byNavIcon(Icons.notifications))),
          isSemantics(isSelected: true, hasSelectedState: true),
        );
        expect(
          tester.getSemantics(inRail(byNavIcon(Icons.home_outlined))),
          isSemantics(isSelected: false, hasSelectedState: true),
        );
        handle.dispose();
      });

      for (final brightness in Brightness.values) {
        testWidgets('$w ${brightness.name}: the compose label reads on both '
            'gradient stops', (tester) async {
          await pump(tester, width: width, brightness: brightness);
          final colors = brightness == Brightness.dark
              ? AppColors.dark
              : AppColors.light;

          final label = desktop
              ? painted(tester, find.widgetWithText(AppPillButton, 'Post'))
              : painted(tester, inRail(byNavIcon(Icons.edit_outlined)));
          expect(label, colors.primaryFillLabel);
          for (final stop in colors.primaryFillGradient.colors) {
            expect(contrast(label, stop), greaterThanOrEqualTo(4.5));
          }
          expectMinTarget(tester, inRail(find.byUiTooltip('New post')));

          await tester.tap(find.byUiTooltip('New post'));
          await tester.pumpAndSettle();
          expect(find.text('compose page'), findsOneWidget);
        });
      }

      for (final newShell in [true, false]) {
        final mode = newShell ? 'ui_shell on' : 'ui_shell off';
        testWidgets('$w $mode: More opens its menu at the item; Escape '
            'closes it and gives the focus back', (tester) async {
          await pump(
            tester,
            width: width,
            flags: const {'posts'},
            newShell: newShell,
          );
          // The item's glyph (the chip's "more" glyph comes after it).
          final more = inRail(byNavIcon(Icons.more_horiz)).first;
          // The keyboard path: focus the item, activate it with Enter.
          final node = Focus.of(tester.element(more));
          node.requestFocus();
          await tester.pump();
          expect(node.hasPrimaryFocus, isTrue);

          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
          expect(find.text('Articles'), findsOneWidget);
          // The open menu holds the focus.
          expect(node.hasPrimaryFocus, isFalse);
          // Level with the item, to the right of its icon.
          final anchor = tester.getRect(more);
          final menu = tester.getRect(
            find
                .ancestor(
                  of: find.text('Articles'),
                  matching: find.byType(Material),
                )
                .first,
          );
          expect(menu.top, closeTo(anchor.top, desktop || !newShell ? 1 : 16));
          expect(
            menu.left,
            closeTo(
              desktop || !newShell ? anchor.right : AppSize.railCompact,
              1,
            ),
          );

          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
          expect(find.text('Articles'), findsNothing);
          expect(node.hasPrimaryFocus, isTrue);
        });
      }

      testWidgets('$w: the account chip keeps its tooltip and menu: Profile, '
          'Follow requests (1000+), Settings, Sign out', (tester) async {
        final graph = _MockGraph();
        when(() => graph.followRequestsUnavailable).thenReturn(false);
        await pump(
          tester,
          width: width,
          flags: const {'posts', 'graph', 'private_accounts'},
          pendingFollowRequests: 1500,
          graph: graph,
        );

        final chip = find.byType(AppAccountChip);
        expect(find.byUiTooltip('Account menu'), findsOneWidget);
        expectMinTarget(tester, chip);
        if (desktop) {
          // As wide as the Post pill.
          expect(tester.getSize(chip).width, AppSize.railPostWidth);
        }
        final button = tester.widget<PopupMenuButton<Object?>>(
          find.descendant(
            of: chip,
            matching: find.byWidgetPredicate((w) => w is PopupMenuButton),
          ),
        );
        expect(button.borderRadius, BorderRadius.circular(AppRadius.pill));

        await tester.tap(chip);
        await tester.pumpAndSettle();
        Finder item(String label) => find.descendant(
          of: find.byWidgetPredicate((w) => w is PopupMenuItem),
          matching: find.text(label),
        );
        const order = ['Profile', 'Follow requests', 'Settings', 'Sign out'];
        final ys = [
          for (final label in order) tester.getCenter(item(label)).dy,
        ];
        for (var i = 1; i < ys.length; i++) {
          expect(ys[i], greaterThan(ys[i - 1]), reason: order[i]);
        }
        expect(find.text('1000+'), findsOneWidget);
      });

      testWidgets('$w ui_shell off: the legacy rail and strong pill, no '
          'chip', (tester) async {
        await pump(tester, width: width, newShell: false);

        final r = rail(tester);
        expect(r.indicatorShape, isNull);
        expect(r.indicatorColor, isNull);
        expect(r.selectedLabelTextStyle, isNull);
        expect(r.unselectedLabelTextStyle, isNull);
        expect(find.byType(AppPillButton), findsNothing);
        expect(inRail(find.byType(FilledButton)), findsOneWidget);
        expect(find.byType(AppAccountChip), findsNothing);
      });
    }

    for (final newShell in [true, false]) {
      final mode = newShell ? 'ui_shell on' : 'ui_shell off';
      void matrix(
        String set,
        List<double> widths, {
        Map<double, double>? heights,
      }) => forEachThemeAndWidth(
        '$mode ($set): the shell fits with 48dp rail targets',
        (tester, env) async {
          await pump(
            tester,
            width: env.size.width,
            height: env.size.height,
            flags: allFlags,
            newShell: newShell,
            brightness: env.brightness,
            textScale: env.textScale,
          );

          expectNoOverflow(tester);
          if (env.size.width >= AppBreakpoints.mobile) {
            expectMinTarget(tester, inRail(find.byUiTooltip('New post')));
            if (newShell) expectMinTarget(tester, find.byType(AppAccountChip));
          }
        },
        widths: widths,
        textScales: kRedesignTextScales,
        heights: heights,
      );

      matrix('redesign widths', kRedesignWidths, heights: kRedesignHeights);
      matrix('boundaries', kMatrixWidths);
    }
  });

  group('tablet shell (ui_shell + ui_tablet, T1)', () {
    const allFlags = {
      'posts',
      'search',
      'beacons',
      'notifications',
      'messaging',
      'lists',
      'communities',
      'bookmarks',
      kFeatureUiTablet,
    };
    Finder inRail(Finder f) =>
        find.descendant(of: find.byType(AppNavRail), matching: f);
    Finder menuItem(String label) => find.descendant(
      of: find.byWidgetPredicate((w) => w is PopupMenuItem),
      matching: find.text(label),
    );
    // The rail's items top to bottom, by the tooltip or label they carry.
    List<String> railOrder(WidgetTester tester) {
      final items = <(double, String)>[];
      for (final label in [
        'Home',
        'Explore',
        'Plans',
        'Rankings',
        'Notifications',
        'Messages',
        'Lists',
        'Communities',
        'History',
        'Profile',
        'More',
      ]) {
        final f = find.descendant(
          of: find.byType(AppNavRail),
          matching: find.byWidgetPredicate(
            (w) =>
                (w is Text && w.data == label) ||
                (w is Tooltip && w.message == label),
          ),
        );
        if (f.evaluate().isNotEmpty) {
          items.add((tester.getCenter(f.first).dy, label));
        }
      }
      items.sort((a, b) => a.$1.compareTo(b.$1));
      return [for (final i in items) i.$2];
    }

    testWidgets('834 dp: the pinned rail in ADR-0034 order with the group '
        'divider; the page fills the rest, its header the full pane', (
      tester,
    ) async {
      await pump(tester, width: 834, height: 1194, flags: allFlags);

      expect(find.byType(NavigationRail), findsNothing);
      expect(railOrder(tester), [
        'Home',
        'Explore',
        'Plans',
        'Rankings',
        'Messages',
        'Notifications',
        'Lists',
        'Communities',
        'History',
        'Profile',
        'More',
      ]);
      expect(inRail(find.byType(Divider)), findsOneWidget);
      expect(tester.getRect(find.byType(AppNavRail)).left, 0);
      expect(tester.getRect(find.byType(AppNavRail)).width, 80);
      expect(
        tester.getRect(find.byType(AppTopBar)),
        const Rect.fromLTWH(80, 0, 754, 53),
      );
      // The account avatar (collapsed chip) and the compose circle.
      expect(inRail(find.byType(AppAccountChip)), findsOneWidget);
      expect(find.text('@alice'), findsNothing);
      expect(inRail(find.byUiTooltip('New post')), findsOneWidget);
      // No phone chrome.
      expect(find.byType(AppBottomBar), findsNothing);
      expect(find.bySemanticsLabel('Open account menu'), findsNothing);
      expect(find.byType(AppSideColumn), findsNothing);
    });

    testWidgets('ui_tablet needs ui_shell: with ui_shell off the legacy '
        'NavigationRail stays at 834 dp', (tester) async {
      await pump(tester, width: 834, flags: allFlags, newShell: false);

      expect(find.byType(AppNavRail), findsNothing);
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(AppAccountChip), findsNothing);
    });

    testWidgets('ui_shell on (even without ui_tablet): AppNavRail at 834 dp', (
      tester,
    ) async {
      await pump(
        tester,
        width: 834,
        flags: {...allFlags}..remove(kFeatureUiTablet),
      );

      expect(find.byType(AppNavRail), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
    });

    testWidgets('phones and desktop are unchanged with ui_tablet on', (
      tester,
    ) async {
      await pump(tester, flags: allFlags);
      expect(find.byType(AppFloatingBottomBar), findsOneWidget);
      expect(find.byType(AppNavRail), findsNothing);

      for (final width in [1200.0, 1440.0]) {
        await pump(tester, width: width, flags: allFlags);
        expect(find.byType(AppNavRail), findsNothing);
        final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
        expect(rail.extended, isTrue);
        expect(find.byType(AppSideColumn), findsOneWidget);
      }
    });

    testWidgets('desktop keeps today\'s More rule: no rows, no More', (
      tester,
    ) async {
      await pump(tester, width: 1440, flags: const {kFeatureUiTablet});

      // (The extended account chip draws a "more" glyph of its own.)
      final labels = [
        for (final d
            in tester
                .widget<NavigationRail>(find.byType(NavigationRail))
                .destinations)
          ((d.label is Semantics ? (d.label as Semantics).child : d.label)
                  as Text)
              .data,
      ];
      expect(labels, ['Home', 'Plans', 'Rankings', 'Profile']);
    });

    testWidgets('More opens its menu beside the item from the keyboard; '
        'Escape closes it and gives the focus back', (tester) async {
      await pump(
        tester,
        width: 834,
        height: 1194,
        flags: const {'posts', kFeatureUiTablet},
      );
      final more = inRail(byNavIcon(Icons.more_horiz));
      final node = Focus.of(tester.element(more));
      node.requestFocus();
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(menuItem('Articles'), findsOneWidget);
      expect(node.hasPrimaryFocus, isFalse);
      final menu = tester.getRect(
        find
            .ancestor(
              of: find.text('Articles'),
              matching: find.byType(Material),
            )
            .first,
      );
      // To the right of the rail, level with the item.
      expect(menu.left, greaterThanOrEqualTo(78));
      expect(menu.top, closeTo(tester.getRect(more).top, 16));

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(menuItem('Articles'), findsNothing);
      expect(node.hasPrimaryFocus, isTrue);
    });

    testWidgets('a rail tap navigates and selects', (tester) async {
      await pump(tester, width: 834, height: 1194, flags: allFlags);

      await tester.tap(inRail(byNavIcon(Icons.list_alt_outlined)));
      await tester.pumpAndSettle();
      expect(find.text('lists body'), findsOneWidget);
      expect(inRail(byNavIcon(Icons.list_alt)), findsOneWidget);
    });

    group('R2 (1024 x 640): More absorbs the secondaries', () {
      testWidgets('the menu lists Lists, Communities, History and Profile '
          'above Articles; a row opens its page', (tester) async {
        await pump(tester, width: 1024, height: 640, flags: allFlags);

        expect(railOrder(tester), [
          'Home',
          'Explore',
          'Plans',
          'Rankings',
          'Messages',
          'More',
        ]);
        await tester.tap(inRail(byNavIcon(Icons.more_horiz)));
        await tester.pumpAndSettle();
        const order = [
          'Notifications',
          'Lists',
          'Communities',
          'History',
          'Profile',
          'Articles',
        ];
        final ys = [
          for (final label in order) tester.getCenter(menuItem(label)).dy,
        ];
        for (var i = 1; i < ys.length; i++) {
          expect(ys[i], greaterThan(ys[i - 1]), reason: order[i]);
        }

        await tester.tap(menuItem('Communities'));
        await tester.pumpAndSettle();
        expect(find.text('communities body'), findsOneWidget);
      });

      testWidgets('the More menu marks the folded row of the current page '
          'as selected', (tester) async {
        await pump(
          tester,
          width: 1024,
          height: 640,
          location: '/bookmarks',
          flags: allFlags,
        );

        await tester.tap(inRail(byNavIcon(Icons.more_horiz)));
        await tester.pumpAndSettle();
        AppMenuItemRow row(String label) => tester.widget<AppMenuItemRow>(
          find.ancestor(
            of: menuItem(label),
            matching: find.byType(AppMenuItemRow),
          ),
        );
        expect(row('History').selected, isTrue);
        for (final label in ['Lists', 'Communities', 'Profile', 'Articles']) {
          expect(row(label).selected, isNull, reason: label);
        }
      });

      testWidgets('on a folded page More is the selected item', (tester) async {
        final handle = tester.ensureSemantics();
        await pump(
          tester,
          width: 1024,
          height: 640,
          location: '/bookmarks',
          flags: allFlags,
        );

        expect(
          tester.getSemantics(inRail(byNavIcon(Icons.more_horiz))),
          isSemantics(label: 'More, menu', isSelected: true),
        );
        handle.dispose();
      });

      testWidgets('More shows even with no rows of its own (no posts, no '
          'shells); its Profile row goes home without a profile', (
        tester,
      ) async {
        await pump(
          tester,
          width: 1024,
          height: 640,
          flags: const {kFeatureUiTablet},
          profile: false,
          location: '/plans',
        );

        await tester.tap(inRail(byNavIcon(Icons.more_horiz)));
        await tester.pumpAndSettle();
        expect(menuItem('Profile'), findsOneWidget);
        expect(menuItem('Articles'), findsNothing);
        await tester.tap(menuItem('Profile'));
        await tester.pumpAndSettle();
        expect(find.text('home body'), findsOneWidget);
      });

      testWidgets('R1 keeps today\'s rule: no rows of its own, no More', (
        tester,
      ) async {
        await pump(
          tester,
          width: 1024,
          height: 768,
          flags: const {kFeatureUiTablet},
        );

        expect(railOrder(tester), ['Home', 'Plans', 'Rankings', 'Profile']);
      });
    });

    testWidgets('the refresh banner sits below the top inset, and the top '
        'bar does not add the inset again under it', (tester) async {
      await pump(
        tester,
        width: 834,
        height: 1194,
        flags: allFlags,
        refreshFailed: true,
        padding: const EdgeInsets.only(top: 24),
      );

      final banner = tester.getRect(find.byType(AccountRefreshBanner));
      final bar = tester.getRect(find.byType(AppTopBar));
      expect(banner.top, greaterThanOrEqualTo(24));
      expect(banner.left, 80);
      // No second gap: the bar follows the banner and is its bare 53 dp.
      expect(bar.top, banner.bottom);
      expect(bar.height, AppSize.headerRow);
      expect(find.text(kAccountRefreshFailedMessage), findsOneWidget);
    });

    testWidgets('without the banner the top bar takes the top inset itself', (
      tester,
    ) async {
      await pump(
        tester,
        width: 834,
        height: 1194,
        flags: allFlags,
        padding: const EdgeInsets.only(top: 24),
      );

      final bar = tester.getRect(find.byType(AppTopBar));
      expect(bar.top, 0);
      expect(bar.height, AppSize.headerRow + 24);
    });

    testWidgets('the account avatar opens the account menu with the 1000+ '
        'follow-request count', (tester) async {
      final graph = _MockGraph();
      when(() => graph.followRequestsUnavailable).thenReturn(false);
      await pump(
        tester,
        width: 834,
        height: 1194,
        flags: const {'posts', 'graph', 'private_accounts', kFeatureUiTablet},
        pendingFollowRequests: 1500,
        graph: graph,
      );

      expectMinTarget(tester, find.byType(AppAccountChip));
      await tester.tap(find.byType(AppAccountChip));
      await tester.pumpAndSettle();
      for (final label in ['Profile', 'Follow requests', 'Settings']) {
        expect(menuItem(label), findsOneWidget, reason: label);
      }
      expect(find.text('1000+'), findsOneWidget);
    });

    testWidgets('unread badges are spoken on the rail', (tester) async {
      final handle = tester.ensureSemantics();
      final badge = UnreadBadgeCubit(7);
      addTearDown(badge.close);
      await pump(
        tester,
        width: 834,
        height: 1194,
        flags: allFlags,
        badge: badge,
      );

      expect(find.bySemanticsLabel('Notifications, 7 unread'), findsOneWidget);
      handle.dispose();
    });

    forEachThemeAndWidth(
      'the shell fits: no overflow, rail + page = W, 48 dp targets',
      (tester, env) async {
        for (final height in {env.size.height, ...kTabletLandscapeHeights}) {
          await pump(
            tester,
            width: env.size.width,
            height: height,
            flags: allFlags,
            brightness: env.brightness,
            textScale: env.textScale,
          );

          expectNoOverflow(tester);
          final rail = tester.getRect(find.byType(AppNavRail));
          final header = tester.getRect(find.byType(AppTopBar));
          expect(rail.left, 0);
          expect(header.left, rail.right);
          // No context pane in either band: the page keeps the content.
          expect(rail.width + header.width, env.size.width);
          expectMinTarget(tester, inRail(find.byUiTooltip('New post')));
          expectMinTarget(tester, find.byType(AppAccountChip));
          // No rail label is clipped.
          for (final element in inRail(find.byType(RichText)).evaluate()) {
            final paragraph = element.renderObject! as RenderParagraph;
            expect(
              paragraph.didExceedMaxLines,
              isFalse,
              reason: paragraph.text.toPlainText(),
            );
          }
        }
      },
      widths: kTabletMatrixWidths,
      textScales: kTabletTextScales,
      heights: kTabletHeights,
    );
  });
}
