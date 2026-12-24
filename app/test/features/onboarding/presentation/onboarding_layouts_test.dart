import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/onboarding/domain/handle_rules.dart'
    show HandleCheckStatus;
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/onboarding/presentation/create_profile_screen.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/helpers/app_fonts.dart';
import '../../../support/helpers/geometry.dart';

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockAuth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

/// Create profile at phone, tablet and desktop widths.
void main() {
  const phone = Size(390, 844);
  // Portrait tablet: the auth frame's centred column (the split starts
  // at 840 dp).
  const tablet = Size(768, 1024);
  const desktop = Size(1440, 900);

  setUpAll(() async {
    await loadAppFonts();
    registerFallbackValue(const OnboardingHandleChanged(''));
    registerFallbackValue(const AuthSignOutRequested());
  });

  late _MockOnboarding bloc;
  late _MockAuth auth;

  setUp(() {
    bloc = _MockOnboarding();
    auth = _MockAuth();
    whenListen(
      auth,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(),
    );
    when(() => auth.add(any())).thenReturn(null);
    whenListen(
      bloc,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(
        status: OnboardingStatus.profileRequired,
        handle: 'kaif',
        displayName: 'Kaif',
        handleCheckStatus: HandleCheckStatus.available,
      ),
    );
  });

  Future<void> open(
    WidgetTester tester, {
    required Size size,
    double textScale = 1,
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const CreateProfileScreen()),
        GoRoute(
          path: AppRouter.onboardingDeletePath,
          builder: (_, _) => const Scaffold(body: Text('delete stub')),
        ),
      ],
    );
    final screen = MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>.value(value: auth),
        BlocProvider<OnboardingBloc>.value(value: bloc),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: buildAppTheme(brightness: Brightness.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    );
    await tester.pumpWidget(screen);
    // A spinner (Continue in flight) never settles.
    settle ? await tester.pumpAndSettle() : await tester.pump();
  }

  Finder cont() => find.widgetWithText(AppPillButton, 'Continue');

  testWidgets('phone: Sign out at the top, Continue pinned to the bottom and '
      'above the keyboard, the name before the handle before the bio', (
    tester,
  ) async {
    await open(tester, size: phone);
    expect(find.text('Create your profile'), findsOneWidget);
    expect(
      tester.getRect(find.widgetWithText(AppPillButton, 'Sign out')).bottom,
      lessThan(tester.getRect(find.text('Create your profile')).top),
    );
    final button = tester.getRect(cont());
    expect(button.width, phone.width - 40);
    expect(button.bottom, phone.height - 20);
    double top(String label) => tester.getRect(find.text(label)).top;
    expect(top('Display name'), lessThan(top('Handle')));
    expect(top('Handle'), lessThan(top('Bio')));
    expect(find.text('Handle is available'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.getRect(cont()).bottom, phone.height - 300 - 20);
  });

  testWidgets('a taken handle says so; tapping an idea fills it in', (
    tester,
  ) async {
    whenListen(
      bloc,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(
        status: OnboardingStatus.profileRequired,
        displayName: 'Kaif',
        handle: 'falkon1',
        handleCheckStatus: HandleCheckStatus.unavailable,
        handleCheckMessage: 'That handle is taken.',
        handleSuggestions: ['kaif_builds', 'kaif_plans', 'kaif26'],
      ),
    );
    await open(tester, size: phone);
    expect(tester.widget<AppPillButton>(cont()).onPressed, isNull);
    expect(find.text('That handle is taken.'), findsOneWidget);
    await tester.tap(find.text('@kaif_builds'));
    await tester.pump();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('field-Handle')))
          .controller
          ?.text,
      'kaif_builds',
    );
    verify(() => bloc.add(any(that: isA<OnboardingHandleChanged>()))).called(1);
  });

  testWidgets(
    'tablet: one card in the middle; desktop: the profile beside it',
    (tester) async {
      await open(tester, size: tablet);
      expect(
        tester.getRect(cont()).center.dx,
        moreOrLessEquals(tablet.width / 2),
      );
      expect(find.text('How others will see you'), findsNothing);
      await open(tester, size: desktop);
      final preview = find.text('How others will see you');
      expect(preview, findsOneWidget);
      expect(
        tester.getRect(preview).left,
        greaterThan(tester.getRect(cont()).right),
      );
    },
  );

  testWidgets('says which step it is of every step there can be', (
    tester,
  ) async {
    await open(tester, size: phone);
    expect(find.bySemanticsLabel('Step 1 of 4'), findsOneWidget);
  });

  testWidgets('the bio is optional and counted', (tester) async {
    await open(tester, size: phone);
    expect(find.text('Optional'), findsOneWidget);
    expect(find.text('0 / 160'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('field-Bio')), 'Hello');
    verify(
      () => bloc.add(
        any(
          that: isA<OnboardingBioChanged>().having(
            (e) => e.bio,
            'bio',
            'Hello',
          ),
        ),
      ),
    ).called(1);
  });

  testWidgets('the same actions at every width', (tester) async {
    for (final size in [phone, tablet, desktop]) {
      await open(tester, size: size);
      await tester.tap(cont());
      final delete = find.widgetWithText(AppPillButton, 'Delete account');
      await tester.ensureVisible(delete);
      await tester.pumpAndSettle();
      await tester.tap(delete);
      await tester.pumpAndSettle();
      expect(find.text('delete stub'), findsOneWidget);
    }
    verify(() => bloc.add(const OnboardingProfileSubmitted())).called(3);
  });

  testWidgets('while Continue is in flight the fields and suggestions are '
      'locked at every width (onboarding audit P3)', (tester) async {
    whenListen(
      bloc,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(
        status: OnboardingStatus.profileRequired,
        displayName: 'Kaif',
        handle: 'falkon1',
        handleCheckStatus: HandleCheckStatus.unavailable,
        handleCheckMessage: 'That handle is taken.',
        handleSuggestions: ['kaif_builds'],
        isSubmitting: true,
      ),
    );
    for (final size in [phone, tablet, desktop]) {
      await open(tester, size: size, settle: false);
      final fields = tester.widgetList<TextField>(find.byType(TextField));
      expect(fields, isNotEmpty, reason: '$size');
      for (final field in fields) {
        expect(field.enabled, isFalse, reason: '$size');
      }
      final chip = find.textContaining('@kaif_builds');
      expect(chip, findsOneWidget, reason: '$size');
      await tester.tap(chip, warnIfMissed: false);
      await tester.pump();
      verifyNever(() => bloc.add(any(that: isA<OnboardingHandleChanged>())));
    }
  });

  testWidgets('the display name stops at 50 characters at every width '
      '(audit P3-12)', (tester) async {
    for (final size in [phone, tablet, desktop]) {
      await open(tester, size: size);
      // The display name is the first field at every width.
      final name = find.byType(TextField).first;
      await tester.enterText(name, 'a' * 51);
      await tester.pump();
      expect(tester.widget<TextField>(name).controller!.text, 'a' * 50);
    }
  });

  testWidgets('phone at text scale 2.0: no overflow', (tester) async {
    await open(tester, size: phone, textScale: 2);
    expectNoOverflow(tester);
  });
}
