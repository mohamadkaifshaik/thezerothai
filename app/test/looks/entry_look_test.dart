import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/states/splash_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/onboarding/presentation/session_error_screen.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/not_found_rig.dart';
import '../support/rigs/search_field_rig.dart';

// How the app opens, and how the pages look when it cannot go on.
void main() {
  setUpAll(loadScreenFonts);

  Future<void> open(
    WidgetTester tester,
    ScreenLook look,
    Widget page, {
    bool still = false,
  }) async {
    tester.view.physicalSize = look.size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(brightness: look.brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(look.textScale),
            disableAnimations: still,
          ),
          child: child!,
        ),
        home: page,
      ),
    );
  }

  pictureScreen('splash_slow', (tester, look) async {
    await open(tester, look, const SplashScreen(), still: true);
    await tester.pump(AppAuthLayout.splashLoaderDelay);
    await tester.pumpAndSettle();
  }, looks: const [kPhoneLight, kDesktopDark, kPhoneLargeText]);

  pictureScreen('session_error', (tester, look) async {
    final bloc = MockSearchOnboardingBloc();
    whenListen(
      bloc,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(
        status: OnboardingStatus.error,
        error: NetworkException('offline'),
      ),
    );
    await open(
      tester,
      look,
      BlocProvider<OnboardingBloc>.value(
        value: bloc,
        child: const SessionErrorScreen(),
      ),
    );
    await tester.pumpAndSettle();
  }, looks: const [...kScreenLooks, kPhoneLargeText]);

  pictureScreen('not_found', (tester, look) async {
    await NotFoundRig(plans: notFoundPlans()).pump(
      tester,
      size: look.size,
      brightness: look.brightness,
      textScale: look.textScale,
    );
  }, looks: const [...kScreenLooks, kPhoneLargeText]);
}
