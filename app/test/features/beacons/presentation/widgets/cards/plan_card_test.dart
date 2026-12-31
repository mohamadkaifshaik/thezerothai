import 'package:dzeroth/features/beacons/domain/beacon_labels.dart';
import 'package:dzeroth/features/beacons/domain/beacons_feature_flag.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/cards/beacon_row.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/cards/plan_seats.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/detail/join_note_sheet.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_scene.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_seats.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../../../support/fakes/fake_beacons_server.dart';
import '../../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../../support/helpers/geometry.dart';
import '../../../../../support/helpers/screen_golden.dart';
import '../../../../../support/rigs/beacons_rig.dart';
import '../../../../../support/rigs/theme_harness.dart';

/// The one plan card of a list (Plans, Explore): the same at every width.
void main() {
  late FakeBeaconsServer server;
  // Always another year, so the card prints it.
  final year = DateTime.now().year + 1;
  final start = DateTime(year, 6, 5, 9);
  const sizes = {
    'phone': Size(360, 800),
    'tablet': Size(1024, 768),
    'desktop': Size(1440, 900),
  };

  // Real letters: whether a line fits is part of the card.
  setUpAll(loadScreenFonts);
  setUp(() => server = FakeBeaconsServer());

  Future<void> open(
    WidgetTester tester,
    pb.BeaconView view, {
    Size size = const Size(360, 800),
    double textScale = 1,
    VoidCallback? onTap,
  }) async {
    server.public.add(view);
    await pumpPlansRouter(
      tester,
      beacons: server,
      features: const {kFeatureBeacons},
      env: MatrixEnv(
        brightness: Brightness.light,
        size: size,
        textScale: textScale,
      ),
      routes: [
        GoRoute(
          path: '/plans',
          builder: (_, _) => Scaffold(
            body: ListView(
              children: [BeaconRow(view: view, onTap: onTap ?? () {})],
            ),
          ),
        ),
      ],
    );
  }

  final ask = find.widgetWithText(AppPillButton, 'Ask to join');

  for (final MapEntry(key: name, value: size) in sizes.entries) {
    testWidgets('$name: when, what, where, the open seats and Ask to join', (
      tester,
    ) async {
      await open(
        tester,
        beaconView(startAt: start, openSpots: 5, accepted: 2),
        size: size,
      );
      // The clock has a narrow space before AM.
      expect(
        find.textContaining(RegExp('^\\w{3}, Jun 5, $year, 9:00\\sAM\$')),
        findsOneWidget,
      );
      expect(find.text('Coffee'), findsOneWidget);
      expect(find.text('Hall'), findsOneWidget);
      expect(find.text('3 spots left'), findsOneWidget);
      expect(
        tester.widget<AppScene>(find.byType(AppScene)).kind,
        AppSceneKind.coffee,
      );
      // The host has a seat too: five to share make six.
      final seats = tester.widget<AppSeats>(find.byType(AppSeats));
      expect((seats.total, seats.taken), (6, 3));
      expect(ask, findsOneWidget);
      expect(tester.widget<AppPillButton>(ask).variant, AppButtonVariant.navy);
      expectMinTarget(tester, ask);
      expectNoOverflow(tester);
    });
  }

  testWidgets('only the host has a face for someone who is not going', (
    tester,
  ) async {
    server.going[kBeaconIdA] = [participant(userId: 'one', name: 'Aanya Rao')];
    await open(tester, beaconView(startAt: start, accepted: 1));
    expect(find.byType(AppAvatar), findsOneWidget);
    expect(tester.widget<AppAvatar>(find.byType(AppAvatar)).name, 'Orla');
    expect(server.calls.where((c) => c.startsWith('people')), isEmpty);
  });

  testWidgets('someone who left the plan no longer sees who is going', (
    tester,
  ) async {
    server.going[kBeaconIdA] = [participant(userId: 'one', name: 'Aanya Rao')];
    final going = beaconView(startAt: start, accepted: 2)
      ..viewer = pb.ViewerState(
        participantState: pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED,
        canLeave: true,
      );
    final shown = ValueNotifier(going);
    addTearDown(shown.dispose);
    await pumpPlansRouter(
      tester,
      beacons: server,
      routes: [
        GoRoute(
          path: '/plans',
          builder: (_, _) => Scaffold(
            body: ValueListenableBuilder(
              valueListenable: shown,
              builder: (_, view, _) => PlanSeats(view: view),
            ),
          ),
        ),
      ],
    );
    expect(find.byType(AppAvatar), findsNWidgets(2));

    shown.value = beaconView(startAt: start, accepted: 1);
    await tester.pumpAndSettle();
    expect(find.byType(AppAvatar), findsOneWidget);
    expect(tester.widget<AppAvatar>(find.byType(AppAvatar)).name, 'Orla');
  });

  testWidgets('the host sees who is going', (tester) async {
    server.going[kBeaconIdA] = [participant(userId: 'one', name: 'Aanya Rao')];
    await open(
      tester,
      beaconView(startAt: start, accepted: 1, canManage: true),
    );
    expect(
      tester.widgetList<AppAvatar>(find.byType(AppAvatar)).map((a) => a.name),
      ['Orla', 'Aanya Rao'],
    );
    expect(find.text('Organising'), findsOneWidget);
    expect(ask, findsNothing);
  });

  testWidgets('a full plan says so, has no ring and cannot be asked for', (
    tester,
  ) async {
    await open(
      tester,
      beaconView(
        startAt: start,
        accepted: 3,
        status: pb.BeaconStatus.BEACON_STATUS_FULL,
      ),
    );
    expect(find.text('Full'), findsOneWidget);
    expect(find.textContaining('left'), findsNothing);
    final seats = tester.widget<AppSeats>(find.byType(AppSeats));
    expect(seats.total, seats.taken);
    expect(ask, findsNothing);
  });

  testWidgets('a cancelled plan shows its state in place of its spots', (
    tester,
  ) async {
    await open(
      tester,
      beaconView(
        startAt: start,
        status: pb.BeaconStatus.BEACON_STATUS_CANCELLED,
      ),
    );
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.textContaining('left'), findsNothing);
  });

  testWidgets('20 places and text at 200 % stay inside a phone card', (
    tester,
  ) async {
    await open(
      tester,
      beaconView(
        startAt: start,
        title: 'A long walk around the whole of the lake before breakfast',
        venue: 'Cubbon Park, the main gate by the library',
        openSpots: 20,
        accepted: 19,
      ),
      textScale: 2,
    );
    expectNoOverflow(tester);
    expect(find.text('1 spot left'), findsOneWidget);
  });

  testWidgets('a long meeting place is read in full on a phone', (
    tester,
  ) async {
    const venue = 'Cubbon Park, the main gate by the library';
    await open(tester, beaconView(startAt: start, venue: venue));
    final paragraph = tester.renderObject<RenderParagraph>(find.text(venue));
    expect(paragraph.didExceedMaxLines, isFalse);
  });

  testWidgets('one button for the card, and Ask to join is its own', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var opened = 0;
    await open(
      tester,
      beaconView(startAt: start, openSpots: 5, accepted: 2),
      onTap: () => opened++,
    );
    expect(
      find.bySemanticsLabel(
        RegExp(r'^Coffee, Coffee, Public, .*, Hall, 3 spots left$'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Hall'));
    expect(opened, 1);
    await tester.tap(ask);
    await tester.pumpAndSettle();
    // Asking opens the note, not the plan.
    expect(opened, 1);
    expect(find.byType(JoinNoteSheet), findsOneWidget);
    expect(server.notes, isEmpty);
    handle.dispose();
  });

  testWidgets('the card is one stop, and its button another', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, beaconView(startAt: start));
    final stops = <String>[];
    void visit(SemanticsNode node) {
      final data = node.getSemanticsData();
      if (data.hasAction(SemanticsAction.tap) ||
          data.hasAction(SemanticsAction.focus)) {
        stops.add(data.label);
      }
      node.visitChildren((child) {
        visit(child);
        return true;
      });
    }

    visit(tester.getSemantics(find.byType(ListView)));
    expect(stops, [startsWith('Coffee, Coffee'), 'Ask to join']);
    handle.dispose();
  });

  test('planWhenText names today and tomorrow, and the year only when it is '
      'another', () {
    final now = DateTime(year, 12, 23, 10);
    // The clock has a narrow space before AM and PM.
    String when(DateTime start, {bool use24Hour = false}) => planWhenText(
      start,
      now: now,
      use24Hour: use24Hour,
    ).replaceAll('\u202f', ' ');
    String weekday(DateTime day) => DateFormat.E().format(day);

    expect(when(DateTime(year, 12, 23, 17, 30)), 'Today, 5:30 PM');
    expect(when(DateTime(year, 12, 24, 7)), 'Tomorrow, 7:00 AM');
    final later = DateTime(year, 12, 26, 19);
    expect(when(later), '${weekday(later)}, Dec 26, 7:00 PM');
    expect(when(later, use24Hour: true), '${weekday(later)}, Dec 26, 19:00');
    final next = DateTime(year + 1, 1, 2, 7);
    expect(when(next), '${weekday(next)}, Jan 2, ${year + 1}, 7:00 AM');
  });

  test('planSpotsText counts what is left', () {
    pb.Beacon plan(int spots, int going) =>
        beaconView(startAt: start, openSpots: spots, accepted: going).beacon;
    expect(planSpotsText(plan(3, 0)), '3 spots left');
    expect(planSpotsText(plan(3, 2)), '1 spot left');
    expect(planSpotsText(plan(3, 3)), 'Full');
  });
}
