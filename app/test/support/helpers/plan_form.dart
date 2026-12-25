import 'package:dzeroth/shared/widgets/primitives/inputs/app_choice_field.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';
import 'package:dzeroth/shared/widgets/primitives/overlays/sheet_option_row.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_menu_item_row.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ui_tooltip_finder.dart';

/// An activity of the plan forms.
Finder planPill(String label) => find.widgetWithText(AppFilterPill, label);

/// The field, or the phone's row, that answers [label] ("Cost").
Finder planChoice(String label) =>
    find.byWidgetPredicate((w) => w is AppChoiceField && w.label == label);

/// [answer] as [label] shows it.
Finder planAnswer(String label, String answer) =>
    find.descendant(of: planChoice(label), matching: find.text(answer));

/// Opens [label] and picks [answer]; one under "More options" shows first.
Future<void> choosePlan(
  WidgetTester tester,
  String label,
  String answer,
) async {
  if (planChoice(label).evaluate().isEmpty) await openPlanOptions(tester);
  await tester.ensureVisible(planChoice(label));
  await tester.pumpAndSettle();
  await tester.tap(planChoice(label));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(SheetOptionRow, answer));
  await tester.pumpAndSettle();
}

final _moreOptions = find.widgetWithText(AppPillButton, 'More options');

/// Opens "More options" of the plan forms, unless it is open.
Future<void> openPlanOptions(WidgetTester tester) async {
  if (_moreOptions.evaluate().isEmpty) return;
  await _tap(tester, _moreOptions);
}

/// Opens the ready days ("Tonight") from the Day field.
Future<void> openPlanDays(WidgetTester tester) =>
    _tap(tester, find.byUiTooltip('Pick a date'));

/// A row of the menu over the form: a ready day, or an idea for a title.
Finder planMenuRow(String label) => find.widgetWithText(AppMenuItemRow, label);

/// Picks a day in the calendar, past the ready ones where there are any.
Future<void> openPlanCalendar(WidgetTester tester) async {
  await openPlanDays(tester);
  final row = planMenuRow('Pick a date');
  if (row.evaluate().isNotEmpty) await _tap(tester, row);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
