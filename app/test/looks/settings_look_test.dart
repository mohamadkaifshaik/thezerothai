import 'package:dzeroth/core/theme/text_size_cubit.dart';
import 'package:dzeroth/features/account/data/account_repository.dart';
import 'package:dzeroth/features/location/domain/location_feature_flag.dart';
import 'package:dzeroth/features/location/domain/location_models.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/groups/domain/groups_feature_flag.dart';
import 'package:dzeroth/features/beacons/domain/beacons_feature_flag.dart';
import 'package:dzeroth/features/communities/domain/communities_feature_flag.dart';
import 'package:dzeroth/features/notifications/data/message_preview_setting.dart';
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/data/push_messaging.dart';
import 'package:dzeroth/features/notifications/domain/notification_prefs.dart';
import 'package:dzeroth/features/notifications/domain/notifications_feature_flag.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/social_previews_cubit.dart';
import 'package:dzeroth/features/settings/data/device_storage_usage.dart';
import 'package:dzeroth/features/settings/data/own_privacy_store.dart';
import 'package:dzeroth/features/settings/domain/message_privacy.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:dzeroth/features/settings/presentation/bloc/undo_send_cubit.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../support/fakes/fake_location_repository.dart';
import '../support/fakes/fake_network_type_service.dart';
import '../support/fakes/fake_push_messaging.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/settings_tablet_rig.dart';

// How the Settings pages look.

class _Accounts extends Mock implements AccountRepository {}

/// Signed in on two devices, both seen today.
_Accounts _signedInTwice() {
  final accounts = _Accounts();
  when(accounts.listSessions).thenAnswer(
    (_) async => [
      identity.AccountSession(id: '1', current: true),
      identity.AccountSession(
        id: '2',
        platform: identity.SessionPlatform.SESSION_PLATFORM_WEB,
        signedInAt: Timestamp.fromDateTime(DateTime.utc(2024, 3, 3, 12)),
        lastSeenAt: Timestamp.fromDateTime(DateTime.now().toUtc()),
      ),
    ],
  );
  return accounts;
}

class _Store implements DataUsageStore {
  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}

class _TextSizes implements TextSizeStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}

class _Notifications extends Mock implements NotificationsRepository {}

class _NoSocialPreviews implements SocialPreviewsStore {
  @override
  Future<bool?> read() async => null;

  @override
  Future<void> write(bool enabled) async {}
}

class _NoPreviews implements MessagePreviewStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String? alias) async {}
}

class _Storage implements DeviceStorageUsage {
  @override
  Future<DeviceStorageBytes> read() async =>
      (images: 288000000, messages: 24000000, speech: 0);

  @override
  Future<void> clearImages() async {}
}

