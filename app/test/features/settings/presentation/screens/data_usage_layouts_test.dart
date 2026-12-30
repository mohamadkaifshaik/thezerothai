import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/settings/data/device_storage_usage.dart';
import 'package:dzeroth/features/settings/domain/data_usage.dart';
import 'package:dzeroth/features/settings/domain/settings_categories.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:dzeroth/features/settings/presentation/data_usage_messages.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/inputs/app_segmented_choice.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fakes/fake_network_type_service.dart';
import '../../../../support/rigs/settings_tablet_rig.dart';

/// Settings > Data usage, the same page at every size.

class _Store implements DataUsageStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

DataUsageCubit _cubit({
  FakeNetworkTypeService? network,
  _Store? store,
  DeviceStorageUsage? storage,
  bool load = true,
}) {
  final cubit = DataUsageCubit(
    store ?? _Store(),
    network ?? FakeNetworkTypeService(),
    deviceStorage: storage,
  );
  addTearDown(cubit.close);
  if (load) cubit.load();
  return cubit;
}

Finder _switch() => find.widgetWithText(SettingsRow, kDataSaverTitle);

/// The [choice] of the setting named [title].
Finder _segment(String title, DataUse choice) => find.descendant(
  of: find.byWidgetPredicate(
    (w) => w is AppSegmentedChoice<DataUse> && w.label == title,
  ),
  matching: find.widgetWithText(TextButton, choice.label),
);

class _Storage implements DeviceStorageUsage {
  int imageBytes = 288000000;

  @override
  Future<DeviceStorageBytes> read() async =>
      (images: imageBytes, messages: 24000000, speech: 0);

  @override
  Future<void> clearImages() async => imageBytes = 0;
}

void main() {
  test('Data usage belongs to the Display category', () {
    expect(
      settingsCategoryOfLeaf(AppRouter.dataUsagePath),
      SettingsCategory.display,
    );
  });

  testWidgets('no cubit, no row (a harness without it)', (tester) async {
    final rig = SettingsTabletRig();
    await rig.pump(tester, width: 390, height: 2600);
    expect(find.text(kDataUsageTitle), findsNothing);
  });

  for (final (name, width) in [
    ('phone', 390.0),
    ('tablet', 800.0),
    ('desktop', 1440.0),
  ]) {
    group(name, () {
      testWidgets('Display lists it; the three choices are saved', (
        tester,
      ) async {
        final cubit = _cubit();
        final rig = SettingsTabletRig();
        await rig.pump(
          tester,
          width: width,
          height: 2600,
          location: settingsCategoryLocation(SettingsCategory.display),
          dataUsage: cubit,
        );
        await tester.tap(find.widgetWithText(SettingsRow, kDataUsageTitle));
        await tester.pumpAndSettle();
        expect(rig.uri.path, AppRouter.dataUsagePath);
        await tester.tap(_segment(kHighQualityImagesTitle, DataUse.never));
        await tester.tap(_segment(kHighQualityUploadsTitle, DataUse.onWifi));
        await tester.tap(_segment(kAutoplayTitle, DataUse.never));
        await tester.pumpAndSettle();
        expect(cubit.state.images, DataUse.never);
        expect(cubit.state.uploads, DataUse.onWifi);
        expect(cubit.state.autoplay, DataUse.never);
      });

      testWidgets('Data saver sets Always to On Wi-Fi, and gives it back', (
        tester,
      ) async {
        final cubit = _cubit();
        await cubit.setAutoplay(DataUse.never);
        await SettingsTabletRig().pump(
          tester,
          location: AppRouter.dataUsagePath,
          width: width,
          height: 2600,
          dataUsage: cubit,
        );
        DataUse shown(String title) => tester
            .widget<AppSegmentedChoice<DataUse>>(
              find.byWidgetPredicate(
                (w) => w is AppSegmentedChoice<DataUse> && w.label == title,
              ),
            )
            .selected;
        expect(shown(kHighQualityImagesTitle), DataUse.always);
        await tester.tap(_switch());
        await tester.pumpAndSettle();
        expect(cubit.state.dataSaver, isTrue);
        expect(shown(kHighQualityImagesTitle), DataUse.onWifi);
        expect(shown(kHighQualityUploadsTitle), DataUse.onWifi);
        // Less than On Wi-Fi stays, and can still be chosen.
        expect(shown(kAutoplayTitle), DataUse.never);
        TextButton button(DataUse choice) => tester.widget<TextButton>(
          _segment(kHighQualityImagesTitle, choice),
        );
        expect(button(DataUse.always).onPressed, isNull);
        expect(button(DataUse.never).onPressed, isNotNull);
        await tester.tap(_switch());
        await tester.pumpAndSettle();
        expect(shown(kHighQualityImagesTitle), DataUse.always);
      });

      testWidgets('what is stored, and clearing the photos frees them', (
        tester,
      ) async {
        await SettingsTabletRig().pump(
          tester,
          location: AppRouter.dataUsagePath,
          width: width,
          height: 2600,
          dataUsage: _cubit(storage: _Storage()),
        );
        expect(find.text('312 MB'), findsOneWidget);
        expect(find.textContaining('Photos 288 MB'), findsOneWidget);
        expect(find.textContaining('Messages 24 MB'), findsOneWidget);
        await tester.tap(find.text(storageClearLabel('288 MB')));
        await tester.pumpAndSettle();
        expect(find.text('24 MB'), findsOneWidget);
        expect(find.textContaining('Photos 0 MB'), findsOneWidget);
        expect(
          tester
              .widget<AppPillButton>(
                find.widgetWithText(AppPillButton, storageClearLabel('0 MB')),
              )
              .onPressed,
          isNull,
        );
      });
    });
  }

  testWidgets('a device that cannot say what is stored: no such card', (
    tester,
  ) async {
    await SettingsTabletRig().pump(
      tester,
      location: AppRouter.dataUsagePath,
      width: 390,
      height: 2600,
      dataUsage: _cubit(),
    );
    expect(find.text(kStorageTitle), findsNothing);
  });

  group('the web note', () {
    testWidgets('shown where the connection type is unknown', (tester) async {
      final cubit = _cubit(
        network: FakeNetworkTypeService(canDistinguish: false),
      );
      final rig = SettingsTabletRig();
      await rig.pump(
        tester,
        location: AppRouter.dataUsagePath,
        width: 800,
        height: 2600,
        dataUsage: cubit,
      );
      expect(find.text(kDataUsageWebNote), findsOneWidget);
      expect(
        kDataUsageWebNote,
        "On the web we can't always tell Wi-Fi from mobile data.",
      );
    });

    testWidgets('not shown where Wi-Fi and mobile data are told apart', (
      tester,
    ) async {
      final rig = SettingsTabletRig();
      await rig.pump(
        tester,
        location: AppRouter.dataUsagePath,
        width: 800,
        height: 2600,
        dataUsage: _cubit(),
      );
      expect(find.text(kDataUsageWebNote), findsNothing);
    });
  });
}
