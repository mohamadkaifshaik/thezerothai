import 'package:dzeroth/core/router/app_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dzeroth/shared/widgets/primitives/overlays/app_dialog.dart';

import '../../../../support/rigs/lists_tablet_rig.dart';
import '../../../../support/rigs/tablet_modal_harness.dart' show openDialogRect;

// Menus and dialogs on the tablet layout: the List's
// overflow menu stays anchored, and the Remove confirm and the List editor
// are dialogs on the content area.

final _listPath = AppRouter.listPath(kRigListId);

/// Opens the List as the app does: a row of Lists pushes it.
Future<void> _openList(
  WidgetTester tester,
  ListsTabletRig rig, {
  double width = 1024,
}) => rig.pump(
  tester,
  location: AppRouter.listsPath,
  push: [_listPath],
  width: width,
);

void main() {
  group('section 4.2: menus and dialogs', () {
    for (final w in <double>[834, 1024]) {
      testWidgets('at $w "More options" on a list stays an anchored menu', (
        tester,
      ) async {
        final rig = ListsTabletRig();
        await _openList(tester, rig, width: w);
        final button = inListsPage(find.byTooltip('More options'));
        await tester.tap(button);
        await tester.pumpAndSettle();
        final item = find.text('Report list');
        expect(item, findsOneWidget);
        expect(find.byType(Dialog), findsNothing);
        expect(find.byType(BottomSheet), findsNothing);
        final itemRect = tester.getRect(item);
        expect(
          (itemRect.center - tester.getCenter(button)).distance,
          lessThan(300),
        );
        expect(
          itemRect.right,
          lessThanOrEqualTo(tester.getRect(findListsPage()).right),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(item, findsNothing);
      });
    }

    for (final w in <double>[700, 1024]) {
      testWidgets('at $w the list editor is a dialog in the middle, '
          'and its Delete confirm a D 280-400; Escape cancels', (tester) async {
        final rig = ListsTabletRig();
        await rig.pump(tester, width: w);
        await tester.tap(find.byTooltip('Options for Books'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit list'));
        await tester.pumpAndSettle();
        expect(find.text('Edit list'), findsOneWidget);
        final editor = openDialogRect(tester);
        expect(editor.width, lessThanOrEqualTo(480));
        expect(editor.width, lessThanOrEqualTo(w - 48));
        expect(editor.center.dx, closeTo(w / 2, 0.5));

        await tester.ensureVisible(find.text('Delete list'));
        await tester.tap(find.text('Delete list'));
        await tester.pumpAndSettle();
        expect(find.text('Delete this list?'), findsOneWidget);
        final confirm = tester.getRect(
          find
              .descendant(
                of: find.byType(AppDialog),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(confirm.width, inInclusiveRange(280, 400));
        expect(confirm.center.dx, closeTo(w / 2, 0.5));
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text('Delete this list?'), findsNothing);
        expect(find.text('Edit list'), findsOneWidget);
      });
    }
  });
}
