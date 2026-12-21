import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/states/app_tap_area.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_back_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The compact header Back (UI batch 1): drawn at 44 dp, tapped and announced
/// at 48 dp, on every viewport the app is checked at.
void main() {
  const viewports = <String, Size>{
    'phone 360x800': Size(360, 800),
    'phone 390x844': Size(390, 844),
    'tablet 768x1024': Size(768, 1024),
    'desktop 1440x900': Size(1440, 900),
  };

  for (final MapEntry(key: name, value: size) in viewports.entries) {
    for (final (themeName, theme) in [
      ('light', appLightTheme),
      ('dark', appDarkTheme),
    ]) {
      testWidgets('$name, $themeName: 44 dp drawn, 48 dp target', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final handle = tester.ensureSemantics();
        var taps = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                // The pages' header rows are taller than the button (52-60 dp).
                child: SizedBox(
                  height: 60,
                  child: Row(
                    children: [
                      AppBackButton(
                        onPressed: () => taps++,
                        icon: const Icon(Icons.arrow_back),
                      ),
                      const Expanded(child: Text('Header')),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        final button = tester.getRect(find.byType(IconButton));
        expect(button.size, const Size.square(AppSize.dzHeaderAction));
        expect(
          tester
              .renderObject<RenderAppTapArea>(find.byType(AppTapArea))
              .hitRect
              .size,
          const Size.square(AppSpacing.minTapTarget),
        );
        expect(
          tester.getSemantics(find.byTooltip('Back')).rect.size.shortestSide,
          greaterThanOrEqualTo(AppSpacing.minTapTarget),
        );

        // The ring above the drawn box, inside the taller header row, takes
        // the tap.
        await tester.tapAt(button.topCenter - const Offset(0, 1.5));
        await tester.tap(find.byType(IconButton));
        expect(taps, 2);
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    }
  }
}
