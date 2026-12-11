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
    await tester.pumpAndSettle();
  }

  Finder cont(Size size) => size == phone
      ? find.widgetWithText(FilledButton, 'Continue')
      : find.widgetWithText(AppPillButton, 'Continue');

  testWidgets('phone: Sign out below Continue, actions pinned to the bottom, '
      'the name before the handle', (tester) async {
    await open(tester, size: phone);
    expect(find.text('Create your profile.'), findsOneWidget);
    expect(
      tester.getRect(find.widgetWithText(TextButton, 'Sign out')).top,
      greaterThan(tester.getRect(cont(phone)).bottom),
    );
    expect(tester.getRect(cont(phone)), const Rect.fromLTWH(20, 726, 350, 54));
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
    expect(tester.widget<FilledButton>(cont(phone)).onPressed, isNull);
    expect(find.text('That handle is taken.'), findsOneWidget);
    final photo = find.byKey(const ValueKey('photo-step-circle'));
    expect(tester.getRect(photo), const Rect.fromLTWH(20, 178, 84, 84));
    await tester.tap(photo);
    await tester.pumpAndSettle();
    verify(imagePicker.pickAvatar).called(1);

    await tester.tap(find.widgetWithText(TextButton, '@kaif_builds'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller?.text,
      'kaif_builds',
    );
    verify(() => bloc.add(any(that: isA<OnboardingHandleChanged>()))).called(1);
  });

  testWidgets('tablet: one centred column, Sign out under Continue', (
    tester,
  ) async {
    await open(tester, size: tablet);
    final column = tester.getRect(cont(tablet));
    expect(column.width, AppAuthLayout.tabletFormWidth);
    expect(column.center.dx, moreOrLessEquals(tablet.width / 2));
    expect(
      tester.getRect(find.widgetWithText(TextButton, 'Sign out')).top,
      greaterThan(column.bottom),
    );
  });

  testWidgets('desktop: the hero beside the form, Sign out under Continue', (
    tester,
  ) async {
    await open(tester, size: desktop);
    expect(find.textContaining('Pick a handle.'), findsOneWidget);
    expect(tester.getRect(cont(desktop)).left, greaterThan(desktop.width * .6));
    expect(
      tester.getRect(find.widgetWithText(TextButton, 'Sign out')).top,
      greaterThan(tester.getRect(cont(desktop)).bottom),
    );
  });

  testWidgets('the same actions at every width', (tester) async {
    for (final size in [phone, tablet, desktop]) {
      await open(tester, size: size);
      await tester.tap(cont(size));
      final delete = find.widgetWithText(TextButton, 'Delete account');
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

  testWidgets('phone at text scale 2.0: no overflow', (tester) async {
    await open(tester, size: phone, textScale: 2);
    expectNoOverflow(tester);
  });
}
