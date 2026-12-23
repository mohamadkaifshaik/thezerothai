import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/posts/domain/composer_draft.dart';
import 'package:dzeroth/features/settings/data/device_storage_usage.dart';
import 'package:dzeroth/features/settings/domain/data_usage.dart';
import 'package:dzeroth/features/settings/domain/settings_categories.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:dzeroth/features/settings/presentation/data_usage_messages.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import '../../../../support/fakes/fake_network_type_service.dart';
import '../../../../support/fakes/fake_drafts_repository.dart';
import '../../../../support/rigs/settings_tablet_rig.dart';

/// Settings > Data usage from Display on wide layouts and the App group
/// on phones.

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

/// Scrolls the page's list until [target] is built and on screen (the
/// storage card sits below the fold on an 844 dp phone).
Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.dragUntilVisible(
    target,
    find.byType(ListView).last,
    const Offset(0, -200),
  );
  await tester.pumpAndSettle();
}

Finder _switch() => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      widget.properties.label == kDataSaverTitle &&
      widget.properties.toggled != null,
);

class _Storage implements DeviceStorageUsage {
  int imageBytes = 288000000;

  @override
  Future<DeviceStorageBytes> read() async =>
      (images: imageBytes, messages: 24000000);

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

  group('phone (390dp)', () {
    testWidgets('the App group opens the page with two quality controls', (
      tester,
    ) async {
      final cubit = _cubit();
      final rig = SettingsTabletRig();
      await rig.pump(tester, width: 390, height: 2600, dataUsage: cubit);
      await tester.tap(find.widgetWithText(SettingsRow, kDataUsageTitle));
      await tester.pumpAndSettle();
      expect(rig.uri.path, AppRouter.dataUsagePath);

      expect(find.text('Images in feeds'), findsOneWidget);
      expect(find.text('Photos you upload'), findsOneWidget);
      expect(find.text('High quality'), findsNWidgets(2));

      await tester.tap(_switch());
      await tester.pumpAndSettle();
      expect(cubit.state.dataSaver, isTrue);

      await tester.tap(find.text('Smaller').first);
      await tester.pumpAndSettle();
      expect(cubit.state.images, HighQualityImages.never);

      await tester.tap(find.text('Smaller').last);
      await tester.pumpAndSettle();
      expect(cubit.state.uploads, HighQualityUploads.smaller);
      expect(cubit.state.images, HighQualityImages.never);
    });

    testWidgets(
      'data saver forces smaller feed images and keeps uploads independent',
      (tester) async {
        final cubit = _cubit(load: false);
        await cubit.load();
        await cubit.setDataSaver(true);
        final rig = SettingsTabletRig();
        await rig.pump(
          tester,
          location: AppRouter.dataUsagePath,
          width: 390,
          height: 2600,
          dataUsage: cubit,
        );
        expect(
          find.text('Opening a post still loads the full image.'),
          findsOneWidget,
        );
        final feedHigh = tester.widget<AppPillButton>(
          find.widgetWithText(AppPillButton, 'High quality').first,
        );
        final uploadHigh = tester.widget<AppPillButton>(
          find.widgetWithText(AppPillButton, 'High quality').last,
        );
        expect(feedHigh.onPressed, isNull);
        expect(uploadHigh.onPressed, isNotNull);
        await tester.tap(_switch());
        await tester.pumpAndSettle();
        expect(cubit.state.images, HighQualityImages.mobileAndWifi);
        expect(cubit.state.feedMayLoadFull, isTrue);
      },
    );

    testWidgets(
      'clearing updates the breakdown and the drafts card opens the route',
      (tester) async {
        final rig = SettingsTabletRig();
        const draftsLabel = 'Delete unsent posts on this device';
        await rig.pump(
          tester,
          location: AppRouter.dataUsagePath,
          width: 390,
          height: 844,
          flags: {...kSettingsTabletFlags, 'drafts'},
          dataUsage: _cubit(storage: _Storage()),
          draftsPage: const Scaffold(body: Text('Unsent posts')),
        );
        await _scrollTo(tester, find.text(draftsLabel));
        expect(find.text('312 MB'), findsOneWidget);
        expect(find.text('Images 288 MB'), findsOneWidget);
        expect(find.text('Messages 24 MB'), findsOneWidget);
        await tester.tap(find.text('Clear image cache'));
        await tester.pumpAndSettle();
        expect(find.text('24 MB'), findsOneWidget);
        expect(find.text('Images 0 MB'), findsOneWidget);
        expect(find.text('Messages 24 MB'), findsOneWidget);
        await tester.tap(find.text(draftsLabel));
        await tester.pumpAndSettle();
        expect(rig.uri.path, AppRouter.draftsPath);
        rig.router.pop();
        await tester.pumpAndSettle();
        expect(rig.uri.path, AppRouter.dataUsagePath);
      },
    );
  });

