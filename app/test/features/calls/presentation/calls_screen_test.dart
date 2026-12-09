import 'dart:ui' show Tristate;

import 'package:dzeroth/features/calls/presentation/calls_screen.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/helpers/geometry.dart';
import '../../../support/rigs/theme_harness.dart';

void main() {
  group('matrix', () {
    forEachThemeAndWidth('hero and notification button, no overflow', (
      tester,
      env,
    ) async {
      await pumpThemed(
        tester,
        const CallsScreen(),
        brightness: env.brightness,
        size: env.size,
        textScale: env.textScale,
      );
      expectNoOverflow(tester);
      expect(find.text('COMING SOON'), findsOneWidget);
      expect(find.text('Calls are on the way.'), findsOneWidget);
      expect(
        find.text(
          'Voice and video with the people you make plans with, right inside Dzeroth.',
        ),
        findsOneWidget,
      );
      expect(find.text('Notify me when it’s ready'), findsOneWidget);
    }, textScales: kMatrixTextScalesLarge);
  });

  testWidgets('the notification button toggles and announces its status', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpThemed(tester, const CallsScreen());

    final idle = find.text('Notify me when it’s ready');
    final selected = find.text('You’ll be notified');
    final status = find.text('We’ll send one notification when Calls launch.');
    expect(
      tester.getSemantics(idle).getSemanticsData().flagsCollection.isToggled,
      Tristate.isFalse,
    );
    await tester.tap(idle);
    await tester.pumpAndSettle();
    expect(idle, findsNothing);
    expect(status, findsOneWidget);
    final selectedSemantics = tester.getSemantics(selected).getSemanticsData();
    expect(selectedSemantics.flagsCollection.isToggled, Tristate.isTrue);
    expect(selectedSemantics.hasAction(SemanticsAction.tap), isTrue);
    expect(
      tester
          .getSemantics(status)
          .getSemanticsData()
          .flagsCollection
          .isLiveRegion,
      isTrue,
    );

    await tester.tap(selected);
    await tester.pumpAndSettle();
    expect(idle, findsOneWidget);
    expect(status, findsNothing);
    semantics.dispose();
  });
}
