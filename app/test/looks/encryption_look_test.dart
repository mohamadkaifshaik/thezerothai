import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/core/vault/vault_status.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/history/message_backup.dart';
import 'package:dzeroth/features/messages/domain/history/message_history.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/settings/presentation/encryption_settings_screen.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/fakes/fake_encrypted_messaging.dart';
import '../support/fakes/fake_encryption_device.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/settings_tablet_rig.dart';

// How Encrypted messages, its reset and its facts look.

class _Backup extends Mock implements MessageBackup {}

class _Session extends Mock implements VaultSession {}

class _History extends Mock implements MessageHistory {}

void main() {
  setUpAll(loadScreenFonts);

  final now = DateTime(2026, 12, 12, 9, 30);

  Future<void> open(
    WidgetTester tester,
    ScreenLook look,
    String location, {
    VaultStatus vault = VaultStatus.ready,
  }) async {
    final backup = _Backup();
    when(backup.state).thenAnswer(
      (_) async =>
          BackupState(code: 'X', madeAt: DateTime(2026, 12, 12, 4, 10)),
    );
    await SettingsTabletRig().pump(
      tester,
      location: location,
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      flags: const {
        ...kSettingsTabletFlags,
        kFeatureE2eeDm,
        kFeatureClaimLive,
        kFeatureE2eeRequired,
        kFeatureEncryptedBackup,
        kFeatureHistoryTransfer,
      },
      leaves: {
        if (location == '/settings/encryption')
          location: EncryptionSettingsScreen(now: () => now),
      },
      encryptionDevice: FakeEncryptionDevice(status: vault),
      encryptedMessaging: FakeEncryptedMessaging()
        ..setOwnDevices(
          OwnDeviceList(
            devices: [
              OwnDevice(
                ref: 'a',
                thisDevice: true,
                addedAt: DateTime(2026, 3, 3, 12),
                inConversations: true,
              ),
              OwnDevice(
                ref: 'b',
                thisDevice: false,
                addedAt: DateTime(2026, 11, 20, 12),
                lastSeenAt: DateTime(2026, 12, 11, 9),
                inConversations: true,
              ),
            ],
          ),
        ),
      providers: [
        RepositoryProvider<VaultSession>.value(value: _Session()),
        RepositoryProvider<MessageBackup>.value(value: backup),
        RepositoryProvider<MessageHistory>.value(value: _History()),
      ],
    );
  }

  const looks = [...kScreenLooks, kPhoneLargeText];
  pictureScreen(
    'encryption',
    (tester, look) => open(tester, look, '/settings/encryption'),
    looks: looks,
  );
  pictureScreen(
    'encryption_key_lost',
    (tester, look) =>
        open(tester, look, '/settings/encryption', vault: VaultStatus.keyLost),
    looks: const [kPhoneLight],
  );
  pictureScreen(
    'encryption_reset',
    (tester, look) => open(tester, look, '/settings/encryption/reset'),
    looks: looks,
  );
  pictureScreen(
    'encryption_about',
    (tester, look) => open(tester, look, '/settings/encryption/about'),
    looks: looks,
  );
}
