import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/profile_tablet_rig.dart';

/// T8e: the Profile's tabs stand in the readable column (680); the hairline
/// under them spans the pane.
void main() {
  Future<void> done(WidgetTester tester) => tester.pumpWidget(const SizedBox());

  for (final width in [600.0, 834.0, 839.0, 1024.0, 1199.0]) {
    testWidgets('${width.toInt()} dp: the tabs in the column', (tester) async {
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
      expectNoOverflow(tester);
      await done(tester);
    });
  }
}
