import 'dart:async';

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/vault/cipher/vault_cipher.dart' show vaultKeyAlias;
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/notifications/data/message_preview_setting.dart';
import 'package:dzeroth/features/settings/presentation/message_settings_messages.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/rigs/messaging_flow_rig.dart';

class _Store implements MessagePreviewStore {
  String? stored;
  bool refuse = false;
  Completer<void>? reading;

  @override
  Future<String?> read() async {
    await reading?.future;
    return stored;
  }

  @override
  Future<void> write(String? alias) async {
    if (refuse) throw PlatformException(code: 'not_saved');
    stored = alias;
  }
}

/// "Show message text" in notifications (messages plan P1.4).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final ada = vaultKeyAlias('ada');

  test('off until chosen; kept for the account; gone with it', () async {
    final store = _Store();
    final setting = MessagePreviewSetting(store);
    await setting.choose(on: true);
    expect(store.stored, isNull, reason: 'nobody is signed in');
    await setting.accountIs('ada');
    expect(setting.on.value, isFalse);
    await setting.choose(on: true);
    expect((setting.on.value, store.stored), (true, ada));

    // The next start of the app.
    final next = MessagePreviewSetting(store);
    await next.accountIs('ada');
    expect(next.on.value, isTrue);
    await next.accountIs('bob');
    expect((next.on.value, store.stored), (false, null));

    store.stored = ada;
    await next.accountIs(null);
    expect((next.on.value, store.stored), (false, null));
  });

  test('the feature taken away turns it off; on again, it stays off', () async {
    final store = _Store()..stored = ada;
    final setting = MessagePreviewSetting(store);
    await setting.accountIs('ada');
    await setting.flagIs(on: true);
    expect(setting.on.value, isTrue);
    await setting.flagIs(on: false);
    expect((setting.on.value, store.stored), (false, null));
    await setting.flagIs(on: true);
    expect(setting.on.value, isFalse);
  });

  test('an account that changed while the choice was read does not get the '
      'answer', () async {
    final store = _Store()
      ..stored = ada
      ..reading = Completer();
    final setting = MessagePreviewSetting(store);
    final first = setting.accountIs('ada');
    final second = setting.accountIs('bob');
    store.reading!.complete();
    await Future.wait([first, second]);
    expect((setting.on.value, store.stored), (false, null));
  });

  test('no Android side: off, and nothing throws', () async {
    expect(await const MessagePreviewStore().read(), isNull);
  });

  group('the Message settings row', () {
    Future<(_Store, MessagePreviewSetting)> open(
      WidgetTester tester, {
      bool flag = true,
    }) async {
      final store = _Store();
      final setting = MessagePreviewSetting(store);
      await setting.accountIs('ada');
      final rig = MessagingFlowRig(
        server: FakeMessagingServer(),
        flags: {'messaging', if (flag) kFeatureAndroidPushPreview},
      );
      await rig.pump(
        tester,
        location: AppRouter.messageSettingsPath,
        extraProviders: [
          RepositoryProvider<MessagePreviewSetting>.value(value: setting),
        ],
      );
      return (store, setting);
    }

    final row = find.byKey(const ValueKey('message-settings-previews'));

    testWidgets('a tap turns it on; one that is not kept says so', (
      tester,
    ) async {
      final (store, setting) = await open(tester);
      expect(find.text(kMessagePreviewsTitle), findsOneWidget);
      expect(find.text(messagePreviewsSubtitle(on: false)), findsOneWidget);
      expect(
        tester.widget<SettingsSwitch>(find.byType(SettingsSwitch)).value,
        isFalse,
      );
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(setting.on.value, isTrue);
      expect(
        tester.widget<SettingsSwitch>(find.byType(SettingsSwitch)).value,
        isTrue,
      );
      store.refuse = true;
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(setting.on.value, isTrue);
      expect(find.text(kMessagePreviewsFailed), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('not without the flag', (tester) async {
      await open(tester, flag: false);
      expect(row, findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'not off Android',
      (tester) async {
        await open(tester);
        expect(row, findsNothing);
        await tester.pumpWidget(const SizedBox());
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.iOS,
        TargetPlatform.linux,
      }),
    );
  });
}
