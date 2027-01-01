import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/shell/app_drawer.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';

// How the phone's account drawer looks with everything in it. Wider windows
// have the rail instead.

class _Onboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _Graph extends Mock implements GraphRepository {}

void main() {
  setUpAll(loadScreenFonts);

  pictureScreen('drawer', (tester, look) async {
    tester.view.physicalSize = look.size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = look.textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final onboarding = _Onboarding();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        pendingFollowRequestCount: 2,
        enabledFeatures: const {
          'posts',
          'bookmarks',
          'lists',
          'communities',
          'graph',
          'rankings',
          'shells',
          'full_story',
        },
        profile: identity.Profile(
          userId: 'u1',
          handle: 'alice',
          displayName: 'Alice Rao',
          isPrivate: true,
          subscriptionVerified: true,
          followingCount: Int64(120),
          followersCount: Int64(348),
        ),
      ),
    );
    final graph = _Graph();
    when(() => graph.followRequestsUnavailable).thenReturn(false);
    final scaffold = GlobalKey<ScaffoldState>();
    await tester.pumpWidget(
      RepositoryProvider<GraphRepository>.value(
        value: graph,
        child: BlocProvider<OnboardingBloc>.value(
          value: onboarding,
          child: MaterialApp(
            theme: look.brightness == Brightness.dark
                ? appDarkTheme
                : appLightTheme,
            home: Scaffold(
              key: scaffold,
              drawer: const AppDrawer(),
              body: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
    scaffold.currentState!.openDrawer();
    await tester.pumpAndSettle();
  }, looks: const [kPhoneLight, kPhoneDark, kPhoneLargeText]);
}
