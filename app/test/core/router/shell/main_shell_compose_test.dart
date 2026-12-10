import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/router/main_shell.dart';
import 'package:dzeroth/core/widgets/shell/shell_shortcuts.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/unread_badge_cubit.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

void main() {
  late MockOnboardingBloc onboardingBloc;

  setUp(() => onboardingBloc = MockOnboardingBloc());

  Future<void> pump(
    WidgetTester tester, {
    required Set<String> flags,
    String location = '/home',
    UnreadBadgeCubit? badge,
    bool newShell = true,
    Size? size,
  }) async {
    if (size != null) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
    }
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: {...flags},
      ),
    );
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: '/home',
          builder: (context, state) =>
              MainShell(location: '/home', child: const Text('home body')),
        ),
        GoRoute(
          path: '/settings',
          builder: (context, state) =>
              MainShell(location: '/settings', child: const Text('settings')),
        ),
        GoRoute(
          path: '/compose',
          builder: (context, state) => const Text('compose page'),
        ),
      ],
    );
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<OnboardingBloc>.value(value: onboardingBloc),
          if (badge != null) BlocProvider<UnreadBadgeCubit>.value(value: badge),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the New post button when posts is on and opens compose', (
    tester,
  ) async {
    await pump(tester, flags: {'posts'});
    expect(find.byTooltip('New post'), findsOneWidget);
    await tester.tap(find.byTooltip('New post'));
    await tester.pumpAndSettle();
    expect(find.text('compose page'), findsOneWidget);
  });

  testWidgets('n opens compose from the keyboard', (tester) async {
    await pump(tester, flags: {'posts'}, size: const Size(1280, 900));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.pumpAndSettle();
    expect(find.text('compose page'), findsOneWidget);
  });

  testWidgets('n does nothing when the posts flag is off', (tester) async {
    await pump(tester, flags: {}, size: const Size(1280, 900));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.pumpAndSettle();
    expect(find.text('compose page'), findsNothing);
    expect(find.text('home body'), findsOneWidget);
  });

  testWidgets('? lists the shortcuts with the rail pages', (tester) async {
    await pump(tester, flags: {'posts'}, size: const Size(1280, 900));
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
    await tester.pumpAndSettle();
    expect(find.text(kKeyboardShortcutsTitle), findsOneWidget);
    expect(find.text('Go to Home'), findsOneWidget);
    expect(find.text('New post'), findsWidgets);
  });

  testWidgets('hides it when the posts flag is off', (tester) async {
    await pump(tester, flags: {});
    expect(find.byTooltip('New post'), findsNothing);
  });

  testWidgets('hides it on Settings', (tester) async {
    await pump(tester, flags: {'posts'}, location: '/settings');
    expect(find.byTooltip('New post'), findsNothing);
  });

  group('Notifications tab badge', () {
    testWidgets('flag on: the tab exists and shows the unread count', (
      tester,
    ) async {
      final badge = UnreadBadgeCubit(3);
      addTearDown(badge.close);

      await pump(
        tester,
        flags: {'notifications'},
        badge: badge,
        size: const Size(1280, 900),
      );

      expect(find.text('3'), findsWidgets);
    });

    testWidgets('the count follows the cubit and caps at 99+', (tester) async {
      final badge = UnreadBadgeCubit(3);
      addTearDown(badge.close);
      await pump(
        tester,
        flags: {'notifications'},
        badge: badge,
        size: const Size(1280, 900),
      );

      badge.seed(250);
      await tester.pumpAndSettle();

      expect(find.text('99+'), findsWidgets);
      expect(find.text('3'), findsNothing);
    });

    testWidgets('no badge at zero', (tester) async {
      final badge = UnreadBadgeCubit(0);
      addTearDown(badge.close);

      await pump(tester, flags: {'notifications'}, badge: badge);

      expect(find.textContaining('unread'), findsNothing);
      expect(find.byType(Badge), findsNothing);
    });

    testWidgets('flag off: no Notifications tab and no badge', (tester) async {
      final badge = UnreadBadgeCubit(5);
      addTearDown(badge.close);

      await pump(tester, flags: {}, badge: badge);

      expect(find.text('Notifications'), findsNothing);
      expect(find.text('5'), findsNothing);
    });
  });
}
