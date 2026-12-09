import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/profile_tablet_rig.dart';

/// T8e: the Profile's tab bar in the readable column (tablet plan sections
/// 2.2, 3 and 6.3). The tabs sit in the 680 column (`readableInset`). The
/// bar is the Notifications-style (Dz) bar: its hairline is its own bottom
/// border, under the column, with no bleed across the rest of the pane.
void main() {
  Future<void> done(WidgetTester tester) => tester.pumpWidget(const SizedBox());

  /// The bar's hairline: the bottom border of its row.
  Finder hairline() => find.descendant(
    of: inProfilePage(find.byType(AppTabBar)),
    matching: find.byWidgetPredicate((w) {
      final decoration = w is DecoratedBox ? w.decoration : null;
      final border = decoration is BoxDecoration ? decoration.border : null;
      return border is Border && border.bottom.style != BorderStyle.none;
    }),
  );

  void expectHairlineUnderBar(WidgetTester tester) {
    final bar = tester.getRect(inProfilePage(find.byType(AppTabBar)));
    final line = tester.getRect(hairline().first);
    expect(line.left, moreOrLessEquals(bar.left));
    expect(line.right, moreOrLessEquals(bar.right));
    expect(line.bottom, moreOrLessEquals(bar.bottom));
    // No bleed painter: the Dz bar's hairline stays under the column.
    expect(inProfilePage(find.byKey(AppTabBar.hairlineKey)), findsNothing);
  }

  for (final width in [600.0, 834.0, 839.0, 1024.0, 1199.0]) {
    testWidgets('${width.toInt()} dp: the tabs in the column, their hairline '
        'under them', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: width);
      final primary = tester.getRect(
        find.byKey(const ValueKey('tablet-primary')),
      );
      final column = primary.width < AppSize.readableMax
          ? primary.width
          : AppSize.readableMax;
      final bar = tester.getRect(inProfilePage(find.byType(AppTabBar)));
      expect(bar.width, moreOrLessEquals(column));
      expect(bar.center.dx, moreOrLessEquals(primary.center.dx));
      expectHairlineUnderBar(tester);
      expectNoOverflow(tester);
      await done(tester);
    });
  }

  for (final width in [360.0, 1440.0]) {
    testWidgets('${width.toInt()} dp: no bleed (today\'s tab bar)', (
      tester,
    ) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: width);
      expectHairlineUnderBar(tester);
      await done(tester);
    });
  }
}
