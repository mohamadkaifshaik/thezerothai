import 'package:dzeroth/features/beacons/presentation/widgets/detail/plan_detail_phone.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/detail/plan_summary.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../../support/helpers/geometry.dart';
import '../../../../../support/rigs/theme_harness.dart';
import '../../../../../support/helpers/verified_ticks.dart';

const _long =
    'A very long organiser name that would fill the whole row and much more';

/// The verified tick after the organiser's name on a plan: the summary's
/// organiser row and the phone detail's organiser card.
void main() {
  pb.Beacon plan({
    String name = 'Orla',
    bool brand = false,
    bool subscriber = false,
  }) {
    final b = beaconView(
      startAt: DateTime.now().add(const Duration(days: 2)),
      organiserName: name,
    ).beacon;
    withTick(b.organiser, brand: brand, subscriber: subscriber);
    return b;
  }

  Future<void> pumpIn(WidgetTester tester, Widget child, MatrixEnv? env) =>
      pumpThemed(
        tester,
        SingleChildScrollView(padding: const EdgeInsets.all(16), child: child),
        brightness: env?.brightness ?? Brightness.light,
        size: env?.size ?? const Size(360, 800),
        textScale: env?.textScale ?? 1,
      );

  group('plan summary', () {
    for (final (brand, subscriber, kind) in kTickCases) {
      testWidgets(tickCaseName(brand, subscriber, kind), (tester) async {
        await pumpIn(
          tester,
          PlanSummary(
            beacon: plan(brand: brand, subscriber: subscriber),
          ),
          null,
        );
        expect(shownTick(tester), kind);
      });
    }

    forEachThemeAndWidth('a long name wraps beside the tick', (
      tester,
      env,
    ) async {
      await pumpIn(
        tester,
        PlanSummary(
          beacon: plan(name: _long, subscriber: true),
          organiserTrailing: OutlinedButton(
            onPressed: () {},
            child: const Text('Edit'),
          ),
        ),
        env,
      );
      expectNoOverflow(tester);
      expectTickAfterName(tester, find.text(_long), env.size.width);
    }, textScales: kMatrixTextScalesLarge);
  });

  group('phone plan detail', () {
    Widget detail(pb.Beacon beacon) =>
        PlanDetailPhone(beacon: beacon, faces: const [], showGoingNote: false);

    for (final (brand, subscriber, kind) in kTickCases) {
      testWidgets(tickCaseName(brand, subscriber, kind), (tester) async {
        await pumpIn(
          tester,
          detail(plan(brand: brand, subscriber: subscriber)),
          null,
        );
        expect(shownTick(tester), kind);
      });
    }

    forEachThemeAndWidth('a long name wraps beside the tick', (
      tester,
      env,
    ) async {
      await pumpIn(tester, detail(plan(name: _long, brand: true)), env);
      expectNoOverflow(tester);
      expectTickAfterName(tester, find.text(_long), env.size.width);
    }, textScales: kMatrixTextScalesLarge);
  });
}
