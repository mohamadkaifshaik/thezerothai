import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/notifications/domain/notification_prefs.dart';
import 'package:dzeroth/features/notifications/domain/notifications_feature_flag.dart';
import 'package:dzeroth/features/notifications/presentation/widgets/notification_settings_action.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../../support/helpers/ui_tooltip_finder.dart';

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

/// The gear in the Notifications header.
void main() {
  Future<GoRouter> pump(WidgetTester tester, Set<String> flags) async {
    final onboarding = _MockOnboarding();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: flags,
      ),
    );
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            appBar: AppBar(actions: const [NotificationSettingsAction()]),
          ),
        ),
        GoRoute(
          path: AppRouter.notificationSettingsPath,
          builder: (context, state) => const Scaffold(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      BlocProvider<OnboardingBloc>.value(
        value: onboarding,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  for (final (flags, shown) in [
    (<String>{}, false),
    ({kFeatureNotifications}, false),
    ({kFeatureNotificationPrefs}, false),
    ({kFeatureNotifications, kFeatureNotificationPrefs}, true),
  ]) {
    testWidgets('flags $flags', (tester) async {
      await pump(tester, flags);
      expect(
        find.byUiTooltip('Notification settings'),
        shown ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets('the gear pushes its settings page', (tester) async {
    final router = await pump(tester, {
      kFeatureNotifications,
      kFeatureNotificationPrefs,
    });
    await tester.tap(find.byUiTooltip('Notification settings'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, AppRouter.notificationSettingsPath);
  });
}
