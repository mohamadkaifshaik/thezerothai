import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/inputs/app_pickers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/rigs/tablet_modal_harness.dart';
import '../../../../support/rigs/theme_harness.dart' show kBoundaryWidths;

/// The date and time pickers: the Material dialogs, on the root navigator and
/// in the middle of the window at every width.
void main() {
  Widget trigger(String kind, ValueSetter<Object?> onResult) => Builder(
    builder: (context) => TextButton(
      onPressed: () async {
        final now = DateTime.now();
        onResult(
          kind == 'date'
              ? await showAppDatePicker(
                  context: context,
                  initialDate: now,
                  firstDate: now,
                  lastDate: now.add(const Duration(days: 30)),
                  helpText: 'Date',
                )
              : await showAppTimePicker(
                  context: context,
                  initialTime: const TimeOfDay(hour: 9, minute: 30),
                  helpText: 'Time',
                ),
        );
      },
      child: Text('open $kind'),
    ),
  );

  Type dialogType(String kind) =>
      kind == 'date' ? DatePickerDialog : TimePickerDialog;

  for (final kind in ['date', 'time']) {
    group('$kind picker', () {
      for (final w in [...kBoundaryWidths, 1440.0]) {
        testWidgets('at ${w.toInt()}: in the middle of the window', (
          tester,
        ) async {
          await pumpTabletModalHost(
            tester,
            width: w,
            height: 1000,
            trigger: (_) => trigger(kind, (_) {}),
          );
          await tester.tap(find.text('open $kind'));
          await tester.pumpAndSettle();
          expect(find.byType(dialogType(kind)), findsOneWidget);
          expect(tester.takeException(), isNull);
          expect(openDialogRect(tester).center.dx, closeTo(w / 2, 0.5));
        });
      }

      // Phones in landscape are band B (rail density R3): the picker fits the
      // short window.
      for (final frame in const [Size(844, 390), Size(932, 430)]) {
        testWidgets('${frame.width.toInt()} x ${frame.height.toInt()}, '
            'tablet layout: no overflow, inside the window', (tester) async {
          await pumpTabletModalHost(
            tester,
            width: frame.width,
            height: frame.height,
            trigger: (_) => trigger(kind, (_) {}),
          );
          await tester.tap(find.text('open $kind'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final rect = openDialogRect(tester);
          expect(rect.top, greaterThanOrEqualTo(0));
          expect(rect.bottom, lessThanOrEqualTo(frame.height));
          expect(rect.center.dx, closeTo(frame.width / 2, 0.5));
        });
      }

      if (kind == 'time') {
        // UX review of T8d: in keyboard entry the time picker has no inset
        // of its own, so on a landscape phone with the keyboard up it must
        // still stop at the status bar.
        testWidgets('844 x 390, status bar 24, the dial: no overflow, below '
            'the status bar', (tester) async {
          await pumpTabletModalHost(
            tester,
            width: 844,
            height: 390,
            padding: const EdgeInsets.only(top: 24),
            trigger: (_) => trigger(kind, (_) {}),
          );
          await tester.tap(find.text('open $kind'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final rect = openDialogRect(tester);
          expect(rect.top, greaterThanOrEqualTo(24));
          expect(rect.bottom, lessThanOrEqualTo(390));
        });

        // A taller keyboard (120 dp or more under a 24 dp status bar) left
        // Flutter's own TimePickerDialog less height than its keyboard-entry
        // minimum, and it threw "BoxConstraints has non-normalized height
        // constraints", on the window path too (R12, found by T8d). The
        // helper keeps that minimum above the keyboard on both paths: the
        // hour field stays above the keyboard and the dialog in the window.
        for (final keyboard in const <double>[120, 200]) {
          for (final inShell in [false, true]) {
            testWidgets('844 x 390, status bar 24, keyboard $keyboard, '
                'keyboard entry, ${inShell ? 'in the shell' : 'on a full-screen '
                          'page'}: no throw, the hour field '
                'above the keyboard', (tester) async {
              TimeOfDay? result;
              await pumpTabletModalHost(
                tester,
                width: 844,
                height: 390,
                padding: const EdgeInsets.only(top: 24),
                inShell: inShell,
                trigger: (_) => trigger(kind, (r) => result = r as TimeOfDay?),
              );
              await tester.tap(find.text('open $kind'));
              await tester.pumpAndSettle();
              await tester.tap(find.byIcon(Icons.keyboard_outlined));
              await tester.pumpAndSettle();
              tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              final rect = openDialogRect(tester);
              expect(rect.top, greaterThanOrEqualTo(24));
              expect(rect.bottom, lessThanOrEqualTo(390));
              final hour = find.descendant(
                of: find.byType(TimePickerDialog),
                matching: find.byType(TextField),
              );
              expect(hour, findsWidgets);
              expect(
                tester.getRect(hour.first).bottom,
                lessThanOrEqualTo(390 - keyboard),
              );
              // Typing still works and the answer comes back once the
              // keyboard is down.
              await tester.enterText(hour.first, '7');
              tester.view.viewInsets = FakeViewPadding.zero;
              await tester.pumpAndSettle();
              await tester.tap(find.text('OK'));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              expect(result?.hour, 7);
            });
          }
        }

        for (final (top, keyboard) in const <(double, double)>[
          (24, 100),
          (40, 80),
        ]) {
          testWidgets('844 x 390, status bar $top, keyboard $keyboard, '
              'keyboard entry: the dialog stays below the status bar', (
            tester,
          ) async {
            await pumpTabletModalHost(
              tester,
              width: 844,
              height: 390,
              padding: EdgeInsets.only(top: top),
              trigger: (_) => trigger(kind, (_) {}),
            );
            await tester.tap(find.text('open $kind'));
            await tester.pumpAndSettle();
            await tester.tap(find.byIcon(Icons.keyboard_outlined));
            await tester.pumpAndSettle();
            // The keyboard comes up for the hour field.
            tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final rect = openDialogRect(tester);
            expect(rect.top, greaterThanOrEqualTo(top));
            expect(rect.center.dx, closeTo(422, 0.5));
          });
        }
      }

      testWidgets('RTL at 1024 with side insets: in the middle of the '
          'safe area', (tester) async {
        const padding = EdgeInsets.only(left: 30, right: 44);
        await pumpTabletModalHost(
          tester,
          width: 1024,
          height: 768,
          padding: padding,
          textDirection: TextDirection.rtl,
          trigger: (_) => trigger(kind, (_) {}),
        );
        await tester.tap(find.text('open $kind'));
        await tester.pumpAndSettle();
        final rect = openDialogRect(tester);
        // The room between the two insets.
        expect(rect.center.dx, closeTo(30 + (1024 - 30 - 44) / 2, 0.5));
        expect(tester.takeException(), isNull);
      });

      testWidgets('on the tablet layout the barrier covers the rail, Escape '
          'closes it, and the answer comes back', (tester) async {
        Object? result = 'unset';
        await pumpTabletModalHost(
          tester,
          trigger: (_) => trigger(kind, (r) => result = r),
        );
        await tester.tap(find.text('open $kind'));
        await tester.pumpAndSettle();
        // A tap on the rail lands on the barrier, which closes the picker
        // without selecting the destination.
        await tester.tapAt(const Offset(AppSize.railCompact / 2, 300));
        await tester.pumpAndSettle();
        expect(tabletHarnessSelections, isEmpty);
        expect(find.byType(dialogType(kind)), findsNothing);
        expect(result, isNull);

        await tester.tap(find.text('open $kind'));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(dialogType(kind)), findsNothing);

        await tester.tap(find.text('open $kind'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(result, kind == 'date' ? isA<DateTime>() : isA<TimeOfDay>());
      });

      testWidgets('text scale 2.0 at 600 x 960: no overflow, inside the '
          'window', (tester) async {
        await pumpTabletModalHost(
          tester,
          width: 600,
          height: 960,
          textScale: 2,
          trigger: (_) => trigger(kind, (_) {}),
        );
        await tester.tap(find.text('open $kind'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final rect = openDialogRect(tester);
        expect(rect.left, greaterThanOrEqualTo(16));
        expect(rect.right, lessThanOrEqualTo(600 - 16));
      });
    });
  }
}
