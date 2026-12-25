import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/overlays/app_sheet.dart';
import 'package:dzeroth/shared/widgets/primitives/overlays/sheet_option_row.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// One sheet design across the app: inside the photo and video viewers
/// (`appViewerTheme`) every sheet is X's near-black whatever the app theme;
/// elsewhere it is the app theme's sheet. Both use the same handle and rows.
void main() {
  Future<void> open(
    WidgetTester tester, {
    required ThemeData app,
    bool viewer = false,
    bool material = false,
  }) async {
    // A phone: from 600 dp up a sheet is a dialog.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: app,
        home: Builder(
          builder: (context) {
            Widget button = Builder(
              builder: (inner) => TextButton(
                onPressed: () => showAppSheet<void>(
                  context: inner,
                  material: material
                      ? const MaterialSheetOptions(showDragHandle: true)
                      : null,
                  builder: (_) => SheetOptionRow(
                    icon: DzIcons.link,
                    label: 'Copy link',
                    onTap: () {},
                  ),
                ),
                child: const Text('open'),
              ),
            );
            if (viewer) button = Theme(data: appViewerTheme, child: button);
            return Scaffold(body: Center(child: button));
          },
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Color sheetColor(WidgetTester tester) {
    final sheet = find.byType(BottomSheet);
    final material = tester.widget<Material>(
      find.descendant(of: sheet, matching: find.byType(Material)).first,
    );
    return material.color!;
  }

  Color labelColor(WidgetTester tester) =>
      tester.widget<Text>(find.text('Copy link')).style!.color!;

  for (final material in [false, true]) {
    final how = material ? 'material options' : 'default';
    for (final app in [appLightTheme, appDarkTheme]) {
      final name = app.brightness.name;
      testWidgets('in a viewer the sheet is black with white rows '
          '($name app, $how)', (tester) async {
        await open(tester, app: app, viewer: true, material: material);
        expect(sheetColor(tester), AppPhotoPanel.menu);
        expect(labelColor(tester), appDarkTheme.colorScheme.onSurface);
      });

      testWidgets('outside a viewer it follows the app theme ($name, $how)', (
        tester,
      ) async {
        await open(tester, app: app, material: material);
        expect(sheetColor(tester), app.bottomSheetTheme.backgroundColor);
        expect(sheetColor(tester), isNot(AppPhotoPanel.menu));
        expect(labelColor(tester), app.colorScheme.onSurface);
      });
    }
  }

  test('one handle and one row height for every sheet', () {
    for (final t in [appLightTheme, appDarkTheme, appViewerTheme]) {
      expect(t.bottomSheetTheme.dragHandleSize, AppSheetHandle.pill);
    }
    expect(AppPhotoPanel.sheetRowHeight, 56);
  });
}
