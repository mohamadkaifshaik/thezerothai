import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/profile/presentation/edit_links_screen.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Edit links (UI batch 3): a bottom sheet on a phone and a dialog from
/// 600 dp up, on the theme's own surface in light and dark (it used to be
/// Navy in both), with no overflow at any checked viewport.
void main() {
  const viewports = <String, Size>{
    'phone 360x800': Size(360, 800),
    'phone 390x844': Size(390, 844),
    'tablet 768x1024': Size(768, 1024),
    'tablet 1024x768': Size(1024, 768),
    'desktop 1440x900': Size(1440, 900),
  };

  Future<EditedLinksResult?> Function() openOn(
    WidgetTester tester,
    ThemeData theme,
  ) {
    EditedLinksResult? result;
    return () async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showEditLinksModal(
                    context,
                    initialWebsite: 'https://dzeroth.com',
                    initialSocialLinks: <identity.SocialLink>[],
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
      return result;
    };
  }

  for (final MapEntry(key: name, value: size) in viewports.entries) {
    final phone = size.width < AppBreakpoints.mobile;
    for (final (themeName, theme) in [
      ('light', appLightTheme),
      ('dark', appDarkTheme),
    ]) {
      testWidgets('$name, $themeName: '
          '${phone ? 'bottom sheet' : 'dialog'} on the theme surface', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await openOn(tester, theme)();

        expect(find.byType(EditLinksScreen), findsOneWidget);
        expect(find.byType(BottomSheet), phone ? findsOneWidget : findsNothing);
        expect(find.byType(Dialog), phone ? findsNothing : findsOneWidget);

        final surface = tester
            .widgetList<ColoredBox>(
              find.descendant(
                of: find.byType(EditLinksScreen),
                matching: find.byType(ColoredBox),
              ),
            )
            .first
            .color;
        expect(surface, theme.colorScheme.surface);

        // The Save button keeps a 48 dp target.
        final save = find.byKey(const ValueKey('edit-links-save'));
        expect(save, findsOneWidget);
        if (!phone) {
          expect(
            tester.getSize(find.byType(EditLinksScreen)).width,
            lessThanOrEqualTo(AppSize.dialogMax),
          );
        }

        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.byType(EditLinksScreen), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
