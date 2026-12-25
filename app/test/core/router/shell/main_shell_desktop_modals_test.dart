import 'package:dzeroth/core/widgets/shell/app_nav_rail.dart';
import 'package:dzeroth/shared/widgets/primitives/overlays/app_dialog.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/layout/responsive_scaffold.dart';
import 'package:dzeroth/core/widgets/shell/shell_geometry.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rigs/shells_harness.dart';
import '../../../support/rigs/tablet_modal_harness.dart' show openDialogRect;

/// The real `MainShell` at >= 1200 dp: a dialog stands in the middle of the
/// window whatever panes are open, and a snack bar over the feed column, which
/// is where `desktopColumnFor` puts it (the side column on most pages, the
/// master pane on Settings).

const _tabletFlags = {...kShellFlags};

/// The shell's column as rendered: the first cap of a feed or of a wide page
/// under the scaffold.
Rect _renderedColumn(WidgetTester tester) => tester.getRect(
  find
      .descendant(
        of: find.byType(ResponsiveScaffold),
        matching: find.byWidgetPredicate(
          (w) =>
              w is ConstrainedBox &&
              (w.constraints.maxWidth == AppSize.contentMax ||
                  w.constraints.maxWidth == AppSize.widePage ||
                  w.constraints.maxWidth ==
                      AppSize.widePage - AppSize.settingsPaneDesktop),
        ),
      )
      .first,
);

/// A context inside the shell (its rail).
BuildContext _shell(WidgetTester tester) =>
    tester.element(find.byType(AppNavRail));

Future<void> _pump(
  WidgetTester tester, {
  required double width,
  String location = AppRouter.creatorStudioPath,
  Set<String> flags = _tabletFlags,
  TextDirection textDirection = TextDirection.ltr,
}) async {
  await pumpShellsApp(
    tester,
    flags: flags,
    location: location,
    size: Size(width, 900),
    textDirection: textDirection,
  );
}

void main() {
  for (final width in [1200.0, 1440.0, 1920.0]) {
    for (final (location, master, wide) in [
      (AppRouter.homePath, false, false),
      (AppRouter.creatorStudioPath, false, true),
      (AppRouter.settingsPath, true, false),
    ]) {
      testWidgets(
        '${width.toInt()} dp on $location: the formula is the '
        'rendered column; a snack bar centres on it, a dialog on the window',
        (tester) async {
          await _pump(tester, width: width, location: location);
          final column = _renderedColumn(tester);
          expect(
            column,
            ShellGeometry.desktopColumnFor(
              Size(width, 900),
              EdgeInsets.zero,
              master: master ? AppSize.settingsPaneDesktop : null,
              side: !master && !wide,
              wide: wide,
            ),
          );

          showAppDialog<bool>(
            context: _shell(tester),
            builder: (_) => AppConfirmDialog(
              title: 'Leave?',
              message: 'You can join again.',
              confirmLabel: 'Leave',
            ),
          );
          await tester.pumpAndSettle();
          final box = openDialogRect(tester);
          expect(box.center.dx, closeTo(width / 2, 0.5));
          expect(box.width, closeTo(AppSize.dialogMax, 0.5));
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();

          ScaffoldMessenger.of(_shell(tester))
              .showSnackBar(const SnackBar(content: Text('Copied')));
          await tester.pumpAndSettle();
          final snack = tester.getRect(
            find
                .descendant(
                  of: find.byType(SnackBar),
                  matching: find.byType(Material),
                )
                .first,
          );
          expect(snack.center.dx, closeTo(column.center.dx, 0.5));
        },
      );
    }
  }

  testWidgets('1440 dp, right to left: the column is left of the rail', (
    tester,
  ) async {
    await _pump(
      tester,
      width: 1440,
      location: AppRouter.homePath,
      textDirection: TextDirection.rtl,
    );
    final column = _renderedColumn(tester);
    expect(
      column,
      ShellGeometry.desktopColumnFor(
        const Size(1440, 900),
        EdgeInsets.zero,
        side: true,
        textDirection: TextDirection.rtl,
      ),
    );
  });
}
