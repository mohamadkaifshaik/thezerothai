import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/lists/presentation/lists_screen.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_back_header.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/lists_tablet_rig.dart';

/// One header rule, in the shell's panes: the actions of Lists (an
/// `AppMainColumn` page in the primary pane) end the pane and take real taps
/// there; the header's divider marks the pane.
void main() {
  Future<void> done(WidgetTester tester) => tester.pumpWidget(const SizedBox());

  Finder headerOf(Type screen) => find.descendant(
    of: find.byType(screen),
    matching: find.byType(AppBackHeader),
  );

  Rect paneOf(WidgetTester tester, Type screen) => tester.getRect(
    find.descendant(of: headerOf(screen), matching: find.byType(Divider)),
  );

  Rect controlOf(WidgetTester tester, Type screen, String tooltip) =>
      tester.getRect(
        find.descendant(
          of: headerOf(screen),
          matching: find.byTooltip(tooltip),
        ),
      );

  for (final width in [600.0, 839.0, 840.0, 1024.0, 1199.0]) {
    for (final rtl in [false, true]) {
      final label = '${width.toInt()}${rtl ? ' RTL' : ''}';

      testWidgets('$label: Lists, Create at the pane edge and no Back (a rail '
          'destination)', (tester) async {
        final rig = ListsTabletRig();
        await rig.pump(
          tester,
          push: [AppRouter.listsPath],
          width: width,
          location: AppRouter.homePath,
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        );
        final pane = paneOf(tester, ListsScreen);
        final create = controlOf(tester, ListsScreen, 'Create a new list');
        expect(
          find.descendant(
            of: headerOf(ListsScreen),
            matching: find.byTooltip('Back'),
          ),
          findsNothing,
        );
        if (rtl) {
          expect(create.left, moreOrLessEquals(pane.left + AppSpacing.smd));
        } else {
          expect(create.right, moreOrLessEquals(pane.right - AppSpacing.smd));
        }
        expectNoOverflow(tester);
        await done(tester);
      });
    }
  }
}
