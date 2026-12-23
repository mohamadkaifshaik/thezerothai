import 'package:dzeroth/features/settings/data/device_storage_usage.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
