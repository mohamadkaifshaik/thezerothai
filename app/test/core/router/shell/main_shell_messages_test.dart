import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/icons/dz_icon_data.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/router/main_shell.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/core/widgets/shell/app_bottom_bar.dart';
import 'package:dzeroth/core/widgets/shell/app_nav_rail.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/messages/presentation/bloc/messages_badge_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/unread_badge_cubit.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/widgets/primitives/display/app_badge.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/helpers/dz_finders.dart';
import '../../../support/rigs/theme_harness.dart';

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockGraph extends Mock implements GraphRepository {}

class _MemoryThemeStore implements ThemeModeStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}

/// The Messages destination of `MainShell` (F10): which flag
/// combinations show it, where it sits, which locations select it, its
/// badge, and the responsive matrix with the full text-scale axis.
final _shownDot = find.byWidgetPredicate((w) => w is AppNewsDot && w.shown);

void main() {
  late _MockOnboardingBloc onboarding;
  late _MockAuthBloc auth;

  setUp(() {
    onboarding = _MockOnboardingBloc();
    auth = _MockAuthBloc();
    whenListen(
      auth,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(status: AuthStatus.authenticated),
    );
  });

  /// Pumps the shell around a fake page per route, the way `AppRouter`'s
  /// ShellRoute builds it. Returns the router for navigation assertions.
  Future<GoRouter> pump(
    WidgetTester tester, {
    String location = '/home',
    Size size = const Size(360, 900),
    Set<String> flags = const {'posts', 'notifications', 'messaging'},
    MessagesBadgeCubit? messagesBadge,
    UnreadBadgeCubit? unreadBadge,
    Brightness brightness = Brightness.light,
    double textScale = 1,
  }) async {
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: {...flags},
        profile: identity.Profile(
          userId: 'u-alice',
          handle: 'alice',
          displayName: 'Alice A',
        ),
      ),
    );
    Widget page(String path) => MainShell(
      location: path,
      child: Center(child: Text('page $path')),
    );
    GoRoute route(String path) => GoRoute(
      path: path,
      builder: (context, state) => page(state.matchedLocation),
    );
    final router = GoRouter(
      initialLocation: location,
      routes: [
        route('/home'),
        route('/notifications'),
        route('/messages'),
        route('/messages/requests'),
        route('/profile/alice'),
        route('/profile/:handle'),
        route('/settings'),
      ],
    );
    addTearDown(router.dispose);
    final messages = messagesBadge ?? MessagesBadgeCubit();
    if (messagesBadge == null) addTearDown(messages.close);
    final unread = unreadBadge ?? UnreadBadgeCubit();
    if (unreadBadge == null) addTearDown(unread.close);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<OnboardingBloc>.value(value: onboarding),
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<UnreadBadgeCubit>.value(value: unread),
          BlocProvider<MessagesBadgeCubit>.value(value: messages),
          BlocProvider<ThemeModeCubit>(
            create: (_) => ThemeModeCubit(_MemoryThemeStore()),
          ),
        ],
        child: RepositoryProvider<GraphRepository>.value(
          value: _MockGraph(),
          child: MaterialApp.router(
            theme: buildAppTheme(brightness: brightness),
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  group('which flag combinations show the destination', () {
    final cases = <(String, Set<String>, bool)>[
      ('messaging on', {'posts', 'notifications', 'messaging'}, true),
      ('messaging off', {'posts', 'notifications'}, false),
      ('messaging on, notifications off', {'posts', 'messaging'}, true),
    ];
    for (final (name, flags, shown) in cases) {
      testWidgets('$name: ${shown ? 'shown' : 'hidden'}', (tester) async {
        await pump(tester, flags: flags);
        expect(
          findNav(DzIcons.mail, selected: false),
          shown ? findsOneWidget : findsNothing,
        );
        expect(findNav(DzIcons.mail, selected: true), findsNothing);
      });
    }
  });

  testWidgets('sits after Notifications, the last cell of the bar', (
    tester,
  ) async {
    await pump(tester);

    final bar = find.byType(AppFloatingBottomBar);
    double x(DzIconData icon) =>
        tester.getCenter(find.descendant(of: bar, matching: findNav(icon))).dx;
    expect(x(DzIcons.home), lessThan(x(DzIcons.bell)));
    expect(x(DzIcons.bell), lessThan(x(DzIcons.mail)));
    expect(
      find.descendant(
        of: bar,
        matching: findNav(DzIcons.person, selected: false),
      ),
      findsNothing,
    );
  });

  testWidgets('without notifications it follows Home', (tester) async {
    await pump(tester, flags: {'posts', 'messaging'});

    final bar = find.byType(AppFloatingBottomBar);
    double x(DzIconData icon) =>
        tester.getCenter(find.descendant(of: bar, matching: findNav(icon))).dx;
    expect(x(DzIcons.home), lessThan(x(DzIcons.mail)));
  });

  group('selection', () {
    for (final location in ['/messages', '/messages/requests']) {
      testWidgets('$location shows the bar only at the inbox', (tester) async {
        await pump(tester, location: location);
        if (location != '/messages') {
          expect(find.byType(AppFloatingBottomBar), findsNothing);
          return;
        }
        expect(findNav(DzIcons.mail, selected: true), findsOneWidget);
        expect(findNav(DzIcons.mail, selected: false), findsNothing);
        expect(findNav(DzIcons.home, selected: true), findsNothing);
        final cell = find.ancestor(
          of: findNav(DzIcons.mail, selected: true),
          matching: find.bySemanticsLabel('Messages'),
        );
        expect(cell, findsWidgets);
      });
    }

    testWidgets('Home does not select Messages', (tester) async {
      await pump(tester);

      expect(findNav(DzIcons.mail, selected: false), findsOneWidget);
      expect(findNav(DzIcons.home, selected: true), findsOneWidget);
    });

    testWidgets('tapping it goes to /messages', (tester) async {
      final router = await pump(tester);

      await tester.tap(findNav(DzIcons.mail, selected: false));
      await tester.pumpAndSettle();

      expect(router.routeInformationProvider.value.uri.path, '/messages');
      expect(findNav(DzIcons.mail, selected: true), findsOneWidget);
    });

    testWidgets('the rail item goes to /messages too', (tester) async {
      final router = await pump(tester, size: const Size(1200, 900));

      await tester.tap(
        find.descendant(
          of: find.byType(AppNavRail),
          matching: findNav(DzIcons.mail, selected: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(router.routeInformationProvider.value.uri.path, '/messages');
    });
  });

  group('badge', () {
    /// What the bar cell for Messages says aloud.
    String spoken(WidgetTester tester) => tester
        .getSemantics(
          find.descendant(
            of: find.byType(AppFloatingBottomBar),
            matching: find.bySemanticsLabel(RegExp(r'^Messages')),
          ),
        )
        .label;

    testWidgets('shows a dot and speaks the count', (tester) async {
      final handle = tester.ensureSemantics();
      final badge = MessagesBadgeCubit(3);
      addTearDown(badge.close);
      await pump(tester, messagesBadge: badge);

      expect(_shownDot, findsOneWidget);
      expect(find.text('3'), findsNothing);
      expect(spoken(tester), 'Messages, 3 unread conversations');
      handle.dispose();
    });

    testWidgets('one conversation is singular', (tester) async {
      final handle = tester.ensureSemantics();
      final badge = MessagesBadgeCubit(1);
      addTearDown(badge.close);
      await pump(tester, messagesBadge: badge);

      expect(spoken(tester), 'Messages, 1 unread conversation');
      handle.dispose();
    });

    testWidgets('caps at 99+', (tester) async {
      final handle = tester.ensureSemantics();
      final badge = MessagesBadgeCubit(100);
      addTearDown(badge.close);
      await pump(tester, messagesBadge: badge);

      expect(spoken(tester), 'Messages, 99+ unread conversations');
      handle.dispose();
    });

    group('on the rail (tablet and desktop)', () {
      Finder railFinder(Size size) => find.byType(AppNavRail);

      /// What the rail item for Messages says aloud (the icon's badge, then
      /// the label: the same shape as the Notifications item).
      String railSpoken(
        WidgetTester tester, {
        Size size = const Size(1200, 900),
      }) {
        final rail = railFinder(size);
        final item = size.width >= AppBreakpoints.desktop
            ? find.descendant(of: rail, matching: find.text('Messages'))
            : find.descendant(
                of: rail,
                matching: find.bySemanticsLabel(RegExp('Messages')),
              );
        return tester.getSemantics(item).label;
      }

      for (final size in const [Size(800, 900), Size(1200, 900)]) {
        testWidgets('speaks the count at ${size.width.toInt()}dp', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          final badge = MessagesBadgeCubit(3);
          addTearDown(badge.close);
          await pump(tester, messagesBadge: badge, size: size);

          // A number where there is room for it, else a dot.
          expect(
            find.descendant(
              of: railFinder(size),
              matching: size.width >= AppBreakpoints.desktop
                  ? find.text('3')
                  : _shownDot,
            ),
            findsOneWidget,
          );
          final spoken = railSpoken(tester, size: size);
          expect(spoken, contains('3 unread conversations'));
          expect(spoken, contains('Messages'));
          handle.dispose();
        });
      }

      testWidgets('one is singular, 100 is 99+, none is the plain label', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        final badge = MessagesBadgeCubit(1);
        addTearDown(badge.close);
        await pump(tester, messagesBadge: badge, size: const Size(1200, 900));
        expect(railSpoken(tester), endsWith('1 unread conversation'));

        badge.seed(100);
        await tester.pumpAndSettle();
        expect(railSpoken(tester), contains('99+ unread conversations'));

        badge.seed(0);
        await tester.pumpAndSettle();
        expect(railSpoken(tester), isNot(contains('unread')));
        expect(
          find.descendant(
            of: find.byType(AppNavRail),
            matching: find.byType(AppCount),
          ),
          findsNothing,
        );
        handle.dispose();
      });
    });

    testWidgets('none: plain label, no badge, and it follows the cubit', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final badge = MessagesBadgeCubit();
      addTearDown(badge.close);
      await pump(tester, messagesBadge: badge);
      expect(_shownDot, findsNothing);
      expect(spoken(tester), 'Messages');

      badge.seed(2);
      await tester.pumpAndSettle();
      expect(_shownDot, findsOneWidget);

      badge.seed(0);
      await tester.pumpAndSettle();
      expect(_shownDot, findsNothing);
      handle.dispose();
    });

    testWidgets('is independent of the notifications badge', (tester) async {
      final messages = MessagesBadgeCubit(2);
      final unread = UnreadBadgeCubit(7);
      addTearDown(messages.close);
      addTearDown(unread.close);
      await pump(
        tester,
        size: const Size(1280, 900),
        messagesBadge: messages,
        unreadBadge: unread,
      );

      // Both destinations show their own count on the rail independently.
      expect(find.text('2'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);

      messages.seed(5);
      await tester.pumpAndSettle();
      expect(find.text('5'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
      expect(unread.state, 7);
    });

    testWidgets('a messaging-off caller shows no Messages badge', (
      tester,
    ) async {
      final badge = MessagesBadgeCubit(4);
      addTearDown(badge.close);
      await pump(
        tester,
        flags: {'posts', 'notifications'},
        messagesBadge: badge,
      );

      expect(_shownDot, findsNothing);
    });
  });

  group('responsive matrix', () {
    forEachThemeAndWidth('Messages destination with a 99+ badge: no overflow', (
      tester,
      env,
    ) async {
      final badge = MessagesBadgeCubit(150);
      addTearDown(badge.close);
      final router = await pump(
        tester,
        size: Size(env.size.width, 900),
        brightness: env.brightness,
        textScale: env.textScale,
        messagesBadge: badge,
      );

      expect(tester.takeException(), isNull);
      expect(findNav(DzIcons.mail, selected: false), findsOneWidget);
      // Digits on the desktop rail, a dot elsewhere.
      expect(
        env.size.width < AppBreakpoints.desktop ? _shownDot : find.text('99+'),
        findsOneWidget,
      );

      // On the Messages page too (filled glyph).
      router.go('/messages');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(findNav(DzIcons.mail, selected: true), findsOneWidget);
    }, textScales: kMatrixTextScalesLarge);
  });

  testWidgets('an address with an escaped percent sign draws its page', (
    tester,
  ) async {
    await pump(tester, location: '/profile/50%25');

    expect(tester.takeException(), isNull);
    expect(find.textContaining('page /profile/'), findsOneWidget);
  });
}
