import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/media/data/image/image_picker_service.dart';
import 'package:dzeroth/features/onboarding/domain/handle_rules.dart'
    show HandleCheckStatus;
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/onboarding/presentation/create_profile_screen.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/features/auth/presentation/widgets/entry_page.dart';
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

class _MockImagePicker extends Mock implements ImagePickerService {}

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
    ImagePickerService? imagePicker,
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
    await tester.pumpWidget(
      imagePicker == null
          ? screen
          : RepositoryProvider<ImagePickerService>.value(
              value: imagePicker,
              child: screen,
            ),
    );
    // A spinner (Continue in flight) never settles.
    settle ? await tester.pumpAndSettle() : await tester.pump();
  }

  Finder cont(Size size) => size == phone
      ? find.widgetWithText(AppPillButton, 'Continue')
      : find.widgetWithText(AppPillButton, 'Continue');

  testWidgets('phone: Sign out below Continue, actions pinned to the bottom, '
      'the name before the handle', (tester) async {
    await open(tester, size: phone);
    expect(find.text('Create your profile.'), findsOneWidget);
    expect(
      tester.getRect(find.widgetWithText(AppPillButton, 'Sign out')).top,
      greaterThan(tester.getRect(cont(phone)).bottom),
    );
    expect(tester.getRect(cont(phone)), const Rect.fromLTWH(20, 720, 350, 52));
    expect(
      tester.getRect(find.text('Display name')).top,
      lessThan(tester.getRect(find.text('Handle')).top),
    );
    expect(find.text('Handle is available'), findsOneWidget);
  });

  testWidgets('phone: taken handle, suggestions and photo action', (
    tester,
  ) async {
    final imagePicker = _MockImagePicker();
    when(imagePicker.pickAvatar).thenAnswer((_) async => null);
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
    await open(tester, size: phone, imagePicker: imagePicker);
    expect(tester.widget<AppPillButton>(cont(phone)).onPressed, isNull);
    expect(find.text('That handle is taken.'), findsOneWidget);
    final photo = find.byKey(const ValueKey('photo-step-circle'));
    expect(tester.getRect(photo), const Rect.fromLTWH(20, 178, 84, 84));
    await tester.tap(photo);
    await tester.pumpAndSettle();
    verify(imagePicker.pickAvatar).called(1);

    await tester.tap(find.widgetWithText(AppFilterPill, '@kaif_builds'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller?.text,
      'kaif_builds',
    );
    verify(() => bloc.add(any(that: isA<OnboardingHandleChanged>()))).called(1);
  });

  testWidgets('tablet and desktop offer the photo inline, like the phone '
      '(audit P3-14)', (tester) async {
    final imagePicker = _MockImagePicker();
    when(imagePicker.pickAvatar).thenAnswer((_) async => null);
    for (final size in [tablet, desktop]) {
      await open(tester, size: size, imagePicker: imagePicker);
      final photo = find.byKey(const ValueKey('photo-step-circle'));
      expect(photo, findsOneWidget);
      expect(find.text('Add a photo'), findsOneWidget);
      // Above the display name, as on the phone.
      expect(
        tester.getRect(photo).bottom,
        lessThan(tester.getRect(find.byType(TextField).first).top),
      );
      await tester.tap(photo);
      await tester.pumpAndSettle();
    }
    verify(imagePicker.pickAvatar).called(2);
  });

  testWidgets('without a photo picker the wide layout shows no photo row', (
    tester,
  ) async {
    await open(tester, size: desktop);
    expect(find.byKey(const ValueKey('photo-step-circle')), findsNothing);
  });

  testWidgets('tablet: one centred column, Sign out under Continue', (
    tester,
  ) async {
    await open(tester, size: tablet);
    final column = tester.getRect(cont(tablet));
    expect(column.width, AppAuthLayout.tabletFormWidth);
    expect(column.center.dx, moreOrLessEquals(tablet.width / 2));
    expect(
      tester.getRect(find.widgetWithText(AppPillButton, 'Sign out')).top,
      greaterThan(column.bottom),
    );
  });

  testWidgets('desktop: the panel beside the form, Sign out under Continue', (
    tester,
  ) async {
    await open(tester, size: desktop);
    expect(find.byType(EntryPanel), findsOneWidget);
    expect(tester.getRect(cont(desktop)).left, greaterThan(desktop.width * .5));
    expect(
      tester.getRect(find.widgetWithText(AppPillButton, 'Sign out')).top,
      greaterThan(tester.getRect(cont(desktop)).bottom),
    );
  });

  testWidgets('the same actions at every width', (tester) async {
    for (final size in [phone, tablet, desktop]) {
      await open(tester, size: size);
      await tester.tap(cont(size));
      final delete = find.widgetWithText(AppPillButton, 'Delete account');
      if (size == phone) {
        expect(delete.hitTestable(), findsNothing);
        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(0, -80),
        );
        await tester.pumpAndSettle();
      }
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
