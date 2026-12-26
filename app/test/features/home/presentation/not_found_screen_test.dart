import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/home/presentation/not_found_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fakes/fake_beacons_server.dart';
import '../../../support/rigs/not_found_rig.dart';

// A wrong address: a search, up to two plans nearby and Home.
void main() {
  late FakeBeaconsServer plans;
  setUp(() => plans = notFoundPlans());

  testWidgets('offers a search, two plans nearby and Home', (tester) async {
    final rig = NotFoundRig(plans: plans);
    await rig.pump(tester);
    expect(find.text(NotFoundScreen.title), findsOneWidget);
    expect(find.text('Happening nearby'), findsOneWidget);
    expect(find.text('Sunrise walk'), findsOneWidget);
    expect(find.text('Filter coffee and sketching'), findsOneWidget);
    expect(find.text('Third plan'), findsNothing);
    await tester.tap(find.text('Go to Home'));
    await tester.pumpAndSettle();
    expect(rig.opened, '/home');
  });

  testWidgets('a plan opens its page', (tester) async {
    final rig = NotFoundRig(plans: plans);
    await rig.pump(tester);
    await tester.tap(find.text('Sunrise walk'));
    await tester.pumpAndSettle();
    expect(rig.opened, '/plans/1');
  });

  testWidgets('the search opens its results', (tester) async {
    final rig = NotFoundRig(plans: plans);
    await rig.pump(tester);
    await tester.enterText(find.byType(EditableText), 'chai');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(rig.opened, '/search?q=chai');
  });

  testWidgets('without the features there is only the way Home, and nothing '
      'is asked for', (tester) async {
    await NotFoundRig(plans: plans, features: const {}).pump(tester);
    expect(find.text(NotFoundScreen.title), findsOneWidget);
    expect(find.text('Go to Home'), findsOneWidget);
    expect(find.byType(EditableText), findsNothing);
    expect(find.text('Happening nearby'), findsNothing);
    expect(plans.calls, isEmpty);
  });

  testWidgets('plans that could not load are left out without a word', (
    tester,
  ) async {
    plans.nearbyRefusals.add(const NetworkException('offline'));
    await NotFoundRig(plans: plans).pump(tester);
    expect(find.text('Happening nearby'), findsNothing);
    expect(find.text('Go to Home'), findsOneWidget);
    expect(find.textContaining('connection'), findsNothing);
  });

  for (final (width, scale) in [
    (600.0, 1.0),
    (600.0, 2.0),
    (667.0, 1.3),
    (700.0, 1.0),
  ]) {
    testWidgets('the 404 fits beside the plans at ${width.toInt()} dp, text '
        'x$scale', (tester) async {
      await NotFoundRig(plans: plans)
          .pump(tester, size: Size(width, 900), textScale: scale);
      expect(find.text('Happening nearby'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
