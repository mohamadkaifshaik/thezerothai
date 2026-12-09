import 'package:dzeroth/features/beacons/presentation/widgets/detail/participant_row.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../../support/rigs/theme_harness.dart';

/// The tick after a participant's name (R12 rows: the plan's people, the
/// organiser's requests and the phone roster): person for
/// `subscriptionVerified`, brand for `verified` (brand wins), spoken once in
/// the row's label.
void main() {
  pb.Participant ticked({
    bool brand = false,
    bool subscriber = false,
    String name = 'Alice',
  }) {
    final p = participant(userId: 'u-alice', handle: 'alice', name: name);
    p.user
      ..verified = brand
      ..subscriptionVerified = subscriber;
    return p;
  }

  Future<void> pumpRow(
    WidgetTester tester,
    ParticipantRow row, {
    MatrixEnv env = const MatrixEnv(
      brightness: Brightness.light,
      size: Size(360, 800),
      textScale: 1,
    ),
  }) => pumpThemed(
    tester,
    SingleChildScrollView(child: row),
    brightness: env.brightness,
    size: env.size,
    textScale: env.textScale,
  );

  for (final (brand, subscriber, kind) in const [
    (false, true, VerifiedKind.person),
    (true, false, VerifiedKind.brand),
    (true, true, VerifiedKind.brand),
    (false, false, null),
  ]) {
    testWidgets('verified=$brand subscriptionVerified=$subscriber shows '
        '${kind?.name ?? 'no tick'}', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpRow(
        tester,
        ParticipantRow(
          participant: ticked(brand: brand, subscriber: subscriber),
          onTap: () {},
        ),
      );
      final badges = find.byType(VerifiedBadge);
      expect(badges, kind == null ? findsNothing : findsOneWidget);
      if (kind != null) {
        expect(tester.widget<VerifiedBadge>(badges).kind, kind);
      }
      expect(
        find.bySemanticsLabel(
          kind == null ? 'Alice, @alice' : 'Alice, ${kind.label}, @alice',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp('Verified')),
        kind == null ? findsNothing : findsOneWidget,
      );
      handle.dispose();
    });
  }

  const long =
      'A very long display name that would fill the whole row and then some '
      'more, long enough to wrap twice';

  for (final (variant, build) in <(String, ParticipantRow Function())>[
    (
      'list row',
      () => ParticipantRow(
        participant: ticked(subscriber: true, name: long),
        onTap: () {},
        trailing: const SizedBox.square(dimension: 48),
      ),
    ),
    (
      'phone request',
      () => ParticipantRow(
        participant: ticked(subscriber: true, name: long),
        phoneRequest: true,
        onTap: () {},
      ),
    ),
    (
      'phone roster',
      () => ParticipantRow(
        participant: ticked(subscriber: true, name: long),
        rosterRole: 'Going',
        onTap: () {},
      ),
    ),
  ]) {
    forEachThemeAndWidth('$variant: a long name with the tick gives way, the '
        'tick stays, nothing overflows', (tester, env) async {
      await pumpRow(tester, build(), env: env);
      expect(tester.takeException(), isNull);
      final tick = tester.getRect(find.byType(VerifiedBadge));
      final name = tester.getRect(find.text(long));
      expect(tick.left, greaterThanOrEqualTo(name.right));
      expect(tick.right, lessThanOrEqualTo(env.size.width));
    }, textScales: kMatrixTextScalesLarge);
  }

  testWidgets('the tick keeps the row at its height', (tester) async {
    await pumpRow(tester, ParticipantRow(participant: ticked(), onTap: () {}));
    final plain = tester.getSize(find.byType(ParticipantRow)).height;
    await pumpRow(
      tester,
      ParticipantRow(participant: ticked(brand: true), onTap: () {}),
    );
    expect(find.byType(VerifiedBadge), findsOneWidget);
    expect(tester.getSize(find.byType(ParticipantRow)).height, plain);
  });

  testWidgets('a tap on the tick opens its sheet; elsewhere the row still '
      'opens the person', (tester) async {
    var taps = 0;
    await pumpRow(
      tester,
      ParticipantRow(participant: ticked(brand: true), onTap: () => taps++),
    );

    await tester.tap(find.byType(VerifiedBadge));
    await tester.pumpAndSettle();
    expect(find.byType(VerifiedSheet), findsOneWidget);
    expect(taps, 0);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(VerifiedSheet), findsNothing);

    await tester.tap(find.text('@alice'));
    expect(taps, 1);
  });
}
