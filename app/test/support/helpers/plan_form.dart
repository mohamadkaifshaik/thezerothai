import 'package:dzeroth/features/beacons/presentation/widgets/form/plan_choice_field.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';
import 'package:dzeroth/shared/widgets/primitives/overlays/sheet_option_row.dart';
import 'package:flutter_test/flutter_test.dart';

/// A pill of the plan forms: an activity, or a quick time.
Finder planPill(String label) => find.widgetWithText(AppFilterPill, label);

/// The field, or the phone's row, that answers [label] ("Cost").
Finder planChoice(String label) =>
    find.byWidgetPredicate((w) => w is PlanChoiceField && w.label == label);

/// [answer] as [label] shows it.
Finder planAnswer(String label, String answer) =>
    find.descendant(of: planChoice(label), matching: find.text(answer));

/// Opens [label] and picks [answer].
Future<void> choosePlan(
  WidgetTester tester,
  String label,
  String answer,
) async {
  await tester.ensureVisible(planChoice(label));
  await tester.pumpAndSettle();
  await tester.tap(planChoice(label));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(SheetOptionRow, answer));
  await tester.pumpAndSettle();
}
