import 'dart:async';

import 'package:dzeroth/features/settings/presentation/widgets/own_device_row.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/features/messages/domain/history/message_backup.dart';
import 'package:dzeroth/features/messages/domain/history/message_history.dart';
import 'package:dzeroth/features/messages/presentation/history/message_backup_sheet.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' show Backup;
import 'package:dzeroth/features/settings/presentation/bloc/encryption_devices_cubit.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';
import 'package:dzeroth/shared/format/calendar_day.dart';
import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/vault/vault_status.dart';
import 'package:dzeroth/core/feature_flags/device_sign_out_feature_flag.dart';
import 'package:dzeroth/features/auth/data/auth_repository.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/domain/auth_failure.dart';
import 'package:mocktail/mocktail.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/keys/domain/device_keys_service.dart'
    show DeviceKeysStatus;
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/device/encryption_device.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_copy.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_status.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/settings/presentation/encryption_settings_screen.dart';
import 'package:dzeroth/shared/widgets/primitives/overlays/app_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';
import '../../../../support/rigs/settings_tablet_rig.dart';

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockAuthRepository extends Mock implements AuthRepository {}

// Relative to the real clock (the screen gets `now: () => _now`): no fixed date.
final _now = DateTime.now().toUtc();
DateTime _daysAgo(int n) => _now.subtract(Duration(days: n));
String _date(DateTime t) => formatDayNear(t, _now);

final _mine = OwnDevice(
  ref: 'ref-mine',
  thisDevice: true,
  addedAt: _daysAgo(19),
  inConversations: true,
);
final _older = OwnDevice(
  ref: 'ref-older',
  thisDevice: false,
  addedAt: _daysAgo(80),
  lastSeenAt: _now.subtract(const Duration(days: 3)),
  inConversations: true,
);
final _newer = OwnDevice(
  ref: 'ref-newer',
  thisDevice: false,
  addedAt: _daysAgo(50),
  lastSeenAt: _now.subtract(const Duration(hours: 5)),
  inConversations: true,
);

/// The rows' own, not the confirmation's.
Finder _removeButtons() => find.descendant(
  of: find.byType(OwnDeviceRow),
  matching: find.widgetWithText(AppPillButton, kDeviceRemoveAction),
);

Finder _inDialog(String text) => find.descendant(
  of: find.byType(AppConfirmDialog),
  matching: find.text(text),
);

/// A password-only account: its re-sign-in goes straight to the password
/// prompt, so tests about other things see no extra "Confirm it's you" step.
const _passwordUser = AppUser(
  uid: 'uid-1',
  email: 'a@example.com',
  emailVerified: true,
  isPasswordProvider: true,
);

/// A Google account: its re-sign-in shows "Confirm it's you" first.
const _googleUser = AppUser(
  uid: 'uid-1',
  email: 'a@example.com',
  emailVerified: true,
  isPasswordProvider: false,
);

