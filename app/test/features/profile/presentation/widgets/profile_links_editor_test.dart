import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_links_editor.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _instagram = identity.SocialPlatform.SOCIAL_PLATFORM_INSTAGRAM;

void main() {
  String? sentWebsite;
  List<identity.SocialLink>? sentLinks;

  setUp(() {
    sentWebsite = null;
    sentLinks = null;
  });

  Future<void> open(
    WidgetTester tester, {
    String website = '',
    List<identity.SocialLink> links = const [],
    String? error,
    bool enabled = true,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProfileLinksEditor(
              website: website,
              socialLinks: links,
              enabled: enabled,
              websiteError: error,
              onChanged: ({required website, required socialLinks}) {
                sentWebsite = website;
                sentLinks = socialLinks;
              },
            ),
          ),
        ),
      ),
    );
  }

  Finder field(String label) => find.byKey(ValueKey('field-$label'));
  final add = find.byKey(const ValueKey('edit-links-add'));

  Future<void> addKind(WidgetTester tester, String kind) async {
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppFilterPill, kind));
    await tester.pumpAndSettle();
  }

  testWidgets('none yet: only the row that adds one', (tester) async {
    await open(tester);
    expect(find.text('Add a website or social profile'), findsOneWidget);
    expect(find.byType(SettingsRow), findsOneWidget);
  });

  testWidgets('a pasted address becomes the handle and the whole link', (
    tester,
  ) async {
    await open(tester, website: 'https://dzeroth.com');
    await addKind(tester, 'Instagram');
    expect(
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<TextField>()
          ?.key,
      const ValueKey('field-Instagram'),
    );
    await tester.enterText(
      field('Instagram'),
      'https://www.instagram.com/kaif/?hl=en',
    );
    await tester.pump();

    expect(
      tester.widget<TextField>(field('Instagram')).controller!.text,
      'kaif',
    );
    // The other links go along unchanged.
    expect(sentWebsite, 'https://dzeroth.com');
    expect(sentLinks!.single.platform, _instagram);
    expect(sentLinks!.single.url, 'https://instagram.com/kaif');
  });

  testWidgets('a link opens where it stands, and the cross takes it off', (
    tester,
  ) async {
    await open(
      tester,
      links: [
        identity.SocialLink(
          platform: _instagram,
          url: 'https://instagram.com/kaif',
        ),
      ],
    );
    expect(field('Instagram'), findsNothing);
    await tester.tap(find.text('instagram.com/kaif'));
    await tester.pumpAndSettle();
    expect(field('Instagram'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove Instagram'));
    await tester.pumpAndSettle();
    expect(field('Instagram'), findsNothing);
    expect(sentLinks, isEmpty);
  });

  testWidgets('only what is not there yet can be added', (tester) async {
    await open(tester, website: 'https://dzeroth.com');
    expect(find.text('Add a social profile'), findsOneWidget);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppFilterPill, 'Website'), findsNothing);
    expect(find.byType(AppFilterPill), findsNWidgets(5));
  });

  testWidgets('a website with a mistake keeps its field open and says so', (
    tester,
  ) async {
    await open(tester, website: 'example', error: 'Not an address.');
    expect(field('Website'), findsOneWidget);
    expect(find.text('Not an address.'), findsOneWidget);
  });

  testWidgets('nothing moves while the form is saving', (tester) async {
    await open(tester, website: 'https://dzeroth.com', enabled: false);
    await tester.tap(find.byTooltip('Remove Website'));
    await tester.tap(find.text('dzeroth.com'));
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(field('Website'), findsNothing);
    expect(find.byType(AppFilterPill), findsNothing);
    expect(sentWebsite, isNull);
  });

  testWidgets('320 dp at twice the text: nothing overflows, 48 dp targets', (
    tester,
  ) async {
    await open(
      tester,
      website: 'https://a-long-name.example.com/about/me',
      textScale: 2,
    );
    await addKind(tester, 'LinkedIn');
    expect(tester.takeException(), isNull);
    for (final kind in ['Website', 'LinkedIn']) {
      expect(
        tester
            .getSize(
              find.ancestor(
                of: find.byTooltip('Remove $kind'),
                matching: find.byType(IconButton),
              ),
            )
            .shortestSide,
        greaterThanOrEqualTo(48),
      );
    }
  });
}
