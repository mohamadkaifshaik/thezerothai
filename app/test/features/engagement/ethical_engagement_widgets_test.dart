import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dzeroth/features/engagement/presentation/useful_streak_card.dart';
import 'package:dzeroth/features/notifications/presentation/digest_mode_selector.dart';
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pbenum.dart'
    as notif_proto;

void main() {
  testWidgets('UsefulStreakCard renders streak, grace day, and repair prompt', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: UsefulStreakCard(
            currentStreak: 4,
            longestStreak: 9,
            graceUsedThisWeek: false,
            repairAvailable: true,
          ),
        ),
      ),
    );

    expect(find.text('Useful contributions'), findsOneWidget);
    expect(find.text('4-day streak'), findsOneWidget);
    expect(
      find.text('Best: 9 days · 1 weekly grace day available'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Missed a couple of days? Add a sourced post or context note to repair your streak.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('DigestModeSelector toggles opt-in calm digest cadence', (
    tester,
  ) async {
    notif_proto.DigestMode selected = notif_proto.DigestMode.DIGEST_MODE_OFF;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => DigestModeSelector(
              value: selected,
              onChanged: (next) => setState(() => selected = next),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Calm digest'), findsOneWidget);
    await tester.tap(find.text('Weekly'));
    await tester.pumpAndSettle();
    expect(selected, notif_proto.DigestMode.DIGEST_MODE_WEEKLY);
  });
}