void main() {
  late FakeEncryptionDevice device;
  late FakeEncryptedMessaging port;
  late List<Object> reported;

  /// The AuthRepository every pump provides (the app always does; lane D
  /// PR 4 fix round ruling 1: every Remove tap re-signs in). Its re-sign-in
  /// succeeds and is logged in [port.calls] as 'reauthenticate'.
  late _MockAuthRepository defaultAuth;

  /// What the sign-in probe answers (fix round 1, R2): dead by default.
  late Future<SignInProbe> Function() probeAnswer;

  setUpAll(() {
    Future<String?> noPassword() async => null;
    registerFallbackValue(noPassword);
    registerFallbackValue(SignInProbe.unknown);
  });

  setUp(() {
    probeAnswer = () async => SignInProbe.dead;
    device = FakeEncryptionDevice();
    port = FakeEncryptedMessaging()
      ..setOwnDevices(OwnDeviceList(devices: [_mine, _older, _newer]));
    reported = [];
    defaultAuth = _MockAuthRepository();
    when(
      () => defaultAuth.reauthenticate(
        promptPassword: any(named: 'promptPassword'),
      ),
    ).thenAnswer((_) async {
      port.calls.add('reauthenticate');
      return const ReauthResult();
    });
  });

  Future<void> pump(
    WidgetTester tester, {
    bool flagOn = true,
    bool withPort = true,
    bool withDevice = true,
    bool withStatus = true,
    double textScale = 1,
    double width = 900,
    bool settle = true,
    GoRouter? router,
    bool deviceSignOut = false,
    MessageHistory? history,
    bool historyOn = true,
    MessageBackup? backup,
    bool backupOn = true,
    AuthRepository? authRepository,
    AppUser? user = _passwordUser,
    bool? passwordOnly,
  }) async {
    // What the repository says its re-sign-in uses (by default: the user's
    // password flag; a mixed account sets it apart).
    when(() => defaultAuth.reauthUsesPassword)
        .thenReturn(passwordOnly ?? user?.isPasswordProvider ?? false);
    when(() => defaultAuth.currentUser).thenReturn(user);
    // Fix round 1, R2: the probe before a sessions-ended result.
    // Fix round 2, F1: the screen's check goes through checkOwnRemoval.
    when(() => defaultAuth.checkOwnRemoval(any()))
        .thenAnswer((_) => probeAnswer());
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 2400);
    addTearDown(tester.view.reset);
    final onboarding = _MockOnboardingBloc();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: {
          if (flagOn) kFeatureE2eeDm,
          if (deviceSignOut) kFeatureDeviceSignOut,
          if (historyOn) kFeatureHistoryTransfer,
          if (backupOn) kFeatureEncryptedBackup,
        },
      ),
    );
    final auth = _MockAuthBloc();
    whenListen(
      auth,
      const Stream<AuthState>.empty(),
      initialState: user == null
          ? const AuthState(status: AuthStatus.unauthenticated)
          : AuthState(status: AuthStatus.authenticated, user: user),
    );
    final status = EncryptionStatusCubit(
      device: device,
      messaging: withPort ? port : null,
      flagOn: () => flagOn,
    );
    addTearDown(status.close);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<OnboardingBloc>.value(value: onboarding),
          BlocProvider<AuthBloc>.value(value: auth),
          if (withStatus)
            BlocProvider<EncryptionStatusCubit>.value(value: status),
        ],
        child: MultiRepositoryProvider(
          providers: [
            if (withDevice)
              RepositoryProvider<EncryptionDevice>.value(value: device),
            RepositoryProvider<EncryptedMessaging?>.value(
              value: withPort ? port : null,
            ),
            if (backup != null)
              RepositoryProvider<MessageBackup>.value(value: backup),
            if (history != null)
              RepositoryProvider<MessageHistory>.value(value: history),
            RepositoryProvider<UnexpectedErrorReporter?>.value(
              value: (e, _) => reported.add(e),
            ),
            RepositoryProvider<AuthRepository>.value(
              value: authRepository ?? defaultAuth,
            ),
          ],
          child: router == null
              ? MaterialApp(
                  theme: buildAppTheme(brightness: Brightness.light),
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(textScaler: TextScaler.linear(textScale)),
                    child: child!,
                  ),
                  home: EncryptionSettingsScreen(now: () => _now),
                )
              : MaterialApp.router(
                  theme: buildAppTheme(brightness: Brightness.light),
                  routerConfig: router,
                ),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  /// Taps Remove on the first row and confirms; one frame, no settle (the
  /// spinner never settles).
  Future<void> confirmRemoveFirst(WidgetTester tester) async {
    await tester.tap(_removeButtons().first);
    await tester.pumpAndSettle();
    await tester.tap(_inDialog(kDeviceRemoveAction));
    await tester.pump();
    await tester.pump();
  }

  /// The Settings list itself (the page under the row), for the access tests:
  /// the row lives in the Settings screen, not on this page.
  Future<void> pumpSettingsRow(
    WidgetTester tester, {
    required bool flagOn,
  }) async {
    await SettingsTabletRig().pump(
      tester,
      width: 390,
      height: 1800,
      location: '/settings?c=privacy',
      flags: flagOn
          ? {...kSettingsTabletFlags, kFeatureE2eeDm}
          : kSettingsTabletFlags,
      encryptionDevice: device,
      encryptedMessaging: port,
    );
  }

  Finder settingsRow() =>
      find.widgetWithText(SettingsRow, kEncryptionSettingsTitle);

  void manageAccess() {
    device.flag = E2eeFlag.off;
  }

  group('access', () {
    testWidgets(
      'access hidden: no Settings row and the route shows the unavailable headline, no port call',
      (tester) async {
        device.vaultKnown = false;
        await pump(tester, flagOn: false);
        expect(find.text(kEncryptionSettingsUnavailableTitle), findsOneWidget);
        expect(find.text(kEncryptionSettingsUnavailableBody), findsOneWidget);
        expect(port.calls, isEmpty);
        await pumpSettingsRow(tester, flagOn: false);
        expect(settingsRow(), findsNothing);
        expect(port.calls, isEmpty);
      },
    );

    testWidgets('unsupported shows help without enrollment', (tester) async {
      device.vaultStatus.value = VaultStatus.unsupported;
      await pump(tester);
      expect(find.text(kUnsupportedEncryptionBody), findsOneWidget);
      expect(find.text('About encrypted messages'), findsOneWidget);
      expect(find.text('Set up again'), findsNothing);
      expect(find.text(kEncryptionSettingsUnavailableTitle), findsOneWidget);
      expect(port.calls, isEmpty);
    });

    testWidgets('no EncryptionDevice in the tree: the same, no call', (
      tester,
    ) async {
      await pump(tester, withDevice: false);
      expect(find.text(kEncryptionSettingsUnavailableTitle), findsOneWidget);
      expect(port.calls, isEmpty);
    });

    testWidgets(
      'access manage: row and page exist, Remove works, no Set up again',
      (tester) async {
        manageAccess();
        await pump(tester, flagOn: false);
        expect(find.text(kEncryptionSettingsUnavailableTitle), findsNothing);
        expect(find.text(kDevicesHeader), findsOneWidget);
        expect(find.text(kSetUpAgainAction), findsNothing);
        await tester.tap(_removeButtons().first);
        await tester.pumpAndSettle();
        await tester.tap(_inDialog(kDeviceRemoveAction));
        await tester.pumpAndSettle();
        expect(port.removedDevices, ['ref-older']);
        // Fix round ruling 1: manage access re-signs in too (the server
        // wants a recent sign-in for every REMOTE removal), and first.
        expect(
          port.calls.where((c) => c == 'reauthenticate' || c == 'removeDevice'),
          ['reauthenticate', 'removeDevice'],
        );
        expect(find.text(kDeviceRemovedText), findsOneWidget);
        // Manage access never starts encryption: no retry, no set up.
        expect(port.retryDeviceSetupCalls, 0);
        expect(port.setUpAgainCalls, 0);
        await pumpSettingsRow(tester, flagOn: false);
        expect(settingsRow(), findsOneWidget);
      },
    );

    testWidgets('no port: the card and About only, no device call', (
      tester,
    ) async {
      await pump(tester, withPort: false);
      expect(find.text(kDevicesHeader), findsNothing);
      expect(find.text(kClaimAboutTitle), findsOneWidget);
      expect(port.calls, isEmpty);
    });
  });

  group('device rows', () {
    testWidgets('this device first, others oldest first', (tester) async {
      await pump(tester);
      // 900 dp wide: a tablet, marked as this one.
      expect(find.text('This tablet'), findsOneWidget);
      expect(find.text(kDeviceThisTitle), findsOneWidget);
      expect(find.text(deviceAddedSubtitle(_date(_mine.addedAt!))), findsOne);
      final older = tester.getTopLeft(
        find.text(deviceAddedTitle(_date(_older.addedAt!))),
      );
      final newer = tester.getTopLeft(
        find.text(deviceAddedTitle(_date(_newer.addedAt!))),
      );
      final self = tester.getTopLeft(find.text(kDeviceThisTitle).last);
      expect(self.dy, lessThan(older.dy));
      expect(older.dy, lessThan(newer.dy));
      expect(find.text('Last active 3 days ago'), findsOneWidget);
    });

    testWidgets('a held device says when it joins and offers Approve; '
        'Approve confirms, asks the port and says it worked', (tester) async {
      final until = _now.add(const Duration(hours: 20));
      port.setOwnDevices(
        OwnDeviceList(
          devices: [
            _mine,
            OwnDevice(
              ref: 'ref-held',
              thisDevice: false,
              addedAt: _now.subtract(const Duration(hours: 4)),
              inConversations: false,
              heldUntil: until,
            ),
          ],
        ),
      );
      await pump(tester);
      expect(find.textContaining('Waiting for your approval.'), findsOneWidget);
      expect(find.text(kDeviceNotJoinedPill), findsNothing);
      expect(_removeButtons(), findsOneWidget);
      final approve = find.widgetWithText(AppPillButton, kDeviceApproveAction);
      expect(approve, findsOneWidget);
      expect(tester.getSize(approve).height, greaterThanOrEqualTo(44));
      await tester.tap(approve);
      await tester.pumpAndSettle();
      expect(find.text(kDeviceApproveTitle), findsOneWidget);
      await tester.tap(_inDialog(kDeviceApproveAction));
      await tester.pumpAndSettle();
      expect(port.approvedDevices, ['ref-held']);
      expect(find.text(kDeviceApprovedText), findsOneWidget);
    });

    testWidgets('a held device shows its code on the row and in the Approve '
        'dialog (Keys audit K-5)', (tester) async {
      const code = '12345 67890 13579 24680';
      port.setOwnDevices(
        OwnDeviceList(
          devices: [
            _mine,
            OwnDevice(
              ref: 'ref-held',
              thisDevice: false,
              addedAt: _now.subtract(const Duration(hours: 4)),
              heldUntil: _now.add(const Duration(hours: 20)),
              code: code,
            ),
          ],
        ),
      );
      await pump(tester);
      expect(find.text(deviceCodeLine(code)), findsOneWidget);
      await tester.tap(
        find.widgetWithText(AppPillButton, kDeviceApproveAction),
      );
      await tester.pumpAndSettle();
      expect(find.text(deviceApproveCodeMessage(code)), findsOneWidget);
      expect(find.text(kDeviceApproveMessage), findsNothing);
      await tester.tap(_inDialog(kDeviceApproveAction));
      await tester.pumpAndSettle();
      expect(port.approvedDevices, ['ref-held']);
    });

    testWidgets('this device, held, shows its code to match; a device not '
        'held shows none', (tester) async {
      const code = '11111 22222 33333 44444';
      port.setOwnDevices(
        OwnDeviceList(
          devices: [
            OwnDevice(
              ref: 'ref-mine',
              thisDevice: true,
              addedAt: _now,
              heldUntil: _now.add(const Duration(hours: 23)),
              code: code,
            ),
            _older,
          ],
        ),
      );
      await pump(tester);
      expect(find.text(deviceThisCodeLine(code)), findsOneWidget);
      expect(find.textContaining('Code: '), findsNothing);
    });

    testWidgets('this device, held, says it waits for approval; no Approve', (
      tester,
    ) async {
      port.setOwnDevices(
        OwnDeviceList(
          devices: [
            OwnDevice(
              ref: 'ref-mine',
              thisDevice: true,
              addedAt: _now,
              heldUntil: _now.add(const Duration(hours: 23)),
            ),
            _older,
          ],
        ),
      );
      await pump(tester);
      expect(
        find.textContaining('Waiting for approval from your other device.'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(AppPillButton, kDeviceApproveAction),
        findsNothing,
      );
    });

    testWidgets('a failed approval says so and keeps the row', (tester) async {
      port.setOwnDevices(
        OwnDeviceList(
          devices: [
            _mine,
            OwnDevice(
              ref: 'ref-held',
              thisDevice: false,
              addedAt: _now,
              heldUntil: _now.add(const Duration(hours: 1)),
            ),
          ],
        ),
      );
      port.failApprove = const NetworkException('x');
      await pump(tester);
      await tester.tap(
        find.widgetWithText(AppPillButton, kDeviceApproveAction),
      );
      await tester.pumpAndSettle();
      await tester.tap(_inDialog(kDeviceApproveAction));
      await tester.pumpAndSettle();
      expect(find.text(kDeviceApproveFailedText), findsOneWidget);
      expect(
        find.widgetWithText(AppPillButton, kDeviceApproveAction),
        findsOneWidget,
      );
    });

    testWidgets(
      'an inactive device says "Not used for 30 days" and still has Remove',
      (tester) async {
        port.setOwnDevices(
          OwnDeviceList(
            devices: [
              _mine,
              OwnDevice(
                ref: 'ref-old',
                thisDevice: false,
                addedAt: _daysAgo(300),
                inactive: true,
              ),
            ],
          ),
        );
        await pump(tester);
        expect(find.text(kDeviceInactive), findsOneWidget);
        expect(find.text(kDeviceRemovedText), findsNothing);
        expect(_removeButtons(), findsOneWidget);
      },
    );

    testWidgets(
      'a device in conversations but not in the directory shows the warning pill and note and no Remove',
      (tester) async {
        port.setOwnDevices(
          OwnDeviceList(
            devices: [
              _mine,
              OwnDevice(
                ref: 'ref-ghost',
                thisDevice: false,
                inDirectory: false,
                inConversations: true,
              ),
            ],
          ),
        );
        await pump(tester);
        expect(find.text(kDeviceUnlistedPill), findsOneWidget);
        expect(find.text(kDeviceUnlistedNote), findsOneWidget);
        expect(find.text(kDeviceUnknownDate), findsOneWidget);
        expect(_removeButtons(), findsNothing);
      },
    );

    testWidgets(
      'a device in the directory but in no conversation shows the neutral pill',
      (tester) async {
        port.setOwnDevices(
          OwnDeviceList(
            devices: [
              _mine,
              OwnDevice(
                ref: 'ref-new',
                thisDevice: false,
                addedAt: _daysAgo(1),
              ),
            ],
          ),
        );
        await pump(tester);
        expect(find.text(kDeviceNotJoinedPill), findsOneWidget);
        expect(_removeButtons(), findsOneWidget);
      },
    );

    testWidgets('this device has no Remove', (tester) async {
      port.setOwnDevices(OwnDeviceList(devices: [_mine]));
      await pump(tester);
      expect(_removeButtons(), findsNothing);
      expect(find.byType(OwnDeviceRow), findsOneWidget);
    });

    testWidgets('this device not in the directory nor in conversations', (
      tester,
    ) async {
      port.setOwnDevices(const OwnDeviceList());
      await pump(tester);
      expect(find.text(kDeviceNotSetUp), findsOneWidget);
    });

    testWidgets('no device id appears anywhere on the page', (tester) async {
      await pump(tester);
      for (final text in tester.widgetList<Text>(find.byType(Text))) {
        expect(text.data ?? '', isNot(contains('ref-')));
      }
      expect(find.bySemanticsLabel(RegExp('ref-')), findsNothing);
    });
  });

  group('removal', () {
    testWidgets(
      'Remove asks with the exact R17 sentence, calls the port only on confirm and shows "Device removed"',
      (tester) async {
        await pump(tester);
        await tester.tap(_removeButtons().first);
        await tester.pumpAndSettle();
        expect(find.text(kDeviceRemoveTitle), findsOneWidget);
        expect(find.text(kDeviceRemoveMessage), findsOneWidget);
        expect(
          kDeviceRemoveMessage,
          contains(
            'Until each conversation has been updated, that device may still receive and send messages.',
          ),
        );
        expect(port.removedDevices, isEmpty);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(port.removedDevices, isEmpty);
        await tester.tap(_removeButtons().first);
        await tester.pumpAndSettle();
        await tester.tap(_inDialog(kDeviceRemoveAction));
        await tester.pumpAndSettle();
        expect(port.removedDevices, ['ref-older']);
        expect(find.text(kDeviceRemovedText), findsOneWidget);
        expect(port.calls.where((c) => c == 'ownDevices'), hasLength(2));
      },
    );

    for (final (name, error) in <(String, Object)>[
      ('a typed refusal', const UnknownApiException('x')),
      ('a network error', const NetworkException('x')),
    ]) {
      testWidgets(
        'removal failure says the device can still read and send, and names block and reset ($name)',
        (tester) async {
          await pump(tester);
          port.failNextOn('removeDevice', error);
          await tester.tap(_removeButtons().first);
          await tester.pumpAndSettle();
          await tester.tap(_inDialog(kDeviceRemoveAction));
          await tester.pumpAndSettle();
          expect(find.text(kDeviceRemoveFailedText), findsOneWidget);
          expect(kDeviceRemoveFailedText, contains('can still read and send'));
          expect(kDeviceRemoveFailedText, contains('block the person'));
          expect(kDeviceRemoveFailedText, contains('reset encryption'));
          expect(find.text(kDeviceRemovedText), findsNothing);
          expect(_removeButtons(), findsNWidgets(2));
        },
      );
    }

    testWidgets('removalsPending 12 shows the count and the note', (
      tester,
    ) async {
      port.removalsPending.value = 12;
      await pump(tester);
      expect(find.text('12 conversations still to update'), findsOneWidget);
      expect(find.text(kRemovalsNote), findsOneWidget);
    });

    testWidgets('removalsPending 1 uses the singular', (tester) async {
      port.removalsPending.value = 1;
      await pump(tester);
      expect(find.text('1 conversation still to update'), findsOneWidget);
    });

    testWidgets('removalsPending 0 shows no progress line', (tester) async {
      await pump(tester);
      expect(find.text(kRemovalsNote), findsNothing);
    });
  });

  // Lane D PR 4 (fix round ruling 1): EVERY Remove tap (a REMOTE removal of
  // another device) asks the user to sign in again BEFORE anything is sent,
  // whatever device_sign_out says (the server wants a recent sign-in for
  // every REMOTE removal). device_sign_out only adds the copy: the named
  // title, "signed out on all your devices, this one too" and the footer.
  group('removal: confirm it is you', () {
    late _MockAuthRepository authRepo;

    setUp(() => authRepo = defaultAuth);

    Future<void> openAndConfirmRemove(WidgetTester tester) async {
      await tester.tap(_removeButtons().first);
      await tester.pumpAndSettle();
      await tester.tap(_inDialog(kDeviceRemoveAction));
      await tester.pumpAndSettle();
    }

    testWidgets('the dialog names the device and the sign-out; "Confirm '
        'it\'s you" comes before the removal is sent', (tester) async {
      await pump(tester, deviceSignOut: true, user: _googleUser);
      await tester.tap(_removeButtons().first);
      await tester.pumpAndSettle();
      expect(
        find.text(deviceRemoveTitleNamed(_date(_older.addedAt!))),
        findsOneWidget,
      );
      expect(find.text(kDeviceRemoveSignOutMessage), findsOneWidget);
      await tester.tap(_inDialog(kDeviceRemoveAction));
      await tester.pumpAndSettle();

      expect(find.text(kConfirmItsYouTitle), findsOneWidget);
      expect(find.text(kConfirmItsYouBody), findsOneWidget);
      expect(port.removedDevices, isEmpty);
      expect(port.calls, isNot(contains('reauthenticate')));

      await tester.tap(find.text(kConfirmItsYouAction));
      await tester.pumpAndSettle();
      final order = port.calls
          .where((c) => c == 'reauthenticate' || c == 'removeDevice')
          .toList();
      expect(order, ['reauthenticate', 'removeDevice']);
      expect(port.removedDevices, ['ref-older']);
      expect(find.text(kDeviceRemovedText), findsOneWidget);
    });

    testWidgets('Cancel at "Confirm it\'s you" sends nothing and says '
        'nothing', (tester) async {
      await pump(tester, deviceSignOut: true, user: _googleUser);
      await openAndConfirmRemove(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(port.removedDevices, isEmpty);
      expect(port.calls, isNot(contains('reauthenticate')));
      expect(find.byType(SnackBar), findsNothing);
      expect(_removeButtons(), findsNWidgets(2));
    });

    testWidgets('a failed sign-in sends nothing and shows its text', (
      tester,
    ) async {
      when(
        () => authRepo.reauthenticate(
          promptPassword: any(named: 'promptPassword'),
        ),
      ).thenThrow(const AuthFailure.network());
      await pump(tester, deviceSignOut: true, user: _googleUser);
      await openAndConfirmRemove(tester);
      await tester.tap(find.text(kConfirmItsYouAction));
      await tester.pumpAndSettle();
      expect(port.removedDevices, isEmpty);
      expect(find.text(const AuthFailure.network().message), findsOneWidget);
      expect(find.text(kDeviceRemoveFailedText), findsNothing);
    });

    testWidgets('a password account goes straight to the password sign-in', (
      tester,
    ) async {
      await pump(tester, deviceSignOut: true, user: _passwordUser);
      await openAndConfirmRemove(tester);
      expect(find.text(kConfirmItsYouBody), findsNothing);
      expect(port.calls.where((c) => c == 'reauthenticate'), hasLength(1));
      expect(port.removedDevices, ['ref-older']);
    });

    // Fix round ruling 5.
    testWidgets('N5: a second REAUTH_REQUIRED says the sign-in could not be '
        'confirmed (not the conversation text)', (tester) async {
      await pump(tester, user: _googleUser);
      port.failNextOn(
        'removeDevice',
        const ReauthRequiredException('Please sign in again.'),
      );
      await openAndConfirmRemove(tester);
      await tester.tap(find.text(kConfirmItsYouAction));
      await tester.pumpAndSettle();
      port.failNextOn(
        'removeDevice',
        const ReauthRequiredException('Please sign in again.'),
      );
      await tester.tap(find.text(kConfirmItsYouAction));
      await tester.pumpAndSettle();
      expect(find.text(kDeviceRemoveReauthFailedText), findsOneWidget);
      expect(find.text(kDeviceRemoveFailedText), findsNothing);
    });

    testWidgets('N6: the password path says the sign-in expired before the '
        'second password prompt', (tester) async {
      await pump(tester, user: _passwordUser);
      port.failNextOn(
        'removeDevice',
        const ReauthRequiredException('Please sign in again.'),
      );
      await openAndConfirmRemove(tester);
      expect(find.text(kConfirmItsYouAgainBody), findsOneWidget);
      await tester.tap(find.text(kConfirmItsYouAction));
      await tester.pumpAndSettle();
      expect(port.calls.where((c) => c == 'reauthenticate'), hasLength(2));
      expect(port.removedDevices, ['ref-older', 'ref-older']);
    });

    testWidgets('N7: while a sign-in runs, no row offers Remove (as while a '
        'removal runs)', (tester) async {
      final signIn = Completer<ReauthResult>();
      when(
        () => defaultAuth.reauthenticate(
          promptPassword: any(named: 'promptPassword'),
        ),
      ).thenAnswer((_) => signIn.future);
      await pump(tester, user: _googleUser);
      await openAndConfirmRemove(tester);
      await tester.tap(find.text(kConfirmItsYouAction));
      await tester.pumpAndSettle();
      expect(_removeButtons(), findsNothing);
      signIn.complete(const ReauthResult());
      await tester.pumpAndSettle();
      expect(port.removedDevices, ['ref-older']);
    });

    testWidgets('a double tap on Continue starts one sign-in', (tester) async {
      await pump(tester, user: _googleUser);
      await openAndConfirmRemove(tester);
      final action = find.text(kConfirmItsYouAction).hitTestable();
      final point = tester.getCenter(action);
      await tester.tap(action);
      expect(action, findsNothing);
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(port.calls.where((c) => c == 'reauthenticate'), hasLength(1));
      expect(port.removedDevices, ['ref-older']);
    });

    testWidgets('a mixed account (Google and a password) gets the Continue '
        'step, so the Google popup opens on a tap', (tester) async {
      await pump(tester, user: _passwordUser, passwordOnly: false);
      await openAndConfirmRemove(tester);
      expect(find.text(kConfirmItsYouBody), findsOneWidget);
      expect(port.calls, isNot(contains('reauthenticate')));
      await tester.tap(find.text(kConfirmItsYouAction));
      await tester.pumpAndSettle();
      expect(port.removedDevices, ['ref-older']);
    });

    testWidgets('REAUTH_REQUIRED (the call missed the window): the same '
        'prompt again, and on success the removal is sent again', (
      tester,
    ) async {
      await pump(tester, deviceSignOut: true, user: _googleUser);
      port.failNextOn(
        'removeDevice',
        const ReauthRequiredException('Please sign in again.'),
      );
      await openAndConfirmRemove(tester);
      await tester.tap(find.text(kConfirmItsYouAction));
      await tester.pumpAndSettle();

      expect(find.text(kConfirmItsYouAgainBody), findsOneWidget);
      expect(find.text(kDeviceRemoveFailedText), findsNothing);
      await tester.tap(find.text(kConfirmItsYouAction));
      await tester.pumpAndSettle();
      expect(port.calls.where((c) => c == 'reauthenticate'), hasLength(2));
      expect(port.removedDevices, ['ref-older', 'ref-older']);
      expect(find.text(kDeviceRemovedText), findsOneWidget);
    });

    testWidgets('device_sign_out off: the old dialog text, but '
        'still "Confirm it\'s you" before the removal is sent', (tester) async {
      await pump(tester, user: _googleUser);
      await tester.tap(_removeButtons().first);
      await tester.pumpAndSettle();
      expect(find.text(kDeviceRemoveTitle), findsOneWidget);
      expect(find.text(kDeviceRemoveMessage), findsOneWidget);
      expect(find.text(kDeviceRemoveSignOutMessage), findsNothing);
      await tester.tap(_inDialog(kDeviceRemoveAction));
      await tester.pumpAndSettle();
      expect(find.text(kConfirmItsYouTitle), findsOneWidget);
      expect(port.removedDevices, isEmpty);
      await tester.tap(find.text(kConfirmItsYouAction));
      await tester.pumpAndSettle();
      expect(
        port.calls.where((c) => c == 'reauthenticate' || c == 'removeDevice'),
        ['reauthenticate', 'removeDevice'],
      );
      expect(port.removedDevices, ['ref-older']);
    });

    testWidgets('manage access (e2ee_dm off, a vault here): "Confirm it\'s '
        'you" before the removal too', (tester) async {
      manageAccess();
      await pump(tester, flagOn: false, user: _googleUser);
      await openAndConfirmRemove(tester);
      expect(find.text(kConfirmItsYouTitle), findsOneWidget);
      expect(port.removedDevices, isEmpty);
      await tester.tap(find.text(kConfirmItsYouAction));
      await tester.pumpAndSettle();
      expect(
        port.calls.where((c) => c == 'reauthenticate' || c == 'removeDevice'),
        ['reauthenticate', 'removeDevice'],
      );
    });

    testWidgets('REAUTH_REQUIRED never re-sends without a prompt: a cancelled '
        're-ask sends nothing more', (tester) async {
      await pump(tester, user: _googleUser);
      port.failNextOn(
        'removeDevice',
        const ReauthRequiredException('Please sign in again.'),
      );
      await openAndConfirmRemove(tester);
      await tester.tap(find.text(kConfirmItsYouAction));
      await tester.pumpAndSettle();
      expect(find.text(kConfirmItsYouAgainBody), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(port.removedDevices, ['ref-older']);
    });

    // Plan 5b Task 14b item 4: the answer of `removeDevice` keys the result
    // text, but only with device_sign_out on (read live). Remover copy
    // (controller ruling 2026-11-27): a true answer is a cut the server made
    // (H1 revoked this device's sign-in too), so it gives the sessions-ended
    // dialog whatever this client's flag snapshot says (here the probe finds
    // this sign-in dead, the default).
    for (final c in <(bool, bool?, String)>[
      (true, true, kDeviceRemovedThisDeviceToo),
      (true, false, kDeviceRemovedSessionsKept),
      (true, null, kDeviceRemovedText),
      (false, true, kDeviceRemovedThisDeviceToo),
      (false, false, kDeviceRemovedText),
      (false, null, kDeviceRemovedText),
    ]) {
      testWidgets('device_sign_out ${c.$1 ? 'on' : 'off'} with other_sessions_'
          'ended ${c.$2}: the result is the right text', (tester) async {
        await pump(tester, deviceSignOut: c.$1);
        port.nextRemoval = DeviceRemoval(otherSessionsEnded: c.$2);
        await openAndConfirmRemove(tester);
        for (final text in [
          kDeviceRemovedThisDeviceToo,
          kDeviceRemovedSessionsEnded,
          kDeviceRemovedSessionsKept,
          kDeviceRemovedText,
        ]) {
          expect(
            find.text(text),
            text == c.$3 ? findsOneWidget : findsNothing,
            reason: text,
          );
        }
      });
    }

    // Remover copy (controller ruling 2026-11-27, H1 options a + b).
    group('every session ended', () {
      Finder signInAgain() =>
          find.widgetWithText(AppPillButton, kDeviceRemovedSignInAgainAction);

      testWidgets('the result is a dialog first; this device signs out only '
          'once it closes', (tester) async {
        await pump(tester, deviceSignOut: true);
        port.nextRemoval = const DeviceRemoval(otherSessionsEnded: true);
        await openAndConfirmRemove(tester);
        expect(find.text(kDeviceRemovedSignInAgainTitle), findsOneWidget);
        expect(find.text(kDeviceRemovedThisDeviceToo), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
        verifyNever(
          () => defaultAuth.reportRemovalSignedOutAll(
            any(),
            probed: any(named: 'probed'),
          ),
        );

        // Neither the barrier nor Escape closes it (fix round 1, m1).
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(signInAgain(), findsOneWidget);
        verifyNever(
          () => defaultAuth.reportRemovalSignedOutAll(
            any(),
            probed: any(named: 'probed'),
          ),
        );

        await tester.tap(signInAgain());
        await tester.pumpAndSettle();
        expect(find.text(kDeviceRemovedThisDeviceToo), findsNothing);
        verify(
          () => defaultAuth.reportRemovalSignedOutAll(
            'uid-1',
            probed: any(named: 'probed'),
          ),
        ).called(1);
      });

      // Fix round 1, R2: the probe runs BEFORE anything is shown.
      testWidgets('the probe runs under the row\'s spinner, before the '
          'dialog', (tester) async {
        final gate = Completer<SignInProbe>();
        probeAnswer = () => gate.future;
        await pump(tester, deviceSignOut: true);
        port.nextRemoval = const DeviceRemoval(otherSessionsEnded: true);
        await tester.tap(_removeButtons().first);
        await tester.pumpAndSettle();
        await tester.tap(_inDialog(kDeviceRemoveAction));
        await tester.pump();
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsWidgets);
        expect(signInAgain(), findsNothing);
        verify(() => defaultAuth.checkOwnRemoval('uid-1')).called(1);
        gate.complete(SignInProbe.dead);
        await tester.pumpAndSettle();
        expect(signInAgain(), findsOneWidget);
      });

      testWidgets('probe alive (this sign-in was not revoked): the old '
          '"other devices" snackbar, no dialog, no sign-out', (tester) async {
        probeAnswer = () async => SignInProbe.alive;
        await pump(tester, deviceSignOut: true);
        port.nextRemoval = const DeviceRemoval(otherSessionsEnded: true);
        await openAndConfirmRemove(tester);
        expect(signInAgain(), findsNothing);
        expect(find.text(kDeviceRemovedSessionsEnded), findsOneWidget);
        expect(find.text(kDeviceRemovedThisDeviceToo), findsNothing);
        verifyNever(
          () => defaultAuth.reportRemovalSignedOutAll(
            any(),
            probed: any(named: 'probed'),
          ),
        );
      });

      testWidgets('probe unknown (offline): the dialog, then sign-out', (
        tester,
      ) async {
        probeAnswer = () async => SignInProbe.unknown;
        await pump(tester, deviceSignOut: true);
        port.nextRemoval = const DeviceRemoval(otherSessionsEnded: true);
        await openAndConfirmRemove(tester);
        await tester.tap(signInAgain());
        await tester.pumpAndSettle();
        // Fix round 2, F1: the report carries the answer it already has,
        // so the bloc does not probe a second time.
        verify(
          () => defaultAuth.reportRemovalSignedOutAll(
            'uid-1',
            probed: SignInProbe.unknown,
          ),
        ).called(1);
      });

      testWidgets('probe dead: the report carries probed: dead', (
        tester,
      ) async {
        await pump(tester, deviceSignOut: true);
        port.nextRemoval = const DeviceRemoval(otherSessionsEnded: true);
        await openAndConfirmRemove(tester);
        await tester.tap(signInAgain());
        await tester.pumpAndSettle();
        verify(
          () => defaultAuth.reportRemovalSignedOutAll(
            'uid-1',
            probed: SignInProbe.dead,
          ),
        ).called(1);
      });

      // Fix round 2, F1: the session ended during the check (the SDK
      // signed out on its own; the bloc already holds the remover's
      // reason): no dialog, the report still lands.
      testWidgets('the session ending during the check shows no dialog and '
          'still reports', (tester) async {
        AppUser? current = _passwordUser;
        probeAnswer = () async {
          current = null;
          return SignInProbe.dead;
        };
        await pump(tester, deviceSignOut: true);
        when(() => defaultAuth.currentUser).thenAnswer((_) => current);
        port.nextRemoval = const DeviceRemoval(otherSessionsEnded: true);
        await openAndConfirmRemove(tester);
        expect(signInAgain(), findsNothing);
        verify(
          () => defaultAuth.reportRemovalSignedOutAll(
            'uid-1',
            probed: SignInProbe.dead,
          ),
        ).called(1);
      });

      // Fix round 2, F4: a rebuild of the open dialog (a resize or a
      // rotation) never reports.
      testWidgets('resizing while the dialog is open does not report', (
        tester,
      ) async {
        await pump(tester, deviceSignOut: true);
        port.nextRemoval = const DeviceRemoval(otherSessionsEnded: true);
        await openAndConfirmRemove(tester);
        expect(signInAgain(), findsOneWidget);
        tester.view.physicalSize = const Size(2400, 900);
        await tester.pumpAndSettle();
        tester.view.physicalSize = const Size(400, 2400);
        await tester.pumpAndSettle();
        expect(signInAgain(), findsOneWidget);
        verifyNever(
          () => defaultAuth.reportRemovalSignedOutAll(
            any(),
            probed: any(named: 'probed'),
          ),
        );
        await tester.tap(signInAgain());
        await tester.pumpAndSettle();
        verify(
          () => defaultAuth.reportRemovalSignedOutAll(
            'uid-1',
            probed: any(named: 'probed'),
          ),
        ).called(1);
      });

      // Fix round 1, m2: the router removes the page while the dialog is
      // open; the sign-out is still reported, once.
      testWidgets('the router removing the page under the open dialog still '
          'reports, once', (tester) async {
        final router = GoRouter(
          initialLocation: '/settings/encryption',
          routes: [
            GoRoute(
              path: '/settings/encryption',
              builder: (_, _) => EncryptionSettingsScreen(now: () => _now),
            ),
            GoRoute(
              path: '/elsewhere',
              builder: (_, _) => const Scaffold(body: Text('elsewhere')),
            ),
          ],
        );
        addTearDown(router.dispose);
        await pump(tester, deviceSignOut: true, router: router);
        port.nextRemoval = const DeviceRemoval(otherSessionsEnded: true);
        await openAndConfirmRemove(tester);
        expect(signInAgain(), findsOneWidget);
        router.go('/elsewhere');
        await tester.pumpAndSettle();
        expect(find.text('elsewhere'), findsOneWidget);
        expect(signInAgain(), findsNothing);
        verify(
          () => defaultAuth.reportRemovalSignedOutAll(
            'uid-1',
            probed: any(named: 'probed'),
          ),
        ).called(1);
      });

      testWidgets('closing it with back signs out too', (tester) async {
        await pump(tester, deviceSignOut: true);
        port.nextRemoval = const DeviceRemoval(otherSessionsEnded: true);
        await openAndConfirmRemove(tester);
        expect(signInAgain(), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(signInAgain(), findsNothing);
        verify(
          () => defaultAuth.reportRemovalSignedOutAll(
            'uid-1',
            probed: any(named: 'probed'),
          ),
        ).called(1);
      });

      for (final ended in <bool?>[false, null]) {
        testWidgets('other_sessions_ended $ended: the old snackbar, no '
            'dialog and no sign-out', (tester) async {
          await pump(tester, deviceSignOut: true);
          port.nextRemoval = DeviceRemoval(otherSessionsEnded: ended);
          await openAndConfirmRemove(tester);
          expect(signInAgain(), findsNothing);
          expect(
            find.text(
              ended == false ? kDeviceRemovedSessionsKept : kDeviceRemovedText,
            ),
            findsOneWidget,
          );
          verifyNever(
            () => defaultAuth.reportRemovalSignedOutAll(
              any(),
              probed: any(named: 'probed'),
            ),
          );
        });
      }

      testWidgets('a failed removal signs nobody out', (tester) async {
        await pump(tester, deviceSignOut: true);
        port.nextRemoval = const DeviceRemoval(otherSessionsEnded: true);
        port.failNextOn('removeDevice', const NetworkException('offline'));
        await openAndConfirmRemove(tester);
        expect(find.text(kDeviceRemoveFailedText), findsOneWidget);
        expect(signInAgain(), findsNothing);
        verifyNever(
          () => defaultAuth.reportRemovalSignedOutAll(
            any(),
            probed: any(named: 'probed'),
          ),
        );
      });

      testWidgets('a screen gone before the answer still signs out (no '
          'dialog)', (tester) async {
        await pump(tester, deviceSignOut: true);
        port.nextRemoval = const DeviceRemoval(otherSessionsEnded: true);
        final gate = port.holdRemoveDevice = Completer<void>();
        await tester.tap(_removeButtons().first);
        await tester.pumpAndSettle();
        await tester.tap(_inDialog(kDeviceRemoveAction));
        await tester.pump();
        await tester.pump();
        await tester.pumpWidget(const SizedBox());
        gate.complete();
        await tester.pumpAndSettle();
        expect(signInAgain(), findsNothing);
        verify(
          () => defaultAuth.reportRemovalSignedOutAll(
            'uid-1',
            probed: any(named: 'probed'),
          ),
        ).called(1);
      });
    });
  });

  test('the removed result is keyed on other_sessions_ended', () {
    // Remover copy fix round 1 (R2, n1): the snackbar line is for a probe
    // that found this sign-in alive; the dialog says this device too.
    expect(
      deviceRemovedText(otherSessionsEnded: true),
      'Removed. Your other devices were signed out.',
    );
    expect(
      kDeviceRemovedThisDeviceToo,
      'Removed. This device was signed out too. Sign in again to keep going.',
    );
    expect(kSignedOutAfterOwnRemovalNotice, isNot(kDeviceRemovedThisDeviceToo));
    expect(
      deviceRemovedText(otherSessionsEnded: false),
      // Task 13b ruling 3 (#1097 audit H1): no password advice; a password
      // change alone may not sign a thief out. 13b-i review I2: the cut was
      // not made, so the removed device stays signed in too. Branch audit
      // L3: no step a lost-device user cannot take, and honest that the
      // removal commits may still be pending.
      "Removed. It won't get new encrypted messages once the removal "
      "finishes. That device wasn't signed out of your account.",
    );
    expect(kDeviceRemovedSessionsKept, isNot(contains('password')));
    // I2: never implies that removing the device signed it out.
    expect(kDeviceRemovedSessionsKept, isNot(contains('until you remove')));
    // L3: no "sign out on it" (a lost device cannot be reached).
    expect(kDeviceRemovedSessionsKept, isNot(contains('sign out on it')));
    expect(deviceRemovedText(), kDeviceRemovedText);
    expect(
      kDeviceRemoveSignOutMessage,
      startsWith(
        'It will stop receiving your encrypted messages. You\'ll also be '
        'signed out on all your devices, this one too, and you\'ll need to '
        'sign in again.',
      ),
    );
    expect(
      kDeviceRemoveSignOutMessage,
      contains(
        'Until each conversation has been updated, that device may still '
        'receive and send messages.',
      ),
    );
  });

  group('list reading', () {
    testWidgets(
      'directoryKnown false says the list could not be read, with Try again, and shows no false warning',
      (tester) async {
        port.setOwnDevices(
          OwnDeviceList(
            devices: [_mine, _older.copyForTest(inDirectory: false)],
            directoryKnown: false,
          ),
        );
        await pump(tester);
        expect(find.text(kDevicesLoadFailed), findsOneWidget);
        expect(find.text(kStatusTryAgain), findsOneWidget);
        // The port cannot say why, so never the offline note.
        expect(find.text(kDevicesOfflineNote), findsNothing);
        expect(find.text(kDeviceThisTitle), findsOneWidget);
        // A device the directory could not confirm is not "unlisted".
        expect(find.text(kDeviceUnlistedPill), findsNothing);
        expect(find.text(kDeviceUnlistedNote), findsNothing);
        expect(find.text(kDeviceNotSetUp), findsNothing);
      },
    );

    testWidgets(
      'directoryKnown false with this device missing from the list does not say "Not set up"',
      (tester) async {
        port.setOwnDevices(const OwnDeviceList(directoryKnown: false));
        await pump(tester);
        expect(find.text(kDeviceNotSetUp), findsNothing);
        expect(find.text(kDeviceUnlistedPill), findsNothing);
      },
    );

    testWidgets('no other device shows Remove while the directory is unread', (
      tester,
    ) async {
      port.setOwnDevices(
        OwnDeviceList(devices: [_mine, _older, _newer], directoryKnown: false),
      );
      await pump(tester);
      expect(_removeButtons(), findsNothing);
    });

    testWidgets('Try again reads the list again', (tester) async {
      port.setOwnDevices(
        OwnDeviceList(devices: [_mine, _older], directoryKnown: false),
      );
      await pump(tester);
      port.setOwnDevices(OwnDeviceList(devices: [_mine, _older]));
      await tester.tap(find.text(kStatusTryAgain));
      await tester.pumpAndSettle();
      expect(find.text(kDevicesLoadFailed), findsNothing);
      expect(_removeButtons(), findsOneWidget);
    });

    testWidgets('a rate-limited answer shows no warning', (tester) async {
      await pump(tester);
      expect(find.text(kDevicesOfflineNote), findsNothing);
      expect(find.text(kDevicesLoadFailed), findsNothing);
    });

    testWidgets('ownDevices throwing shows the error view with Retry', (
      tester,
    ) async {
      port.failNextOn('ownDevices', const NetworkException('x'));
      await pump(tester);
      expect(find.text('Retry'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text(kDevicesHeader), findsOneWidget);
    });
  });

  group('status', () {
    testWidgets(
      'deviceLimitReached shows the card and five rows, and removing one calls retryDeviceSetup',
      (tester) async {
        device.deviceKeys.value = DeviceKeysStatus.deviceLimitReached;
        port.setOwnDevices(
          OwnDeviceList(
            devices: [
              _mine,
              for (var i = 0; i < 4; i++)
                OwnDevice(
                  ref: 'ref-$i',
                  thisDevice: false,
                  addedAt: _daysAgo(100 + i),
                  inConversations: true,
                ),
            ],
          ),
        );
        await pump(tester);
        expect(find.text(kStatusDeviceLimitTitle), findsOneWidget);
        expect(find.byType(OwnDeviceRow), findsNWidgets(5));
        expect(_removeButtons(), findsNWidgets(4));
        await tester.tap(_removeButtons().first);
        await tester.pumpAndSettle();
        await tester.tap(_inDialog(kDeviceRemoveAction));
        await tester.pumpAndSettle();
        expect(port.retryDeviceSetupCalls, 1);
      },
    );

    testWidgets(
      'removedElsewhere shows the card with Set up again, Check again and Sign out and hides the device groups',
      (tester) async {
        port.removedElsewhere.value = true;
        await pump(tester);
        expect(find.text(kStatusRemovedTitle), findsOneWidget);
        expect(find.text(kSetUpAgainAction), findsOneWidget);
        expect(find.text(kStatusCheckAgain), findsOneWidget);
        expect(find.text(kSignOutVaultLabel), findsOneWidget);
        expect(find.text(kDevicesHeader), findsNothing);
        expect(port.calls, isNot(contains('ownDevices')));
      },
    );

    testWidgets(
      'removedElsewhere with mayStart false has Check again and Sign out only',
      (tester) async {
        manageAccess();
        port.removedElsewhere.value = true;
        await pump(tester, flagOn: false);
        expect(find.text(kSetUpAgainAction), findsNothing);
        expect(find.text(kStatusCheckAgain), findsOneWidget);
        expect(find.text(kSignOutVaultLabel), findsOneWidget);
      },
    );

    testWidgets('Check again calls checkRemovedAgain once and asks nothing', (
      tester,
    ) async {
      port.removedElsewhere.value = true;
      await pump(tester);
      await tester.tap(find.text(kStatusCheckAgain));
      await tester.pumpAndSettle();
      expect(port.checkRemovedAgainCalls, 1);
      expect(find.byType(AppConfirmDialog), findsNothing);
    });

    testWidgets('Set up again asks first and calls the port on confirm', (
      tester,
    ) async {
      port.removedElsewhere.value = true;
      await pump(tester);
      await tester.tap(find.text(kSetUpAgainAction));
      await tester.pumpAndSettle();
      expect(find.text(kSetUpAgainTitle), findsOneWidget);
      expect(port.setUpAgainCalls, 0);
      await tester.tap(_inDialog(kSetUpAgainAction));
      await tester.pumpAndSettle();
      expect(port.setUpAgainCalls, 1);
    });

    testWidgets(
      'vault keyLost: card with Try again and Reset, no device call',
      (tester) async {
        device.vaultStatus.value = VaultStatus.keyLost;
        await pump(tester);
        expect(find.text(kStatusKeyLostTitle), findsOneWidget);
        expect(find.text(kStatusTryAgain), findsOneWidget);
        // Task 12: Reset opens the reset screen.
        expect(find.text(kStatusReset), findsOneWidget);
        expect(find.text(kDevicesHeader), findsNothing);
        expect(port.calls, isEmpty);
        expect(find.text(kClaimAboutTitle), findsOneWidget);
      },
    );

    testWidgets('Reset on the status card opens the reset route', (
      tester,
    ) async {
      device.vaultStatus.value = VaultStatus.keyLost;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) =>
                EncryptionSettingsScreen(now: () => _now),
          ),
          GoRoute(
            path: AppRouter.resetEncryptionPath,
            builder: (context, state) =>
                const Scaffold(body: Text('reset page')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await pump(tester, router: router);
      await tester.tap(find.text(kStatusReset));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRouter.resetEncryptionPath);
      expect(find.text('reset page'), findsOneWidget);
    });
  });

  // Plan 5b Task 14b item 5: a removal the server answered REAUTH_REQUIRED
  // waits for a fresh sign-in. The banner is not gated on device_sign_out.
  group('parked removals', () {
    Finder confirmAction() =>
        find.widgetWithText(AppPillButton, kConfirmItsYouTitle);
    Finder dropAction() =>
        find.widgetWithText(AppPillButton, kParkedRemovalDropAction);

    testWidgets('nothing parked: no banner', (tester) async {
      await pump(tester);
      expect(confirmAction(), findsNothing);
      expect(dropAction(), findsNothing);
    });

    for (final signOut in [false, true]) {
      testWidgets('a parked removal shows the banner with device_sign_out '
          '$signOut, never its ref', (tester) async {
        port.park(['ref-older']);
        await pump(tester, deviceSignOut: signOut);
        expect(find.text(parkedRemovalsText(1)), findsOneWidget);
        expect(confirmAction(), findsOneWidget);
        expect(dropAction(), findsOneWidget);
        expect(find.textContaining('ref-older'), findsNothing);
      });
    }

    testWidgets('several parked removals are counted', (tester) async {
      port.park(['ref-older', 'ref-newer']);
      await pump(tester);
      expect(find.text(parkedRemovalsText(2)), findsOneWidget);
    });

    testWidgets('manage access (flag off, a vault) shows it too', (
      tester,
    ) async {
      manageAccess();
      port.park(['ref-older']);
      await pump(tester, flagOn: false);
      expect(find.text(parkedRemovalsText(1)), findsOneWidget);
    });

    testWidgets('Confirm it\'s you signs in BEFORE removeDevice, then the '
        'banner goes and the result is said', (tester) async {
      port.park(['ref-older']);
      await pump(tester);
      expect(port.removedDevices, isEmpty);
      await tester.tap(confirmAction());
      await tester.pumpAndSettle();
      expect(
        port.calls.where((c) => c == 'reauthenticate' || c == 'removeDevice'),
        ['reauthenticate', 'removeDevice'],
      );
      expect(port.removedDevices, ['ref-older']);
      expect(confirmAction(), findsNothing);
      expect(find.text(kDeviceRemovedText), findsOneWidget);
    });

    testWidgets('a cancelled re-sign-in never calls removeDevice and the '
        'banner stays', (tester) async {
      port.park(['ref-older']);
      await pump(tester, user: _googleUser);
      await tester.tap(confirmAction());
      await tester.pumpAndSettle();
      expect(find.text(kConfirmItsYouTitle), findsWidgets);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(port.removedDevices, isEmpty);
      expect(port.calls, isNot(contains('removeDevice')));
      expect(confirmAction(), findsOneWidget);
    });

    testWidgets('with device_sign_out on the result carries '
        'other_sessions_ended', (tester) async {
      port.park(['ref-older']);
      port.nextRemoval = const DeviceRemoval(otherSessionsEnded: true);
      await pump(tester, deviceSignOut: true);
      await tester.tap(confirmAction());
      await tester.pumpAndSettle();
      expect(find.text(kDeviceRemovedThisDeviceToo), findsOneWidget);
      // Remover copy (ruling 2026-11-27): the same dialog, then sign-out.
      verifyNever(
        () => defaultAuth.reportRemovalSignedOutAll(
          any(),
          probed: any(named: 'probed'),
        ),
      );
      await tester.tap(find.text(kDeviceRemovedSignInAgainAction));
      await tester.pumpAndSettle();
      verify(
        () => defaultAuth.reportRemovalSignedOutAll(
          'uid-1',
          probed: any(named: 'probed'),
        ),
      ).called(1);
    });

    testWidgets('several removals where any answer ended the sessions: the '
        'sessions-ended dialog, then sign-out', (tester) async {
      port.park(['ref-older', 'ref-newer']);
      port.queueRemovals(const [
        DeviceRemoval(otherSessionsEnded: false),
        DeviceRemoval(otherSessionsEnded: true),
      ]);
      await pump(tester, deviceSignOut: true);
      await tester.tap(confirmAction());
      await tester.pumpAndSettle();
      expect(find.text(kDeviceRemovedThisDeviceToo), findsOneWidget);
      await tester.tap(find.text(kDeviceRemovedSignInAgainAction));
      await tester.pumpAndSettle();
      verify(
        () => defaultAuth.reportRemovalSignedOutAll(
          'uid-1',
          probed: any(named: 'probed'),
        ),
      ).called(1);
    });

    // Fix round 2, F2: a true answer before a REAUTH_REQUIRED is kept by the
    // second ask of the same action, and never read as alive without a
    // probe.
    testWidgets('a true answer, then REAUTH_REQUIRED, then the second ask '
        'cancelled: signed out (no probe ran), never the alive snackbar', (
      tester,
    ) async {
      probeAnswer = () async => SignInProbe.alive;
      port.park(['ref-older', 'ref-newer']);
      port.nextRemoval = const DeviceRemoval(otherSessionsEnded: true);
      port.failRemovalOf(
        'ref-newer',
        const ReauthRequiredException('Please sign in again.'),
      );
      await pump(tester, deviceSignOut: true, user: _googleUser);
      await tester.tap(confirmAction());
      await tester.pumpAndSettle();
      // The first "Confirm it's you".
      await tester.tap(find.text(kConfirmItsYouAction));
      await tester.pumpAndSettle();
      // REAUTH_REQUIRED: asked again; declined.
      expect(find.text(kConfirmItsYouAgainBody), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(port.removedDevices, ['ref-older', 'ref-newer']);
      verifyNever(() => defaultAuth.checkOwnRemoval(any()));
      expect(find.text(kDeviceRemovedSessionsEnded), findsNothing);
      verify(() => defaultAuth.reportRemovalSignedOutAll('uid-1', probed: null))
          .called(1);
    });

    testWidgets('parked run, probe alive: the "other devices" snackbar and '
        'no sign-out', (tester) async {
      probeAnswer = () async => SignInProbe.alive;
      port.park(['ref-older']);
      port.nextRemoval = const DeviceRemoval(otherSessionsEnded: true);
      await pump(tester, deviceSignOut: true);
      await tester.tap(confirmAction());
      await tester.pumpAndSettle();
      expect(find.text(kDeviceRemovedSessionsEnded), findsOneWidget);
      expect(find.text(kDeviceRemovedSignInAgainAction), findsNothing);
      verifyNever(
        () => defaultAuth.reportRemovalSignedOutAll(
          any(),
          probed: any(named: 'probed'),
        ),
      );
    });

    testWidgets('a run that fails after a removal ended the sessions says '
        'the failure and still signs out', (tester) async {
      port.park(['ref-older', 'ref-newer']);
      port.nextRemoval = const DeviceRemoval(otherSessionsEnded: true);
      port.failRemovalOf('ref-newer', const NetworkException('offline'));
      await pump(tester, deviceSignOut: true);
      await tester.tap(confirmAction());
      await tester.pumpAndSettle();
      expect(find.text(kDeviceRemoveFailedText), findsOneWidget);
      expect(find.text(kDeviceRemovedSignInAgainAction), findsNothing);
      verify(
        () => defaultAuth.reportRemovalSignedOutAll(
          'uid-1',
          probed: any(named: 'probed'),
        ),
      ).called(1);
    });

    testWidgets('several removals finished in one run get the plain line, '
        'never a per-device claim', (tester) async {
      port.park(['ref-older', 'ref-newer']);
      port.nextRemoval = const DeviceRemoval(otherSessionsEnded: false);
      await pump(tester, deviceSignOut: true);
      await tester.tap(confirmAction());
      await tester.pumpAndSettle();
      expect(port.removedDevices, ['ref-older', 'ref-newer']);
      expect(find.text(kDeviceRemovedText), findsOneWidget);
      expect(find.text(kDeviceRemovedSessionsKept), findsNothing);
      expect(find.text(kDeviceRemovedSessionsEnded), findsNothing);
      expect(find.text(kDeviceRemovedThisDeviceToo), findsNothing);
    });

    testWidgets('Don\'t remove asks first, says the device stays, and only '
        'then drops it, with no removal call', (tester) async {
      port.park(['ref-older']);
      await pump(tester);
      await tester.tap(dropAction());
      await tester.pumpAndSettle();
      expect(find.text(parkedRemovalDropTitle(1)), findsOneWidget);
      expect(find.text(parkedRemovalDropMessage(1)), findsOneWidget);
      expect(
        tester
            .widget<AppConfirmDialog>(find.byType(AppConfirmDialog))
            .destructive,
        isTrue,
      );
      expect(port.droppedRemovals, isEmpty);

      await tester.tap(_inDialog(kParkedRemovalDropAction));
      await tester.pumpAndSettle();
      expect(port.droppedRemovals, ['ref-older']);
      expect(port.calls, isNot(contains('removeDevice')));
      expect(confirmAction(), findsNothing);
    });

    testWidgets('cancelling Don\'t remove drops nothing', (tester) async {
      port.park(['ref-older']);
      await pump(tester);
      await tester.tap(dropAction());
      await tester.pumpAndSettle();
      await tester.tap(_inDialog('Cancel'));
      await tester.pumpAndSettle();
      expect(port.droppedRemovals, isEmpty);
      expect(confirmAction(), findsOneWidget);
    });

    testWidgets('access hidden: no banner and no port call', (tester) async {
      device.vaultKnown = false;
      port.park(['ref-older']);
      await pump(tester, flagOn: false);
      expect(confirmAction(), findsNothing);
      expect(port.calls, isEmpty);
    });

    testWidgets('reflows at a large text scale on a phone', (tester) async {
      port.park(['ref-older']);
      await pump(tester, textScale: 2, width: 360);
      expect(tester.takeException(), isNull);
      expect(confirmAction(), findsOneWidget);
    });
  });

  group('removal in flight', () {
    testWidgets(
      'while a removal is in flight every Remove is disabled and the row shows its spinner',
      (tester) async {
        await pump(tester);
        port.holdRemoveDevice = Completer<void>();
        await confirmRemoveFirst(tester);
        expect(port.removedDevices, ['ref-older']);
        expect(_removeButtons(), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        port.holdRemoveDevice!.complete();
        await tester.pumpAndSettle();
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text(kDeviceRemovedText), findsOneWidget);
      },
    );

    testWidgets(
      'the spinner is a disabled node under the row label, not a live announcement',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pump(tester);
        port.holdRemoveDevice = Completer<void>();
        await confirmRemoveFirst(tester);
        final label = deviceRemoveLabel(_date(_older.addedAt!));
        final node = find.bySemanticsLabel(label);
        expect(node, findsOneWidget);
        expect(
          tester.getSemantics(node),
          isSemantics(
            label: label,
            isButton: true,
            hasEnabledState: true,
            isEnabled: false,
          ),
        );
        expect(
          tester.getSemantics(node),
          isNot(isSemantics(isLiveRegion: true)),
        );
        port.holdRemoveDevice!.complete();
        await tester.pumpAndSettle();
        handle.dispose();
      },
    );

    testWidgets(
      'a second confirm during a removal calls nothing and shows no failure',
      (tester) async {
        await pump(tester);
        // Open the dialog on a row, then a removal starts elsewhere.
        await tester.tap(_removeButtons().last);
        await tester.pumpAndSettle();
        final cubit = BlocProvider.of<EncryptionDevicesCubit>(
          tester.element(find.text(kDevicesHeader)),
        );
        port.holdRemoveDevice = Completer<void>();
        unawaited(cubit.remove('ref-older', confirmItsYou: () async => true));
        await tester.pump();
        final callsBefore = port.calls.length;
        await tester.tap(_inDialog(kDeviceRemoveAction));
        await tester.pump();
        await tester.pump();
        expect(port.calls, hasLength(callsBefore));
        expect(port.removedDevices, ['ref-older']);
        expect(find.text(kDeviceRemoveFailedText), findsNothing);
        expect(find.text(kDeviceRemovedText), findsNothing);
        port.holdRemoveDevice!.complete();
        await tester.pumpAndSettle();
      },
    );

    testWidgets('a removal off the device limit never calls retryDeviceSetup', (
      tester,
    ) async {
      await pump(tester);
      await confirmRemoveFirst(tester);
      await tester.pumpAndSettle();
      expect(port.removedDevices, ['ref-older']);
      expect(port.retryDeviceSetupCalls, 0);
    });

    testWidgets('at the device limit the list is reloaded after the retry', (
      tester,
    ) async {
      device.deviceKeys.value = DeviceKeysStatus.deviceLimitReached;
      await pump(tester);
      port.calls.clear();
      await confirmRemoveFirst(tester);
      await tester.pumpAndSettle();
      // The re-sign-in first (fix round ruling 1), then remove, retry, reload.
      expect(port.calls, [
        'reauthenticate',
        'removeDevice',
        'retryDeviceSetup',
        'ownDevices',
      ]);
    });
  });

  group('loading and summary', () {
    testWidgets('the loading placeholder shows while the list is read', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      port.holdOwnDevices = Completer<void>();
      await pump(tester, settle: false);
      expect(find.byType(SettingsGroupPlaceholder), findsOneWidget);
      expect(find.bySemanticsLabel(kDevicesLoading), findsOneWidget);
      expect(find.byType(OwnDeviceRow), findsNothing);
      port.holdOwnDevices!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(SettingsGroupPlaceholder), findsNothing);
      expect(find.text(kDevicesHeader), findsOneWidget);
      handle.dispose();
    });
  });

  for (final width in const [900.0, 390.0]) {
    testWidgets(
      'text scale 2.0 lays out without overflow at ${width.toInt()} dp',
      (tester) async {
        await pump(tester, textScale: 2, width: width);
        final error = tester.takeException();
        expect(error, isNull, reason: error?.toString());
      },
    );
  }

  group('if this device is lost', () {
    testWidgets('the backup: with the flag, On or Off, and when the last one '
        'was', (tester) async {
      final backup = _FakeBackup();
      await pump(tester, backup: backup, backupOn: false);
      expect(find.text(kBackupTitle), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await pump(tester, backup: backup);
      expect(find.text(deviceLostHeader('tablet')), findsOneWidget);
      expect(find.text('Off'), findsOneWidget);
      // Turned on behind the row's back: said once its sheet is closed.
      final at = _now.subtract(const Duration(days: 1));
      backup.mine = BackupState(code: 'X', madeAt: at);
      await tester.tap(find.text(kBackupTitle));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('On'), findsOneWidget);
      expect(find.text(lastBackupText(at, _now)), findsOneWidget);
    });

    testWidgets('a backup that cannot be read says neither On nor Off', (
      tester,
    ) async {
      await pump(tester, backup: _FakeBackup()..broken = true);
      expect(find.text(kBackupTitle), findsOneWidget);
      expect(find.text('Off'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the copy: one row for each other device, named when there '
        'are several; not for one that is held, and only with the flag', (
      tester,
    ) async {
      final history = _FakeHistory();
      await pump(tester, history: history, historyOn: false);
      expect(find.text(kCopyMessagesTitle), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await pump(tester, history: history);
      expect(find.text(kCopyMessagesTitle), findsNWidgets(2));
      expect(
        find.text(deviceAddedTitle(_date(_older.addedAt!))),
        findsNWidgets(2),
      );
      port.setOwnDevices(
        OwnDeviceList(
          devices: [
            _mine,
            _older,
            OwnDevice(
              ref: 'held',
              thisDevice: false,
              addedAt: _now,
              heldUntil: _now.add(const Duration(hours: 20)),
            ),
          ],
        ),
      );
      await tester.pumpWidget(const SizedBox());
      await pump(tester, history: history);
      expect(find.text(kCopyMessagesTitle), findsOneWidget);
      expect(
        find.text(deviceAddedTitle(_date(_older.addedAt!))),
        findsOneWidget,
      );
      await tester.tap(find.text(kCopyMessagesTitle));
      await tester.pumpAndSettle();
      expect(history.asked, [_older.ref]);
    });

    testWidgets('neither: no such group', (tester) async {
      await pump(tester);
      expect(find.text(deviceLostHeader('tablet')), findsNothing);
    });
  });

  for (final (row, path) in [
    (kClaimAboutTitle, AppRouter.encryptionAboutPath),
    (kResetTitle, AppRouter.resetEncryptionPath),
  ]) {
    testWidgets('"$row" opens its page', (tester) async {
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) =>
                EncryptionSettingsScreen(now: () => _now),
          ),
          GoRoute(
            path: path,
            builder: (context, state) => const Scaffold(body: Text('there')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await pump(tester, router: router);
      await tester.tap(find.text(row));
      await tester.pumpAndSettle();
      expect(find.text('there'), findsOneWidget);
    });
  }
}

extension on OwnDevice {
  OwnDevice copyForTest({bool? inDirectory}) => OwnDevice(
    ref: ref,
    thisDevice: thisDevice,
    addedAt: addedAt,
    lastSeenAt: lastSeenAt,
    inactive: inactive,
    inDirectory: inDirectory ?? this.inDirectory,
    inConversations: inConversations,
  );
}

class _FakeBackup implements MessageBackup {
  BackupState? mine;
  bool broken = false;

  @override
  Future<BackupState?> state() async =>
      broken ? throw StateError('closed') : mine;

  @override
  Future<List<Backup>> stored() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

class _FakeHistory implements MessageHistory {
  final asked = <String>[];

  @override
  Future<HistoryPeer> peer(String deviceId) async {
    asked.add(deviceId);
    throw const HistoryException(HistoryFailure.otherDevice);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}
