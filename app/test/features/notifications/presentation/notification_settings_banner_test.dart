import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/data/push_messaging.dart';
import 'package:dzeroth/features/notifications/domain/notification_prefs.dart';
import 'package:dzeroth/features/notifications/domain/notifications_feature_flag.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/notification_settings_messages.dart';
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/fakes/fake_push_messaging.dart';
import '../../../support/rigs/settings_tablet_rig.dart';

class _Notifications extends Mock implements NotificationsRepository {}

/// The note at the top of Notification settings while the device blocks push.
void main() {
  setUpAll(() => registerFallbackValue(DevicePlatform.DEVICE_PLATFORM_ANDROID));

  Future<FakePushMessaging> open(
    WidgetTester tester,
    PushPermission permission, {
    bool canOpenSettings = true,
  }) async {
    final messaging = FakePushMessaging(currentPermission: permission)
      ..canOpenSettings = canOpenSettings;
    final notifications = _Notifications();
    when(() => notifications.enabled).thenReturn(true);
    when(() => notifications.deviceId(any())).thenAnswer((_) async => 'd');
    when(
      () => notifications.registerDevice(
        idempotencyKey: any(named: 'idempotencyKey'),
        deviceId: any(named: 'deviceId'),
        fcmToken: any(named: 'fcmToken'),
        platform: any(named: 'platform'),
      ),
    ).thenAnswer((_) async {});
    when(notifications.getPushPrefs).thenAnswer(
      (_) async => const NotificationPushPrefs(
        plans: true,
        mentionsReplies: true,
        likesReposts: true,
        followers: true,
        messages: true,
      ),
    );
    final push = PushCubit(messaging: messaging, repository: notifications);
    addTearDown(push.close);
    await push.start();
    await SettingsTabletRig().pump(
      tester,
      width: 390,
      height: 1200,
      location: AppRouter.notificationSettingsPath,
      flags: {
        ...kSettingsTabletFlags,
        kFeatureNotifications,
        kFeatureNotificationPrefs,
      },
      notifications: notifications,
      blocs: [BlocProvider<PushCubit>.value(value: push)],
    );
    return messaging;
  }

  testWidgets('allowed: no note', (tester) async {
    await open(tester, PushPermission.granted);
    expect(find.text(kPushBlocked), findsNothing);
  });

  testWidgets('never asked: Turn on asks the system', (tester) async {
    final messaging = await open(tester, PushPermission.notDetermined);
    await tester.tap(find.text(kPushBlockedAction));
    await tester.pumpAndSettle();
    expect(messaging.permissionRequests, 1);
    expect(messaging.settingsOpened, 0);
    expect(find.text(kPushBlocked), findsNothing);
  });

  testWidgets('refused: Turn on opens the system settings', (tester) async {
    final messaging = await open(tester, PushPermission.denied);
    await tester.tap(find.text(kPushBlockedAction));
    await tester.pumpAndSettle();
    expect(messaging.settingsOpened, 1);
    expect(messaging.permissionRequests, 0);
  });

  testWidgets('refused in a browser: the note alone', (tester) async {
    await open(tester, PushPermission.denied, canOpenSettings: false);
    expect(find.text(kPushBlocked), findsOneWidget);
    expect(find.text(kPushBlockedAction), findsNothing);
  });
}
