import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/feature_flags/device_sign_out_feature_flag.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/vault/vault_status.dart';
import 'package:dzeroth/features/messages/domain/e2ee/device/encryption_device.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_copy.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_status.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/settings/presentation/encryption_about_screen.dart';
import 'package:dzeroth/features/settings/presentation/encryption_settings_screen.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

/// Plan 6 Task 4.A: Settings > Encrypted messages > About and the "About
/// encrypted messages" page.
void main() {
  const live = {kFeatureClaimLive, kFeatureE2eeRequired};

  late FakeEncryptionDevice device;
  late FakeEncryptedMessaging port;

  setUpAll(() => registerFallbackValue(OnboardingState()));
  setUp(() {
    device = FakeEncryptionDevice();
    port = FakeEncryptedMessaging();
  });

  Future<GoRouter> pump(
    WidgetTester tester, {
    Set<String> features = live,
    String initial = AppRouter.encryptionAboutPath,
    bool web = false,
    String? platform,
    double width = 400,
    double height = 4000,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, height);
    addTearDown(tester.view.reset);
    final onboarding = _MockOnboardingBloc();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: {kFeatureE2eeDm, ...features},
      ),
    );
    // The signed-in user's own, known flag set (the claim's precondition).
    when(() => onboarding.currentUid).thenReturn('uid-1');
    when(() => onboarding.uidOf(any())).thenReturn('uid-1');
    final router = GoRouter(
      initialLocation: initial,
      routes: [
        GoRoute(
          path: AppRouter.encryptionSettingsPath,
          builder: (context, state) => const EncryptionSettingsScreen(),
        ),
        GoRoute(
          path: AppRouter.encryptionAboutPath,
          builder: (context, state) =>
              EncryptionAboutScreen(web: web, platform: platform),
        ),
      ],
    );
    addTearDown(router.dispose);
    final status = EncryptionStatusCubit(
      device: device,
      messaging: port,
      flagOn: () => true,
    );
    addTearDown(status.close);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<OnboardingBloc>.value(value: onboarding),
          BlocProvider<EncryptionStatusCubit>.value(value: status),
        ],
        child: MultiRepositoryProvider(
          providers: [
            RepositoryProvider<EncryptionDevice>.value(value: device),
            RepositoryProvider<EncryptedMessaging?>.value(value: port),
          ],
          child: MaterialApp.router(
            theme: buildAppTheme(brightness: brightness),
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  Finder rich(String text) => find.textContaining(text, findRichText: true);

  group('the card of Settings > Encrypted messages', () {
    Future<GoRouter> open(
      WidgetTester tester, {
      Set<String> features = live,
    }) async {
      port.setOwnDevices(
        const OwnDeviceList(
          devices: [
            OwnDevice(ref: 'a', thisDevice: true),
            OwnDevice(ref: 'b', thisDevice: false),
          ],
        ),
      );
      return pump(
        tester,
        features: features,
        initial: AppRouter.encryptionSettingsPath,
      );
    }

    testWidgets('claim live: who can read the messages, and About is there', (
      tester,
    ) async {
      final router = await open(tester);
      expect(find.text(kEncryptionLockedTitle), findsOneWidget);
      expect(find.text(encryptionLockedBody(2)), findsOneWidget);
      await tester.tap(find.text(kClaimAboutTitle));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRouter.encryptionAboutPath);
      expect(find.text(kClaimAboutLead), findsOneWidget);
    });

    testWidgets('without claim_live it claims nothing', (tester) async {
      await open(tester, features: {kFeatureE2eeRequired});
      expect(find.text(kEncryptionLockedTitle), findsNothing);
      expect(find.textContaining('Not even'), findsNothing);
      expect(find.text(kEncryptionManageTitle), findsOneWidget);
    });

    testWidgets('a vault that does not open: no card of that kind', (
      tester,
    ) async {
      device.vaultStatus.value = VaultStatus.unavailable;
      await open(tester);
      expect(find.text(kEncryptionLockedTitle), findsNothing);
      expect(find.text(kEncryptionManageTitle), findsNothing);
      expect(find.text(kStatusUnavailableTitle), findsOneWidget);
    });
  });

  group('About encrypted messages', () {
    test('fix round 1 copy (security H1, L4): exact words and order', () {
      expect(kClaimCoversItems, ['The text of your direct messages.']);
      expect(kClaimNotCoveredItems[0].title, 'Who you message and when.');
      expect(kClaimNotCoveredItems[1], (
        title: 'Which post you share.',
        body:
            'When you share a post in a message, we check that it can be '
            'shared, so we can tell which post you shared.',
      ));
      final ios = kClaimNotCoveredItems.singleWhere(
        (i) => i.title.contains('iPhone'),
      );
      expect(ios, (
        title: 'The iPhone and iPad app.',
        body: "Encrypted messages aren't available there yet.",
      ));
    });

    testWidgets('claim live: the §4.2 page, in order', (tester) async {
      await pump(tester, features: {...live, kFeatureDeviceSignOut});
      expect(find.text(kClaimAboutTitle), findsOneWidget);
      expect(find.text(kClaimHeadline), findsOneWidget);
      expect(find.text(kClaimAboutLead), findsOneWidget);
      expect(find.text(kClaimCoversHeader), findsOneWidget);
      for (final item in kClaimCoversItems) {
        expect(find.text(item), findsOneWidget);
      }
      expect(find.text(kClaimNotCoveredHeader), findsOneWidget);
      final items = [
        ...kClaimNotCoveredItems,
        (title: kClaimLostDeviceItemTitle, body: ''),
        ...kClaimNotCoveredItemsAfter,
      ];
      var last = double.negativeInfinity;
      for (final item in items) {
        final f = rich(item.title);
        expect(f, findsOneWidget, reason: item.title);
        if (item.body.isNotEmpty) expect(rich(item.body), findsOneWidget);
        final top = tester.getRect(f).top;
        expect(top, greaterThan(last), reason: item.title);
        last = top;
      }
      // Not a web build: neither web line.
      expect(find.text(kEncryptionHelpWeb), findsNothing);
      expect(find.text(kWebStorageNote), findsNothing);
    });

    testWidgets('device_sign_out on: the lost or stolen paragraph', (
      tester,
    ) async {
      await pump(tester, features: {...live, kFeatureDeviceSignOut});
      expect(find.text(kClaimLostDeviceHeader), findsOneWidget);
      expect(find.text(kClaimLostDeviceBody), findsOneWidget);
      expect(rich(kClaimLostDeviceItemBody), findsOneWidget);
      expect(rich(kClaimLostDeviceItemBodyNoSignOut), findsNothing);
      expect(rich(kRemovalsNote), findsNothing);
    });

    testWidgets('device_sign_out off: the removals note in its place', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text(kClaimLostDeviceHeader), findsNothing);
      expect(find.text(kClaimLostDeviceBody), findsNothing);
      expect(rich(kClaimLostDeviceItemBody), findsNothing);
      // Untitled: the line is the §5.3 sentence and the removals note only.
      expect(
        find.text('$kClaimLostDeviceItemBodyNoSignOut $kRemovalsNote'),
        findsOneWidget,
      );
      expect(rich(kClaimLostDeviceItemTitle), findsNothing);
      // Code review B1: no stolen-device wording anywhere on the page.
      expect(
        find.textContaining(
          RegExp('stolen', caseSensitive: false),
          findRichText: true,
        ),
        findsNothing,
      );
      // The slot keeps its place: after "Your devices.", before "Checking".
      final slot = tester.getRect(rich(kClaimLostDeviceItemBodyNoSignOut)).top;
      expect(slot, greaterThan(tester.getRect(rich('Your devices.')).top));
      expect(
        slot,
        lessThan(tester.getRect(rich("Checking who you're talking to.")).top),
      );
    });

    testWidgets('web builds add the web help and storage lines', (
      tester,
    ) async {
      await pump(tester, web: true, platform: 'web');
      expect(find.text(kClaimHeadline), findsOneWidget);
      expect(find.text(kEncryptionHelpWeb), findsOneWidget);
      expect(find.text(kWebStorageNote), findsOneWidget);
    });

    testWidgets('claim not visible (iOS): only the existing help lines', (
      tester,
    ) async {
      await pump(tester, platform: 'ios');
      expect(find.text(kClaimHeadline), findsNothing);
      expect(find.text(kClaimAboutLead), findsNothing);
      expect(find.text(kClaimNotCoveredHeader), findsNothing);
      for (final line in encryptionHelpLines(web: false)) {
        expect(find.text(line), findsOneWidget);
      }
    });

    testWidgets('claim not visible (no claim_live): the same', (tester) async {
      await pump(
        tester,
        features: {kFeatureE2eeRequired, kFeatureDeviceSignOut},
      );
      expect(find.text(kClaimHeadline), findsNothing);
      expect(find.text(kClaimLostDeviceBody), findsNothing);
      expect(find.text(kEncryptionHelp1), findsOneWidget);
    });

    for (final (name, width) in const [
      ('phone', 390.0),
      ('tablet', 900.0),
      ('desktop', 1300.0),
    ]) {
      for (final brightness in Brightness.values) {
        testWidgets('$name ${brightness.name}: no overflow, readable column', (
          tester,
        ) async {
          await pump(
            tester,
            width: width,
            brightness: brightness,
            features: {...live, kFeatureDeviceSignOut},
          );
          expect(tester.takeException(), isNull);
          expect(find.text(kClaimHeadline), findsOneWidget);
          expect(
            tester.getRect(find.text(kClaimAboutLead)).width,
            lessThanOrEqualTo(width),
          );
        });
      }
    }

    testWidgets('text scale 2.0 scrolls instead of clipping', (tester) async {
      await pump(
        tester,
        height: 800,
        textScale: 2,
        features: {...live, kFeatureDeviceSignOut},
      );
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text(kClaimLostDeviceBody),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(kClaimLostDeviceBody), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
