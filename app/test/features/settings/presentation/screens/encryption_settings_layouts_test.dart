import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/vault/vault_status.dart';
import 'package:dzeroth/features/keys/domain/device_keys_service.dart'
    show DeviceKeysStatus;
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_copy.dart';
import 'package:dzeroth/features/settings/presentation/encryption_settings_screen.dart';
import 'package:dzeroth/features/settings/presentation/settings_screen.dart'
    show SettingsDesktopDetail, SettingsPaneRow;
import 'package:dzeroth/features/settings/presentation/widgets/own_device_row.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';
import '../../../../support/rigs/settings_tablet_rig.dart';

/// The Encrypted messages page and its Settings row at the three looks
/// (phone, tablet bands A and B, desktop), light and dark.
void main() {
  late FakeEncryptionDevice device;
  late FakeEncryptedMessaging port;

  final flagsOn = {...kSettingsTabletFlags, kFeatureE2eeDm};

  setUp(() {
    device = FakeEncryptionDevice();
    port = FakeEncryptedMessaging()
      ..setOwnDevices(
        OwnDeviceList(
          devices: [
            const OwnDevice(
              ref: 'ref-mine',
              thisDevice: true,
              inConversations: true,
            ),
            OwnDevice(
              ref: 'ref-a',
              thisDevice: false,
              addedAt: DateTime.now().subtract(const Duration(days: 50)),
              lastSeenAt: DateTime.now().subtract(const Duration(days: 1)),
              inConversations: true,
            ),
            // The new-device hold: the longest row (its note and Approve).
            OwnDevice(
              ref: 'ref-held',
              thisDevice: false,
              addedAt: DateTime.now().subtract(const Duration(hours: 2)),
              heldUntil: DateTime.now().add(const Duration(hours: 22)),
            ),
          ],
        ),
      );
  });

  for (final brightness in [Brightness.light, Brightness.dark]) {
    for (final (name, width) in const [
      ('phone', 390.0),
      ('tablet band A', 700.0),
      ('tablet band B', 1000.0),
      ('desktop', 1300.0),
    ]) {
      testWidgets('the page at $name, ${brightness.name}', (tester) async {
        final rig = SettingsTabletRig();
        await rig.pump(
          tester,
          width: width,
          height: 1800,
          location: AppRouter.encryptionSettingsPath,
          flags: flagsOn,
          brightness: brightness,
          encryptionDevice: device,
          encryptedMessaging: port,
        );
        expect(tester.takeException(), isNull);
        expect(find.text(kEncryptionSettingsTitle), findsWidgets);
        if (width < 600) {
          final devices = find.text('YOUR DEVICES \u00b7 3');
          final troubleshooting = find.text('TROUBLESHOOTING');
          expect(devices, findsOneWidget);
          expect(troubleshooting, findsOneWidget);
          expect(find.text(kResetTitle), findsOneWidget);
          expect(find.text(kDevicesOthersHeader), findsNothing);
          expect(tester.getTopLeft(devices).dx, 24);
          expect(
            tester.getTopLeft(troubleshooting).dy,
            greaterThan(
              tester.getBottomLeft(find.byType(OwnDeviceRow).last).dy,
            ),
          );
        } else {
          expect(find.text(kDevicesOthersHeader), findsOneWidget);
        }
        // The leaf belongs to Privacy and safety: beside its list from 840 dp,
        // a full page below it.
        if (width >= 840) {
          expect(findCategoriesPane(), findsOneWidget);
          expect(selectedInCategoriesPane(tester), 'Privacy and safety');
        } else {
          expect(findCategoriesPane(), findsNothing);
        }
        // The readable column per band: the whole phone width, 680 on the
        // tablet bands, 600 beside the list on the desktop.
        final column = tester.getSize(
          find
              .descendant(
                of: find.byType(EncryptionSettingsScreen),
                matching: find.byType(ListView),
              )
              .first,
        );
        // The column is the page's width up to its cap: so it equals the
        // page below the cap and equals the cap above it.
        final page = tester.getSize(find.byType(EncryptionSettingsScreen));
        final cap = width >= 1200 ? 600.0 : (width >= 600 ? 680.0 : 600.0);
        expect(
          column.width,
          moreOrLessEquals(page.width < cap ? page.width : cap),
          reason: 'column width at $width dp (page ${page.width}, cap $cap)',
        );
        if (width < 600) {
          expect(column.width, moreOrLessEquals(width));
        }
        for (final row in tester.widgetList(find.byType(OwnDeviceRow))) {
          final size = tester.getSize(find.byWidget(row));
          expect(size.width, lessThanOrEqualTo(column.width));
        }
        // The desktop's leaf pages replace the detail pane (the shell routes
        // them there; `SettingsDesktopDetail` is only the /settings root):
        // the page sits to the right of the categories pane.
        if (width >= 1200) {
          expect(
            tester.getTopLeft(find.byType(EncryptionSettingsScreen)).dx,
            greaterThanOrEqualTo(
              tester.getTopRight(findCategoriesPane()).dx - 0.5,
            ),
          );
          expect(find.byType(SettingsDesktopDetail), findsNothing);
        }
        expect(port.calls.where((c) => c == 'ownDevices'), hasLength(1));
      });
    }
  }

  group('the Settings row', () {
    Future<void> pumpAt(
      WidgetTester tester,
      double width, {
      required Set<String> flags,
      bool vaultKnown = true,
      VaultStatus status = VaultStatus.ready,
      bool withDevice = true,
    }) async {
      device
        ..vaultKnown = vaultKnown
        ..vaultStatus.value = status;
      await SettingsTabletRig().pump(
        tester,
        width: width,
        height: 1800,
        location: '/settings?c=privacy',
        flags: flags,
        encryptionDevice: withDevice ? device : null,
        encryptedMessaging: port,
      );
    }

    Finder row() => find.widgetWithText(SettingsRow, kEncryptionSettingsTitle);

    for (final width in const [390.0, 700.0, 1000.0, 1300.0]) {
      testWidgets('full: present at ${width.toInt()} dp', (tester) async {
        await pumpAt(tester, width, flags: flagsOn);
        expect(row(), findsOneWidget);
        expect(port.calls, isEmpty, reason: 'the list makes no device call');
      });

      testWidgets('manage: present at ${width.toInt()} dp', (tester) async {
        await pumpAt(tester, width, flags: kSettingsTabletFlags);
        expect(row(), findsOneWidget);
      });

      testWidgets('hidden: absent at ${width.toInt()} dp', (tester) async {
        await pumpAt(
          tester,
          width,
          flags: kSettingsTabletFlags,
          vaultKnown: false,
        );
        expect(row(), findsNothing);
      });

      testWidgets('unsupported: help only at ${width.toInt()} dp', (
        tester,
      ) async {
        await pumpAt(
          tester,
          width,
          flags: flagsOn,
          status: VaultStatus.unsupported,
        );
        expect(row(), findsOneWidget);
        expect(port.calls, isEmpty);
      });

      testWidgets('no provider: absent at ${width.toInt()} dp', (tester) async {
        await pumpAt(tester, width, flags: flagsOn, withDevice: false);
        expect(row(), findsNothing);
      });
    }

    // Task 14b item 10: the subtitle is the status title whenever the user
    // has to act, the two device-setup states included (they do not block
    // messaging, so `blocksMessaging` alone left the row silent).
    String? subtitle(WidgetTester tester) =>
        tester.widget<SettingsRow>(row()).subtitle;

    for (final width in const [390.0, 700.0, 1300.0]) {
      testWidgets(
        'device limit reached: the row says so at ${width.toInt()} dp',
        (tester) async {
          device.deviceKeys.value = DeviceKeysStatus.deviceLimitReached;
          await pumpAt(tester, width, flags: flagsOn);
          expect(subtitle(tester), kStatusDeviceLimitTitle);
        },
      );

      testWidgets('an unusable device record: the row says so at '
          '${width.toInt()} dp', (tester) async {
        device.deviceKeys.value = const DeviceKeysStatus.failed(
          retryable: false,
        );
        device.localRecordUnusable = true;
        await pumpAt(tester, width, flags: flagsOn);
        expect(subtitle(tester), kStatusDeviceRecordTitle);
      });
    }

    // Last round, item 3: a parked removal is visible outside the page.
    for (final width in const [390.0, 700.0, 1300.0]) {
      testWidgets('a parked removal shows on the row at ${width.toInt()} dp, '
          'and goes when it is dropped', (tester) async {
        port.park(['ref-secret']);
        await pumpAt(tester, width, flags: flagsOn);
        expect(subtitle(tester), parkedRemovalsText(1));
        expect(find.textContaining('ref-secret'), findsNothing);
        await port.dropRemoval('ref-secret');
        await tester.pumpAndSettle();
        expect(subtitle(tester), isNull);
      });
    }

    testWidgets('a parked removal shows on the manage row too, and a '
        'blocking status title wins', (tester) async {
      port.park(['ref-secret']);
      await pumpAt(tester, 390, flags: kSettingsTabletFlags);
      expect(subtitle(tester), parkedRemovalsText(1));
      device.vaultStatus.value = VaultStatus.keyLost;
      await tester.pumpAndSettle();
      expect(subtitle(tester), kStatusKeyLostTitle);
    });

    testWidgets('hidden: no row and no port call even with a parked '
        'removal', (tester) async {
      port.park(['ref-secret']);
      await pumpAt(tester, 390, flags: kSettingsTabletFlags, vaultKnown: false);
      expect(row(), findsNothing);
      expect(port.calls, isEmpty);
    });

    testWidgets('a blocking state keeps its title; nothing to do keeps the '
        'row silent', (tester) async {
      await pumpAt(tester, 390, flags: flagsOn);
      expect(subtitle(tester), isNull);
      device.vaultStatus.value = VaultStatus.keyLost;
      await tester.pumpAndSettle();
      expect(subtitle(tester), kStatusKeyLostTitle);
    });

    testWidgets('a retryable setup failure has no title, so no subtitle', (
      tester,
    ) async {
      device.deviceKeys.value = const DeviceKeysStatus.failed(retryable: true);
      await pumpAt(tester, 390, flags: flagsOn);
      expect(subtitle(tester), isNull);
    });

    testWidgets('the Privacy summary names encrypted messages with access', (
      tester,
    ) async {
      await pumpAt(tester, 1300, flags: flagsOn);
      Finder privacy() => find.descendant(
        of: findCategoriesPane(),
        matching: find.byWidgetPredicate(
          (w) => w is SettingsPaneRow && w.title == 'Privacy and safety',
        ),
      );
      expect(
        tester.widget<SettingsPaneRow>(privacy()).subtitle,
        contains('encryption'),
      );
    });

    testWidgets('the Privacy summary omits it without access', (tester) async {
      await pumpAt(
        tester,
        1300,
        flags: kSettingsTabletFlags,
        vaultKnown: false,
      );
      final privacy = find.descendant(
        of: findCategoriesPane(),
        matching: find.byWidgetPredicate(
          (w) => w is SettingsPaneRow && w.title == 'Privacy and safety',
        ),
      );
      expect(
        tester.widget<SettingsPaneRow>(privacy).subtitle,
        isNot(contains('encryption')),
      );
    });

    testWidgets('a blocking status is the subtitle', (tester) async {
      await pumpAt(tester, 390, flags: flagsOn, status: VaultStatus.keyLost);
      expect(find.text(kStatusKeyLostTitle), findsOneWidget);
    });

    testWidgets('tapping the row opens the page', (tester) async {
      final rig = SettingsTabletRig();
      device.vaultKnown = true;
      await rig.pump(
        tester,
        width: 390,
        height: 1800,
        location: '/settings?c=privacy',
        flags: flagsOn,
        encryptionDevice: device,
        encryptedMessaging: port,
      );
      await tester.tap(row());
      await tester.pumpAndSettle();
      expect(rig.uri.path, AppRouter.encryptionSettingsPath);
      expect(find.text('YOUR DEVICES \u00b7 3'), findsOneWidget);
    });
  });
}
