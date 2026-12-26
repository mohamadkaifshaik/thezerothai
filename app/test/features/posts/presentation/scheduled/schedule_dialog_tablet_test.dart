import 'package:dzeroth/features/posts/presentation/scheduled/schedule_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/rigs/tablet_modal_harness.dart';

/// The Schedule dialog's own date and time pickers (T8e; T2 and T7 deferred
/// them): by default the shared `showAppDatePicker` / `showAppTimePicker`
/// (T8d). On the tablet layout (600-1199 dp, both shell flags) they centre
/// where the Schedule dialog does: on the content area beside the rail when
/// it was opened from a shell page, on the window over a full-screen page.
/// The desktop layout (>= 1200 dp, D1) centres them on the shell's feed
/// column from a shell page. Phones and either flag off keep today's
/// `showDatePicker` / `showTimePicker` on the window.
void main() {
  final year = DateTime.now().year + 1;
  DateTime clock() => DateTime(year, 6, 15, 10, 7, 30);

  Widget trigger(BuildContext context) => TextButton(
    // The default pickers: no `pickDate` / `pickTime` seam.
    onPressed: () => showScheduleDialog(context, clock: clock),
    child: const Text('open'),
  );

  for (final (row, dialog) in [
    ('Date', DatePickerDialog),
    ('Time', TimePickerDialog),
  ]) {
    group('the $row row', () {
      for (final (width, inShell) in [
        (360.0, true),
        (1024.0, true),
        (1024.0, false),
        (1440.0, true),
        (1440.0, false),
      ]) {
        testWidgets('${width.toInt()}${inShell ? '' : ', full-screen page'}'
            ': in the middle of the window', (tester) async {
          await pumpTabletModalHost(
            tester,
            width: width,
            height: 1000,
            inShell: inShell,
            trigger: trigger,
          );
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
          await tester.tap(find.bySemanticsLabel(RegExp('^$row, ')));
          await tester.pumpAndSettle();
          expect(find.byType(dialog), findsOneWidget);
          expect(tester.takeException(), isNull);
          final picker = tester.getRect(
            find
                .descendant(
                  of: find.byType(dialog),
                  matching: find.byType(Material),
                )
                .first,
          );
          expect(picker.center.dx, closeTo(width / 2, 0.5));
          // OK applies the pick and returns to the Schedule dialog.
          await tester.tap(find.text('OK'));
          await tester.pumpAndSettle();
          expect(find.byType(dialog), findsNothing);
          expect(find.text('Schedule'), findsOneWidget);
        });
      }
    });
  }
}
