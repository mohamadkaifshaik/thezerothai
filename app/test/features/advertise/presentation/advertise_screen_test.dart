import 'package:dzeroth/features/advertise/presentation/advertise_screen.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../../../support/helpers/geometry.dart';
import '../../../support/rigs/theme_harness.dart';

class _FakeLauncher extends UrlLauncherPlatform {
  _FakeLauncher({this.succeeds = true});

  final bool succeeds;
  final launched = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => succeeds;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return succeeds;
  }
}

const _address = 'comingsoon@dzeroth.com';
const _mailto = 'mailto:$_address?subject=Advertising%20enquiry';

/// The Advertise page. The contact affordance exists only while
/// [kAdvertisingContactEmail] is set (it ships `null`, plan F4).
void main() {
  void useAddress(String? address) {
    final before = kAdvertisingContactEmail;
    kAdvertisingContactEmail = address;
    addTearDown(() => kAdvertisingContactEmail = before);
  }

  Future<_FakeLauncher> pump(
    WidgetTester tester, {
    bool launchSucceeds = true,
    Brightness brightness = Brightness.light,
    Size size = const Size(400, 800),
    double textScale = 1.0,
  }) async {
    final launcher = _FakeLauncher(succeeds: launchSucceeds);
    final before = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = before);
    await pumpThemed(
      tester,
      const AdvertiseScreen(),
      brightness: brightness,
      size: size,
      textScale: textScale,
    );
    return launcher;
  }

  test('ships with the contact address off', () {
    expect(kAdvertisingContactEmail, isNull);
  });

  group('matrix', () {
    for (final address in <String?>[null, _address]) {
      forEachThemeAndWidth(
        'copy shown, no overflow (address ${address ?? 'null'})',
        (tester, env) async {
          useAddress(address);
          await pump(
            tester,
            brightness: env.brightness,
            size: env.size,
            textScale: env.textScale,
          );
          expectNoOverflow(tester);
          expect(find.text('COMING SOON'), findsOneWidget);
          expect(find.textContaining('coming'), findsOneWidget);
          expect(
            find.text(
              "Reach people nearby with plans they'll actually want to join.",
            ),
            findsOneWidget,
          );
          expect(find.byIcon(Icons.campaign_outlined), findsOneWidget);
          expect(
            find.text('Email us'),
            address == null ? findsNothing : findsOneWidget,
          );
          expect(
            find.text('Not available yet'),
            address == null ? findsOneWidget : findsNothing,
          );
        },
        textScales: kMatrixTextScalesLarge,
      );
    }
  });

  testWidgets('null address: the only button is off, no contact line', (
    tester,
  ) async {
    useAddress(null);
    final launcher = await pump(tester);
    expect(find.byType(IconButton), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
    expect(find.text('Want to talk about advertising?'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    final button = tester.widget<AppPillButton>(find.byType(AppPillButton));
    expect(button.onPressed, isNull);
    await tester.tap(find.text('Not available yet'));
    await tester.pumpAndSettle();
    expect(launcher.launched, isEmpty);
  });

  testWidgets(
    'address set: one large Email us button opens exactly the mailto',
    (tester) async {
      useAddress(_address);
      final launcher = await pump(tester);
      expect(find.text('Want to talk about advertising?'), findsOneWidget);
      expect(find.byType(AppPillButton), findsOneWidget);
      expectMinTarget(tester, find.byType(AppPillButton));
      expect(find.byType(TextField), findsNothing);

      await tester.tap(find.text('Email us'));
      await tester.pumpAndSettle();
      expect(launcher.launched, [_mailto]);
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets(
    'a failing launcher: snackbar and the address as selectable text',
    (tester) async {
      useAddress(_address);
      final launcher = await pump(tester, launchSucceeds: false);
      await tester.tap(find.text('Email us'));
      await tester.pumpAndSettle();
      expect(launcher.launched, [_mailto]);
      expect(find.text("Couldn't open your email app"), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.widgetWithText(SelectableText, _address),
        ),
        findsOneWidget,
      );
    },
  );
}