void main() {
  setUpAll(loadScreenFonts);

  Future<void> open(
    WidgetTester tester,
    ScreenLook look, {
    String location = '/settings',
  }) async {
    final dataUsage = DataUsageCubit(
      _Store(),
      FakeNetworkTypeService(),
      deviceStorage: _Storage(),
    );
    addTearDown(dataUsage.close);
    await dataUsage.load();
    final textSize = TextSizeCubit(_TextSizes());
    addTearDown(textSize.close);
    final undoSend = UndoSendCubit(_Store());
    addTearDown(undoSend.close);
    await SettingsTabletRig().pump(
      tester,
      location: location,
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      textDirection: look.direction,
      dataUsage: dataUsage,
      textSize: textSize,
      undoSend: undoSend,
      flags: {...kSettingsTabletFlags, 'sign_in_methods', kFeatureLocation},
      locationRepo: FakeLocationRepository(),
    );
  }

  pictureScreen('settings', open, looks: [...kScreenLooks, kPhoneLargeText]);
  for (final category in ['account', 'privacy', 'display', 'about']) {
    pictureScreen(
      'settings_$category',
      (tester, look) => open(tester, look, location: '/settings?c=$category'),
      looks: category == 'account'
          ? const [...kScreenLooks, kPhoneLargeText]
          : const [kPhoneLight, kDesktopDark],
    );
  }
  graph.UserListItem person(String name, String handle, DateTime? since) =>
      graph.UserListItem(
        user: common.AuthorSnapshot(
          userId: 'u-$handle',
          handle: handle,
          displayName: name,
        ),
        since: since == null ? null : Timestamp.fromDateTime(since),
      );
  for (final list in ['blocked', 'muted']) {
    pictureScreen(
      'settings_$list',
      (tester, look) => SettingsTabletRig().pump(
        tester,
        location: '/settings/$list',
        width: look.width,
        height: look.height,
        brightness: look.brightness,
        textScale: look.textScale,
        blocked: [
          person('Nikhil Bose', 'nikb', DateTime(2026, 12, 12, 12)),
          person('Arjun Das', 'arjund', DateTime(2026, 11, 3, 12)),
        ],
        muted: [
          person('Dev Shah', 'devshah', null),
          person('Leela Thomas', 'leela', DateTime(2026, 12, 8, 12)),
          person('Rahul Nair', 'rahuln', DateTime(2026, 11, 30, 12)),
        ],
      ),
      looks: list == 'blocked'
          ? const [...kScreenLooks, kPhoneLargeText]
          : const [kPhoneLight],
    );
  }
  pictureScreen('settings_messages', (tester, look) async {
    final previews = MessagePreviewSetting(_NoPreviews());
    await SettingsTabletRig().pump(
      tester,
      location: '/settings/messages',
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      flags: const {
        ...kSettingsTabletFlags,
        kFeatureMessaging,
        kFeatureReadReceipts,
        kFeatureDmPolicy,
        kFeatureGroups,
        kFeatureAndroidPushPreview,
      },
      ownPrivacy: OwnPrivacyStore()
        ..record(
          identity.Profile(
            userId: 'u-alice',
            readReceipts: true,
            dmPolicy: identity.DmPolicy.DM_POLICY_FOLLOWING_ONLY,
          ),
        ),
      providers: [
        RepositoryProvider<MessagePreviewSetting>.value(value: previews),
      ],
    );
  }, looks: const [...kScreenLooks, kPhoneLargeText]);
  for (final (name, location) in [
    ('settings_location', '/settings/location'),
    ('settings_location_consent', '/settings/location/consent'),
  ]) {
    pictureScreen(
      name,
      (tester, look) => SettingsTabletRig().pump(
        tester,
        location: location,
        width: look.width,
        height: look.height,
        brightness: look.brightness,
        textScale: look.textScale,
        flags: const {...kSettingsTabletFlags, kFeatureLocation},
        locationRepo: FakeLocationRepository(
          settings: LocationSettingsData(
            area: fakeAreaOne,
            consent: ConsentInfo(
              granted: true,
              copyVersion: 2,
              at: DateTime(2026, 3, 3, 12),
            ),
          ),
        ),
      ),
      looks: const [...kScreenLooks, kPhoneLargeText],
    );
  }
  pictureScreen('settings_handle', (tester, look) async {
    await open(tester, look, location: '/settings/handle');
    await tester.enterText(
      find.byKey(const ValueKey('field-New handle')),
      'alicesketches',
    );
    await tester.pump(const Duration(seconds: 1));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.text('Change to @alicesketches'), findsOneWidget);
  }, looks: [...kScreenLooks, kPhoneLargeText]);
  pictureScreen('settings_sign_in_methods', (tester, look) async {
    final rig = SettingsTabletRig();
    when(rig.identityRepository.listSignInMethods).thenAnswer(
      (_) async => [
        for (final (provider, confirmed, current) in [
          ('google.com', true, true),
          ('password', true, false),
          ('apple.com', false, false),
        ])
          identity.SignInMethod(
            providerId: provider,
            email: 'ira@example.com',
            methodRef: provider,
            current: current,
            state: confirmed
                ? identity.SignInMethodState.SIGN_IN_METHOD_STATE_CONFIRMED
                : identity.SignInMethodState.SIGN_IN_METHOD_STATE_UNCONFIRMED,
          ),
      ],
    );
    await rig.pump(
      tester,
      location: '/settings/sign-in-methods',
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      flags: {...kSettingsTabletFlags, 'sign_in_methods', 'device_sign_out'},
      accounts: _signedInTwice(),
    );
  }, looks: [...kScreenLooks, kPhoneLargeText]);
  pictureScreen(
    'settings_data_usage',
    (tester, look) => open(tester, look, location: '/settings/data-usage'),
    looks: const [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen('settings_notifications', (tester, look) async {
    final notifications = _Notifications();
    when(notifications.getPushPrefs).thenAnswer(
      (_) async => const NotificationPushPrefs(
        plans: true,
        mentionsReplies: true,
        likesReposts: false,
        followers: true,
        messages: true,
        quietHours: QuietHours(
          startMinute: 22 * 60,
          endMinute: 7 * 60,
          timeZone: 'UTC+00:00',
        ),
      ),
    );
    when(() => notifications.enabled).thenReturn(true);
    final push = PushCubit(
      messaging: FakePushMessaging(currentPermission: PushPermission.denied),
      repository: notifications,
    );
    addTearDown(push.close);
    await push.start();
    final previews = SocialPreviewsCubit(_NoSocialPreviews());
    addTearDown(previews.close);
    await SettingsTabletRig().pump(
      tester,
      location: '/settings/notifications',
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      flags: const {
        ...kSettingsTabletFlags,
        kFeatureNotifications,
        kFeatureNotificationPrefs,
        kFeatureMessaging,
        kFeatureBeacons,
        kFeatureCommunities,
      },
      notifications: notifications,
      blocs: [
        BlocProvider<PushCubit>.value(value: push),
        BlocProvider<SocialPreviewsCubit>.value(value: previews),
      ],
    );
  }, looks: const [...kScreenLooks, kPhoneLargeText]);
  pictureScreen(
    'explore_settings',
    (tester, look) => SettingsTabletRig().pump(
      tester,
      location: '/explore/settings',
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      flags: {...kSettingsTabletFlags, kFeatureLocation},
      locationRepo: FakeLocationRepository(
        settings: const LocationSettingsData(
          area: AreaRef(
            id: 'in.blr.indiranagar',
            name: 'Indiranagar',
            type: AreaType.area,
            cityId: 'in.blr',
            cityName: 'Bengaluru',
          ),
          consent: ConsentInfo(granted: true, copyVersion: 2),
        ),
      ),
    ),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen('area_picker', (tester, look) async {
    await SettingsTabletRig().pump(
      tester,
      location: '/settings/location',
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      flags: {...kSettingsTabletFlags, kFeatureLocation},
      locationRepo:
          FakeLocationRepository(
              settings: const LocationSettingsData(
                area: fakeAreaOne,
                consent: ConsentInfo(granted: true, copyVersion: 2),
              ),
            )
            ..counts = {
              fakeCityBlr.id: const AreaPlans(plans: 40),
              fakeAreaOne.id: const AreaPlans(plans: 12),
              fakeAreaTwo.id: const AreaPlans.few(),
              fakeOtherCity.id: const AreaPlans(plans: 7),
              fakeOtherArea.id: const AreaPlans(plans: 7),
            },
    );
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    expect(find.text('Choose an area'), findsOneWidget);
  }, looks: [...kScreenLooks, kPhoneLargeText]);
}
