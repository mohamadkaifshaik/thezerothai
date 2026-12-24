import 'package:dzeroth/features/location/domain/location_feature_flag.dart';
import 'package:dzeroth/features/location/domain/location_models.dart';
import 'package:dzeroth/features/settings/data/device_storage_usage.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes/fake_location_repository.dart';
import '../support/fakes/fake_network_type_service.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/settings_tablet_rig.dart';

// How the Settings pages look.

class _Store implements DataUsageStore {
  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}

class _Storage implements DeviceStorageUsage {
  @override
  Future<DeviceStorageBytes> read() async =>
      (images: 288000000, messages: 24000000);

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
    await SettingsTabletRig().pump(
      tester,
      location: location,
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      textDirection: look.direction,
      dataUsage: dataUsage,
    );
  }

  pictureScreen('settings', open, looks: [...kScreenLooks, kPhoneLargeText]);
  pictureScreen(
    'settings_blocked',
    (tester, look) => open(tester, look, location: '/settings/blocked'),
  );
  pictureScreen(
    'settings_handle',
    (tester, look) => open(tester, look, location: '/settings/handle'),
  );
  pictureScreen(
    'settings_data_usage',
    (tester, look) => open(tester, look, location: '/settings/data-usage'),
  );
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
    await tester.tap(find.text('Change area'));
    await tester.pumpAndSettle();
    expect(find.text('Choose an area'), findsOneWidget);
  }, looks: [...kScreenLooks, kPhoneLargeText]);
}