  testWidgets('the phone card can discard local posts with Drafts off', (
    tester,
  ) async {
    final now = DateTime.now();
    final drafts = FakeDraftsRepository(
      drafts: [
        for (final uid in ['u-alice', 'u-bob'])
          ComposerDraft(
            id: uid,
            uid: uid,
            text: 'Draft',
            createdAt: now,
            updatedAt: now,
          ),
      ],
    );
    await SettingsTabletRig().pump(
      tester,
      location: AppRouter.dataUsagePath,
      width: 390,
      height: 844,
      dataUsage: _cubit(),
      drafts: drafts,
    );
    await _scrollTo(tester, find.text('Delete unsent posts on this device'));
    await tester.tap(find.text('Delete unsent posts on this device'));
    await tester.pumpAndSettle();
    expect(drafts.wiped, isEmpty);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(drafts.wiped, ['u-alice']);
    expect(drafts.rows.single.uid, 'u-bob');
  });

  group('autoplay', () {
    testWidgets('phone: three choices, saved, and held at Never by Data '
        'saver', (tester) async {
      final cubit = _cubit();
      await SettingsTabletRig().pump(
        tester,
        location: AppRouter.dataUsagePath,
        width: 390,
        height: 2600,
        dataUsage: cubit,
      );
      await tester.pumpAndSettle();
      expect(find.text(kAutoplayTitle), findsOneWidget);
      expect(find.text(kAutoplayNote), findsOneWidget);
      await tester.tap(find.widgetWithText(AppPillButton, 'Wi-Fi only'));
      await tester.pumpAndSettle();
      expect(cubit.state.autoplay, AutoplayMedia.wifiOnly);

      await tester.tap(_switch());
      await tester.pumpAndSettle();
      expect(find.text(kAutoplayOffByDataSaver), findsOneWidget);
      final never = tester.widget<AppPillButton>(
        find.widgetWithText(AppPillButton, 'Never'),
      );
      expect(never.onPressed, isNull);
      // The saved choice comes back when Data saver is turned off.
      expect(cubit.state.autoplay, AutoplayMedia.wifiOnly);
      expect(cubit.state.mayAutoplay, isFalse);
    });

    testWidgets('tablet: a choice row like the image rows', (tester) async {
      final cubit = _cubit();
      await SettingsTabletRig().pump(
        tester,
        location: AppRouter.dataUsagePath,
        width: 800,
        height: 2600,
        dataUsage: cubit,
      );
      await tester.pumpAndSettle();
      expect(find.text(kAutoplayTitle), findsOneWidget);
      expect(find.text(kAutoplayNote), findsOneWidget);
    });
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

  group('tablet (800dp) and desktop (1440dp)', () {
    for (final (name, width) in [('tablet', 800.0), ('desktop', 1440.0)]) {
      testWidgets('$name: Display lists Data usage and the same three rows '
          'open on its page', (tester) async {
        final cubit = _cubit();
        final rig = SettingsTabletRig();
        await rig.pump(
          tester,
          location: settingsCategoryLocation(SettingsCategory.display),
          width: width,
          dataUsage: cubit,
        );
        expect(
          settingsRowTitles(tester, find.byType(Scaffold).last),
          contains(kDataUsageTitle),
        );
        await tester.tap(find.widgetWithText(SettingsRow, kDataUsageTitle));
        await tester.pumpAndSettle();
        expect(rig.uri.path, AppRouter.dataUsagePath);
        expect(find.text(kDataSaverTitle), findsOneWidget);
        expect(find.text(kHighQualityImagesTitle), findsOneWidget);
        expect(find.text(kHighQualityUploadsTitle), findsOneWidget);
        expect(find.text(kAutoplayTitle), findsOneWidget);
        expect(
          find.text('Mobile data & Wi-Fi'),
          findsNWidgets(6),
        ); // the current line and the pill, three times
        expect(find.text('Never'), findsNWidgets(2));
      });
    }
  });
}
