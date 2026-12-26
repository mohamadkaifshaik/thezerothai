import 'package:dzeroth/core/theme/app_theme.dart';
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

      expect(find.bySemanticsLabel('X · x.com'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Instagram · instagram.com'),
        findsOneWidget,
      );
      // Legacy bio fallback must NOT appear when socialLinks is populated.
      expect(find.bySemanticsLabel('YouTube · youtube.com'), findsNothing);

      await tester.tap(find.bySemanticsLabel('X · x.com'));
      expect(opened, [Uri.parse('https://x.com/kaif')]);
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
}
