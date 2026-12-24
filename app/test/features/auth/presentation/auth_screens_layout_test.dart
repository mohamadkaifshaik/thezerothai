import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/router/routes/auth_routes.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/features/auth/data/auth_repository.dart';
import 'package:dzeroth/features/auth/domain/auth_failure.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/auth/presentation/auth_screen.dart';
import 'package:dzeroth/features/auth/presentation/widgets/entry_help.dart';
import 'package:dzeroth/features/auth/presentation/widgets/entry_page.dart';
import 'package:dzeroth/features/auth/presentation/widgets/link_pending_notice.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class MockAuthRepository extends Mock implements AuthRepository {}

/// The mode's choice in the switch at the top of the form.
Finder modeChoice(String label) => find.widgetWithText(TextButton, label);

class _ThemeStore implements ThemeModeStore {
  String? saved;
  @override
  Future<String?> read() async => saved;
  @override
  Future<void> write(String value) async => saved = value;
}

void main() {
  setUpAll(() {
    // Built once for the whole app, for the platform of that moment: before
    // any test here pretends to be on another one.
    for (final theme in [appLightTheme, appDarkTheme]) {
      expect(theme.platform, defaultTargetPlatform);
    }
    registerFallbackValue(
      const AuthEmailSignInRequested(email: '', password: ''),
    );
  });

  late MockAuthBloc bloc;
  late MockAuthRepository repository;
  setUp(() {
    bloc = MockAuthBloc();
    repository = MockAuthRepository();
    when(() => bloc.add(any())).thenReturn(null);
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  Future<void> open(
    WidgetTester tester,
    Widget screen, {
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
    double textScale = 1,
    AuthState state = const AuthState(),
    Stream<AuthState> states = const Stream.empty(),
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    whenListen(bloc, states, initialState: state);
    final appearance = ThemeModeCubit(_ThemeStore());
    addTearDown(appearance.close);
    await appearance.select(
      brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
    );
    await tester.pumpWidget(
      RepositoryProvider<AuthRepository>.value(
        value: repository,
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: bloc),
            BlocProvider<ThemeModeCubit>.value(value: appearance),
          ],
          child: MaterialApp(
            theme: buildAppTheme(brightness: brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: screen,
          ),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> fill(WidgetTester tester, bool signup) async {
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '  person@example.com ');
    await tester.enterText(fields.at(1), 'password1');
    if (signup) await tester.enterText(fields.at(2), 'password1');
  }

  Finder submitButton(String label) =>
      find.byWidgetPredicate((w) => w is AppPillButton && w.label == label);

  for (final signup in [false, true]) {
    final mode = signup ? 'signup' : 'login';
    final screen = signup
        ? const AuthScreen(signUp: true)
        : const AuthScreen(signUp: false);
    final heading = signup ? 'Create an account' : 'Good to see you again';
    final submit = signup ? 'Create account' : 'Sign in';
    final other = signup ? 'Sign in' : 'Create account';
    for (final brightness in Brightness.values) {
      for (final size in const [
        Size(320, 640),
        Size(360, 844),
        Size(390, 844),
        Size(599, 900),
        Size(600, 960),
        Size(768, 1024),
        Size(1024, 768),
        Size(1199, 800),
        Size(1200, 750),
        Size(1440, 900),
        Size(2560, 1080),
      ]) {
        testWidgets('$mode ${brightness.name} ${size.width.toInt()} look', (
          tester,
        ) async {
          final previousPlatform = debugDefaultTargetPlatformOverride;
          debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
          try {
            await open(tester, screen, size: size, brightness: brightness);
            expect(tester.takeException(), isNull);
            // The same form, providers and actions at every size.
            expect(find.text(heading), findsOneWidget);
            expect(find.byType(TextFormField), findsNWidgets(signup ? 3 : 2));
            expect(submitButton(submit), findsOneWidget);
            expect(find.bySemanticsLabel('Continue with Google'), findsOne);
            expect(find.bySemanticsLabel('Continue with Apple'), findsOne);
            expect(
              find.text('Forgot password?'),
              signup ? findsNothing : findsOneWidget,
            );
            expect(modeChoice('Sign in'), findsOneWidget);
            expect(modeChoice('Create account'), findsOneWidget);
            expect(find.byTooltip('Appearance'), findsOneWidget);
            expect(find.byTooltip('Help'), findsOneWidget);
            expect(find.byTooltip('All sign-in options'), findsOneWidget);
            expect(
              find.textContaining('13 or older', findRichText: true),
              signup ? findsOneWidget : findsNothing,
            );
            // What differs: the dark panel, where there is room beside it.
            expect(
              find.byType(EntryPanel),
              size.width >= AppBreakpoints.expanded
                  ? findsOneWidget
                  : findsNothing,
            );
          } finally {
            debugDefaultTargetPlatformOverride = previousPlatform;
          }
        });
      }
    }

    testWidgets('$mode phone keeps its button at the bottom, above the '
        'keyboard', (tester) async {
      await open(tester, screen);
      final button = submitButton(submit);
      expect(tester.getRect(button).bottom, 844 - 20);
      expect(tester.getSize(button).height, 52);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.getRect(button).bottom, 844 - 300 - 20);
      if (signup) {
        // The age line sits by the button it belongs to.
        final consent = tester.getRect(find.byType(EntryLegalLine));
        expect(consent.bottom, lessThan(tester.getRect(button).top));
      }
    });

    testWidgets(
      '$mode submits trimmed email and unchanged password through the existing event',
      (tester) async {
        await open(tester, screen);
        await fill(tester, signup);
        final action = submitButton(submit);
        await tester.pump();
        await tester.ensureVisible(action);
        await tester.tap(action);
        await tester.pump();
        final event = verify(() => bloc.add(captureAny())).captured.single;
        if (signup) {
          expect(
            event,
            isA<AuthEmailSignUpRequested>()
                .having((e) => e.email, 'email', 'person@example.com')
                .having((e) => e.password, 'password', 'password1'),
          );
        } else {
          expect(
            event,
            isA<AuthEmailSignInRequested>()
                .having((e) => e.email, 'email', 'person@example.com')
                .having((e) => e.password, 'password', 'password1'),
          );
        }
      },
    );

    testWidgets('$mode keyboard submit and password visibility', (
      tester,
    ) async {
      await open(tester, screen);
      await fill(tester, signup);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).at(1))
            .obscureText,
        isFalse,
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      verify(() => bloc.add(any())).called(1);
    });

    testWidgets('$mode draft survives resizing across the three looks', (
      tester,
    ) async {
      await open(tester, screen);
      await fill(tester, signup);
      for (final size in const [
        Size(768, 1024),
        Size(1440, 900),
        Size(390, 844),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        final fields = tester
            .widgetList<TextFormField>(find.byType(TextFormField))
            .toList();
        expect(fields[0].controller!.text, '  person@example.com ');
        expect(fields[1].controller!.text, 'password1');
        if (signup) expect(fields[2].controller!.text, 'password1');
      }
      verifyNever(() => bloc.add(any()));
    });

    testWidgets('$mode busy disables providers, submit and mode switch', (
      tester,
    ) async {
      final previousPlatform = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        await open(
          tester,
          screen,
          state: const AuthState(isSubmitting: true),
          settle: false,
        );
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        final providers = tester.widgetList<OutlinedButton>(
          find.byType(OutlinedButton),
        );
        expect(providers, hasLength(2));
        for (final button in providers) {
          expect(button.onPressed, isNull);
        }
        expect(tester.widget<TextButton>(modeChoice(other)).onPressed, isNull);
        await tester.tap(submitButton(submit));
        verifyNever(() => bloc.add(any()));
      } finally {
        debugDefaultTargetPlatformOverride = previousPlatform;
      }
    });

    testWidgets('$mode failure retains its snackbar and dismiss event', (
      tester,
    ) async {
      await open(
        tester,
        screen,
        states: Stream.value(
          const AuthState(failure: AuthFailure.invalidCredentials()),
        ),
      );
      expect(find.text('Incorrect email or password.'), findsOneWidget);
      verify(() => bloc.add(const AuthFailureDismissed())).called(1);
    });

    for (final brightness in Brightness.values) {
      testWidgets(
        '$mode ${brightness.name} enlarged type and keyboard retain reachable actions',
        (tester) async {
          await open(
            tester,
            screen,
            size: const Size(320, 640),
            brightness: brightness,
            textScale: 2,
          );
          tester.view.viewInsets = const FakeViewPadding(bottom: 300);
          addTearDown(tester.view.resetViewInsets);
          await tester.pumpAndSettle();
          final action = submitButton(submit);
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(tester.getRect(action).bottom, lessThanOrEqualTo(340));
        },
      );

      for (final size in const [Size(768, 600), Size(1200, 750)]) {
        testWidgets(
          '$mode ${brightness.name} ${size.width.toInt()} enlarged type does not overflow',
          (tester) async {
            await open(
              tester,
              screen,
              size: size,
              brightness: brightness,
              textScale: 1.5,
            );
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  testWidgets('desktop hero stays dark in light appearance', (tester) async {
    await open(
      tester,
      const AuthScreen(signUp: false),
      size: const Size(1440, 900),
    );
    expect(
      Theme.of(tester.element(find.text(kEntryHeadline))).brightness,
      Brightness.dark,
    );
    expect(
      Theme.of(tester.element(find.byType(TextFormField).first)).brightness,
      Brightness.light,
    );
  });

  testWidgets('signup validation preserves password minimum and confirmation', (
    tester,
  ) async {
    await open(tester, const AuthScreen(signUp: true));
    await tester.enterText(find.byType(TextFormField).at(0), 'invalid');
    await tester.enterText(find.byType(TextFormField).at(1), 'short');
    await tester.enterText(find.byType(TextFormField).at(2), 'different');
    await tester.ensureVisible(submitButton('Create account'));
    await tester.tap(submitButton('Create account'));
    await tester.pump();
    expect(find.text('Enter a valid email'), findsOneWidget);
    expect(find.text('Use at least 8 characters'), findsWidgets);
    expect(find.text('Passwords do not match'), findsOneWidget);
    verifyNever(() => bloc.add(any()));
  });

  for (final size in const [Size(390, 844), Size(768, 1024), Size(1440, 900)]) {
    testWidgets(
      'iOS ${size.width.toInt()} lays out providers without Apple enabled',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          await open(tester, const AuthScreen(signUp: false), size: size);
          expect(find.bySemanticsLabel('Continue with Google'), findsOne);
          expect(find.bySemanticsLabel('Continue with Apple'), findsNothing);
          expect(tester.takeException(), isNull);
          expect(
            tester.getRect(find.widgetWithText(OutlinedButton, 'Google')).width,
            moreOrLessEquals(
              tester.getRect(submitButton('Sign in')).width,
              epsilon: 1,
            ),
          );
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }

  testWidgets(
    'provider actions use existing events and Apple keeps its availability',
    (tester) async {
      await open(tester, const AuthScreen(signUp: false));
      expect(find.bySemanticsLabel('Continue with Apple'), findsNothing);
      await tester.ensureVisible(find.text('Google'));
      await tester.tap(find.text('Google'));
      verify(() => bloc.add(const AuthGoogleSignInRequested())).called(1);
      final previousPlatform = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        await open(tester, const AuthScreen(signUp: false));
        await tester.ensureVisible(find.text('Apple'));
        await tester.tap(find.text('Apple'));
        verify(() => bloc.add(const AuthAppleSignInRequested())).called(1);
      } finally {
        debugDefaultTargetPlatformOverride = previousPlatform;
      }
    },
  );

  for (final size in const [Size(390, 844), Size(768, 1024), Size(1440, 900)]) {
    testWidgets(
      '${size.width.toInt()} mode switch navigates between existing routes',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        whenListen(
          bloc,
          const Stream<AuthState>.empty(),
          initialState: const AuthState(),
        );
        final router = GoRouter(
          initialLocation: '/sign-in',
          routes: [
            GoRoute(
              path: '/sign-in',
              builder: (_, _) => const AuthScreen(signUp: false),
            ),
            GoRoute(
              path: '/sign-up',
              builder: (_, _) => const AuthScreen(signUp: true),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          BlocProvider<AuthBloc>.value(
            value: bloc,
            child: MaterialApp.router(
              routerConfig: router,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child!,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(modeChoice('Create account'));
        await tester.tap(modeChoice('Create account'));
        await tester.pumpAndSettle();
        expect(find.text('Create an account'), findsOneWidget);
        await tester.ensureVisible(modeChoice('Sign in'));
        await tester.tap(modeChoice('Sign in'));
        await tester.pumpAndSettle();
        expect(find.text('Good to see you again'), findsOneWidget);
      },
    );
  }

  testWidgets('switching between the modes keeps what was typed and drops the '
      'last error', (tester) async {
    whenListen(
      bloc,
      Stream.value(const AuthState(failure: AuthFailure.invalidCredentials())),
      initialState: const AuthState(),
    );
    final router = GoRouter(
      initialLocation: AppRouter.signInPath,
      routes: authRoutes(),
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: bloc,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Incorrect email or password.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'a@example.com');
    await tester.tap(modeChoice('Create account'));
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.path,
      AppRouter.signUpPath,
    );
    expect(find.text('Create an account'), findsOneWidget);
    expect(find.text('a@example.com'), findsOneWidget);
    expect(find.text('Incorrect email or password.'), findsNothing);
  });

  testWidgets('the password says how strong it is and the second one whether '
      'it matches', (tester) async {
    await open(tester, const AuthScreen(signUp: true));
    final fields = find.byType(TextFormField);
    expect(find.text('At least 8 characters'), findsOneWidget);
    for (final (text, says) in [
      ('short', 'At least 8 characters'),
      ('password', 'Good'),
      ('sunrise-walk-27', 'Strong'),
    ]) {
      await tester.enterText(fields.at(1), text);
      await tester.pumpAndSettle();
      expect(find.text(says), findsOneWidget);
      expect(
        find.bySemanticsLabel('Password strength: $says'),
        findsOneWidget,
      );
    }
    await tester.enterText(fields.at(2), 'sunrise-walk-2');
    await tester.pumpAndSettle();
    expect(find.text('Passwords match'), findsNothing);
    await tester.enterText(fields.at(2), 'sunrise-walk-27');
    await tester.pumpAndSettle();
    expect(find.text('Passwords match'), findsOneWidget);
  });

  testWidgets('desktop help explains the options', (tester) async {
    await open(
      tester,
      const AuthScreen(signUp: false),
      size: const Size(1440, 900),
    );
    final help = find.byTooltip('Help');
    await tester.ensureVisible(help);
    await tester.tap(help);
    await tester.pumpAndSettle();
    expect(find.text('Getting in'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(find.text('Getting in'), findsNothing);
  });

  testWidgets(
    'reset uses real repository, keeps sign-in draft, and shows neutral confirmation',
    (tester) async {
      when(() => repository.sendPasswordResetEmail(any()))
          .thenAnswer((_) async {});
      await open(tester, const AuthScreen(signUp: false));
      await tester.enterText(
        find.byType(TextFormField).first,
        'person@example.com',
      );
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send reset link'));
      await tester.pumpAndSettle();
      verify(() => repository.sendPasswordResetEmail('person@example.com'))
          .called(1);
      expect(
        find.textContaining('If an account uses that email'),
        findsOneWidget,
      );
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('person@example.com'), findsOneWidget);
    },
  );

  testWidgets('appearance follows System and preserves form input and focus', (
    tester,
  ) async {
    final store = _ThemeStore();
    final appearance = ThemeModeCubit(store);
    addTearDown(appearance.close);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    whenListen(
      bloc,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(),
    );
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: bloc),
          BlocProvider<ThemeModeCubit>.value(value: appearance),
        ],
        child: BlocBuilder<ThemeModeCubit, ThemeMode>(
          builder: (_, mode) => MaterialApp(
            theme: appLightTheme,
            darkTheme: appDarkTheme,
            themeMode: mode,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: const AuthScreen(signUp: false),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final email = find.byType(TextFormField).first;
    await tester.enterText(email, 'person@example.com');
    final focus = tester
        .widget<EditableText>(
          find.descendant(of: email, matching: find.byType(EditableText)),
        )
        .focusNode;
    await appearance.select(ThemeMode.dark);
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isTrue);
    expect(find.text('person@example.com'), findsOneWidget);
    expect(store.saved, 'dark');
    expect(Theme.of(tester.element(email)).brightness, Brightness.dark);
    await appearance.select(ThemeMode.system);
    await tester.pumpAndSettle();
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(appearance.state, ThemeMode.system);
    expect(Theme.of(tester.element(email)).brightness, Brightness.dark);
    final restored = ThemeModeCubit(store);
    await restored.load();
    expect(restored.state, ThemeMode.system);
    await restored.close();
    await tester.ensureVisible(find.byTooltip('Appearance'));
    await tester.tap(find.byTooltip('Appearance'));
    await tester.pumpAndSettle();
    final light = find.widgetWithText(PopupMenuItem<ThemeMode>, 'Light');
    await tester.ensureVisible(light);
    await tester.pumpAndSettle();
    await tester.tap(light.hitTestable());
    await tester.pumpAndSettle();
    expect(appearance.state, ThemeMode.light);
    expect(store.saved, 'light');
    expect(find.text('person@example.com'), findsOneWidget);
  });

  testWidgets('only signup retains the age consent', (tester) async {
    await open(tester, const AuthScreen(signUp: false));
    final age = find.textContaining('13 or older', findRichText: true);
    expect(age, findsNothing);
    await open(tester, const AuthScreen(signUp: true));
    expect(age, findsOneWidget);
  });

  // Auth audit P2-2 / Phase 3: the pending-link note.
  group('pending account link', () {
    for (final signup in [false, true]) {
      final mode = signup ? 'signup' : 'login';
      final screen = signup
          ? const AuthScreen(signUp: true)
          : const AuthScreen(signUp: false);
      for (final brightness in Brightness.values) {
        for (final size in const [
          Size(320, 640),
          Size(390, 844),
          Size(768, 1024),
          Size(1440, 900),
          Size(2560, 1080),
        ]) {
          testWidgets(
            '$mode ${brightness.name} ${size.width.toInt()} shows the note once',
            (tester) async {
              await open(
                tester,
                screen,
                size: size,
                brightness: brightness,
                state: const AuthState(
                  status: AuthStatus.unauthenticated,
                  linkPending: true,
                ),
              );
              expect(tester.takeException(), isNull);
              expect(find.text(kLinkPendingTitle), findsOneWidget);
              expect(find.text(kLinkPendingBody), findsOneWidget);
              // Neutral: names no method and no provider.
              for (final word in ['password', 'Google', 'Apple']) {
                expect(
                  find
                      .textContaining(word, findRichText: true)
                      .evaluate()
                      .where(
                        (e) =>
                            e.widget is Text &&
                            ((e.widget as Text).data ?? '').startsWith(
                              'This email',
                            ),
                      ),
                  isEmpty,
                );
              }
              expect(
                find.widgetWithText(AppPillButton, 'Sign in instead'),
                signup ? findsOneWidget : findsNothing,
              );
              expect(
                find.widgetWithText(AppPillButton, 'Not now'),
                findsOneWidget,
              );
            },
          );
        }
      }

      testWidgets('$mode "Not now" dismisses the pending link', (tester) async {
        await open(
          tester,
          screen,
          state: const AuthState(
            status: AuthStatus.unauthenticated,
            linkPending: true,
          ),
        );
        final notNow = find.widgetWithText(AppPillButton, 'Not now');
        await tester.ensureVisible(notNow);
        tester.widget<AppPillButton>(notNow).onPressed!();
        verify(() => bloc.add(const AuthPendingLinkDismissed())).called(1);
      });
    }

    testWidgets('the conflict failure is not repeated in the error line', (
      tester,
    ) async {
      const pending = AuthState(
        status: AuthStatus.unauthenticated,
        linkPending: true,
        failure: AuthFailure.accountExistsWithDifferentMethod(),
      );
      await open(
        tester,
        const AuthScreen(signUp: false),
        states: Stream.value(pending),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(const AuthFailure.accountExistsWithDifferentMethod().message),
        findsNothing,
      );
      verify(() => bloc.add(const AuthFailureDismissed())).called(1);
    });
  });

  // Phase 3: Android tap targets (48 dp) and labelled targets on the phone
  // layout (the reference) in both themes, with and without the pending-link
  // note. Text contrast is pinned on the tokens (auth_contrast_test.dart):
  // the screen-level guideline reads the two-colour headline as text on
  // text.
  group('accessibility guidelines', () {
    for (final signup in [false, true]) {
      final mode = signup ? 'signup' : 'login';
      final screen = signup
          ? const AuthScreen(signUp: true)
          : const AuthScreen(signUp: false);
      for (final brightness in Brightness.values) {
        for (final linkPending in [false, true]) {
          testWidgets(
            '$mode ${brightness.name}${linkPending ? ' link note' : ''}',
            (tester) async {
              final handle = tester.ensureSemantics();
              await open(
                tester,
                screen,
                brightness: brightness,
                state: AuthState(
                  status: AuthStatus.unauthenticated,
                  linkPending: linkPending,
                ),
              );
              await expectLater(
                tester,
                meetsGuideline(androidTapTargetGuideline),
              );
              await expectLater(
                tester,
                meetsGuideline(labeledTapTargetGuideline),
              );
              handle.dispose();
            },
          );
        }
      }
    }
  });
}
