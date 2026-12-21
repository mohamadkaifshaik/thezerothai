import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/profile/presentation/edit_links_screen.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_social_links_row.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('ProfileSocialLinksRow', () {
    testWidgets('renders website pill chip and structured socialLinks icons', (
      tester,
    ) async {
      final opened = <Uri>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: appDarkTheme,
          home: Scaffold(
            body: ProfileSocialLinksRow(
              websiteUri: Uri.parse('https://dzeroth.com'),
              websiteLabel: 'dzeroth.com',
              socialLinks: [
                identity.SocialLink(
                  platform: identity.SocialPlatform.SOCIAL_PLATFORM_X,
                  url: 'https://x.com/kaif',
                ),
                identity.SocialLink(
                  platform: identity.SocialPlatform.SOCIAL_PLATFORM_INSTAGRAM,
                  url: 'https://instagram.com/kaif',
                ),
              ],
              uris: [Uri.parse('https://youtube.com/@legacy')],
              onOpen: opened.add,
            ),
          ),
        ),
      );

      // Icon only: the host is not rendered as text.
      expect(find.text('dzeroth.com'), findsNothing);
      expect(find.bySemanticsLabel('Website · dzeroth.com'), findsOneWidget);
      expect(find.bySemanticsLabel('X · x.com'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Instagram · instagram.com'),
        findsOneWidget,
      );
      // Legacy bio fallback must NOT appear when socialLinks is populated.
      expect(find.bySemanticsLabel('YouTube · youtube.com'), findsNothing);

      await tester.tap(find.byIcon(Icons.link_rounded));
      expect(opened, [Uri.parse('https://dzeroth.com')]);
    });

    testWidgets('website chip has the same 48 x 48 tap area as the icons', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appLightTheme,
          home: Scaffold(
            body: ProfileSocialLinksRow(
              websiteUri: Uri.parse('https://dzeroth.com'),
              onOpen: (_) {},
            ),
          ),
        ),
      );

      final tapArea = tester.getSize(
        find
            .ancestor(
              of: find.byIcon(Icons.link_rounded),
              matching: find.byType(InkWell),
            )
            .first,
      );
      expect(tapArea.width, greaterThanOrEqualTo(AppSpacing.minTapTarget));
      expect(tapArea.height, greaterThanOrEqualTo(AppSpacing.minTapTarget));
    });

    testWidgets('falls back to legacy uris when socialLinks is empty', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appLightTheme,
          home: Scaffold(
            body: ProfileSocialLinksRow(
              uris: [Uri.parse('https://youtube.com/@legacy')],
            ),
          ),
        ),
      );

      expect(find.bySemanticsLabel('YouTube · youtube.com'), findsOneWidget);
    });
  });

  group('EditLinksScreen', () {
    testWidgets('sanitizes pasted URL and serializes canonical links on Save', (
      tester,
    ) async {
      EditedLinksResult? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: appDarkTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showEditLinksModal(
                    context,
                    initialWebsite: '',
                    initialSocialLinks: const [],
                    extrasEnabled: true,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('edit-links-website')),
        'dzeroth.com',
      );
      await tester.enterText(
        find.byKey(const ValueKey('edit-links-SOCIAL_PLATFORM_INSTAGRAM')),
        'https://www.instagram.com/kaif/?hl=en',
      );
      await tester.pump();

      final igField = tester.widget<TextField>(
        find.byKey(const ValueKey('edit-links-SOCIAL_PLATFORM_INSTAGRAM')),
      );
      expect(igField.controller!.text, 'kaif');

      await tester.tap(find.byKey(const ValueKey('edit-links-save')));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.website, 'https://dzeroth.com');
      expect(result!.socialLinks, hasLength(1));
      expect(
        result!.socialLinks.single.platform,
        identity.SocialPlatform.SOCIAL_PLATFORM_INSTAGRAM,
      );
      expect(result!.socialLinks.single.url, 'https://instagram.com/kaif');
    });
  });
}
