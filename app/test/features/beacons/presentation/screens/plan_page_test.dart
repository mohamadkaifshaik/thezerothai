import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/beacons/domain/beacon_labels.dart';
import 'package:dzeroth/features/beacons/domain/beacons_feature_flag.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/detail/quick_join.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/cards/plan_line.dart';
import 'package:dzeroth/features/location/domain/location_feature_flag.dart';
import 'package:dzeroth/features/location/presentation/widgets/area_picture.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/location/v1/location.pb.dart' as loc;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_scene.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_seats.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/helpers/geometry.dart';
import '../../../../support/helpers/ui_tooltip_finder.dart';
import '../../../../support/rigs/plans_tablet_rig.dart';

const _phone = 390.0;
const _portrait = 834.0;
const _tablet = 1024.0;
const _desktop = 1440.0;

/// The plan page on the design: the drawing, when, the title, the seats, the
/// organiser and the facts; and the one next step, pinned under them on a
/// phone and in a card beside them where there is room.
void main() {
  late PlansTabletRig rig;
  setUp(() => rig = PlansTabletRig());

  pb.Beacon plan() => rig.server.public.first.beacon;
  void viewer(pb.ViewerState state) => rig.server.public.first.viewer = state;
  void visitor({bool quick = false}) =>
      viewer(pb.ViewerState(canRequest: true, quickJoinAllowed: quick));

  Future<void> open(
    WidgetTester tester,
    double width, {
    double height = 900,
    double textScale = 1,
    Set<String> flags = kPlansTabletFlags,
    Brightness brightness = Brightness.light,
    TextDirection textDirection = TextDirection.ltr,
  }) async {
    await rig.pump(
      tester,
      location: AppRouter.planPath(kBeaconIdA),
      width: width,
      height: height,
      textScale: textScale,
      flags: flags,
      brightness: brightness,
      textDirection: textDirection,
    );
    expect(tester.takeException(), isNull);
    expectNoOverflow(tester);
  }

  final title = find.byKey(const ValueKey('plan-title'));
  final facts = find.byKey(const ValueKey('plan-facts'));
  final step = find.byKey(const ValueKey('plan-next-step'));
  final ask = find.descendant(
    of: step,
    matching: find.widgetWithText(AppPillButton, 'Ask to join'),
  );
  final note = find.descendant(of: step, matching: find.byType(TextField));

  for (final width in [_phone, _portrait, _tablet, _desktop]) {
    testWidgets('${width.toInt()}: the drawing, when, the title, the seats, '
        'the organiser, the facts, in that order', (tester) async {
      visitor();
      plan()
        ..details = 'Bring a book'
        ..acceptedCount = 1;
      await open(tester, width, height: 1400);
      double top(Finder f) => tester.getTopLeft(f).dy;
      final order = [
        top(find.byType(AppScene)),
        top(find.byKey(const ValueKey('plan-when'))),
        top(title),
        top(find.text('Bring a book')),
        top(find.byType(AppSeats)),
        top(find.text('Orla')),
        top(facts),
      ];
      expect(order, [...order]..sort());
      // The host's seat is one of the four.
      final seats = tester.widget<AppSeats>(find.byType(AppSeats));
      expect((seats.taken, seats.total), (2, 4));
      expect(find.textContaining('2 spots left of 4'), findsOneWidget);
    });
  }

  testWidgets('a phone: the next step stays under the page as it scrolls', (
    tester,
  ) async {
    visitor();
    await open(tester, _phone, height: 700);
    final before = tester.getRect(step);
    expect(before.bottom, 700);
    expect(
      find.descendant(of: step, matching: find.text('3 spots left')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: step,
        matching: find.text('Orla approves each request'),
      ),
      findsOneWidget,
    );
    await tester.drag(title, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.getRect(step), before);
    // Back does not scroll away either.
    expect(find.byUiTooltip('Back').hitTestable(), findsOneWidget);
  });

  testWidgets('an upright tablet pins the step like a phone', (tester) async {
    visitor();
    await open(tester, _portrait, height: 1194);
    expect(tester.getRect(step).bottom, 1194);
    expect(note, findsNothing);
  });

  for (final width in [_tablet, _desktop]) {
    testWidgets('${width.toInt()}: the card beside the facts sends the note', (
      tester,
    ) async {
      visitor();
      await open(tester, width);
      expect(
        tester.getTopLeft(step).dx,
        greaterThan(tester.getTopRight(facts).dx),
      );
      await tester.enterText(note, 'I walk most Sundays');
      await tester.pump();
      await tester.tap(ask);
      await tester.pumpAndSettle();
      expect(rig.server.notes, ['I walk most Sundays']);
      expect(
        find.descendant(of: step, matching: find.text('Requested')),
        findsOneWidget,
      );
      expect(note, findsNothing);
      await tester.tap(find.widgetWithText(AppPillButton, 'Cancel request'));
      await tester.pumpAndSettle();
      expect(ask, findsOneWidget);
      // The note went with the request.
      expect(tester.widget<TextField>(note).controller!.text, isEmpty);
    });
  }

  testWidgets('beside: right to left puts the card on the left', (
    tester,
  ) async {
    visitor();
    await open(tester, _desktop, textDirection: TextDirection.rtl);
    expect(tester.getTopRight(step).dx, lessThan(tester.getTopLeft(facts).dx));
  });

  testWidgets('beside: "I\'m in" needs no note until the server asks for one', (
    tester,
  ) async {
    visitor(quick: true);
    await open(
      tester,
      _desktop,
      flags: {...kPlansTabletFlags, kFeatureBeaconQuickJoin},
    );
    expect(note, findsNothing);
    rig.server.noteRequiredOnEmpty = true;
    await tester.tap(find.widgetWithText(AppPillButton, kPlanImIn));
    await tester.pumpAndSettle();
    expect(note, findsOneWidget);
    final send = find.widgetWithText(AppPillButton, 'Send request');
    expect(tester.widget<AppPillButton>(send).onPressed, isNull);
    await tester.enterText(note, 'from the run club');
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(rig.server.notes.last, 'from the run club');
  });

  group('the organiser', () {
    for (final (hosted, line) in [
      (0, 'Organiser'),
      (1, 'Organiser, hosted 1 plan'),
      (14, 'Organiser, hosted 14 plans'),
    ]) {
      testWidgets('hosted $hosted: "$line"', (tester) async {
        rig.server.hosted = HostedPlans(views: const [], hosted: hosted);
        visitor();
        await open(tester, _phone);
        expect(find.text(line), findsOneWidget);
        expect(rig.server.hostedAsked, ['org']);
      });
    }

    testWidgets('a refused number leaves the page whole', (tester) async {
      rig.server.hosted = null;
      visitor();
      await open(tester, _phone);
      expect(find.text('Organiser'), findsOneWidget);
    });

    testWidgets('their other plans are beside the page, never this one', (
      tester,
    ) async {
      rig.server.hosted = HostedPlans(
        views: rig.server.public.take(2).toList(),
        hosted: 3,
      );
      visitor();
      await open(tester, _desktop, height: 1200);
      expect(find.text('More plans by Orla'), findsOneWidget);
      expect(find.byType(PlanLine), findsOneWidget);
      await tester.tap(find.byType(PlanLine));
      await tester.pumpAndSettle();
      expect(
        rig.uri.path,
        AppRouter.planPath(rig.server.public[1].beacon.beaconId),
      );
    });
  });

  group('Save', () {
    final save = find.byUiTooltip('Save plan');
    final saved = find.byUiTooltip('Remove from Saved');

    testWidgets('saves at once and says where; a second tap takes it off', (
      tester,
    ) async {
      visitor();
      await open(tester, _phone);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(rig.server.saves, [(kBeaconIdA, true)]);
      expect(saved, findsOneWidget);
      expect(find.text('Plan saved'), findsOneWidget);
      expect(find.text('See saved'), findsOneWidget);
      await tester.tap(saved);
      await tester.pumpAndSettle();
      expect(rig.server.saves.last, (kBeaconIdA, false));
      expect(save, findsOneWidget);
    });

    testWidgets('a refusal puts it back and says why', (tester) async {
      visitor();
      rig.server.savedRefusal = const NetworkException('offline');
      await open(tester, _phone);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(save, findsOneWidget);
      expect(find.text('Plan saved'), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('not on your own plan', (tester) async {
      viewer(
        pb.ViewerState(
          role: pb.ViewerRole.VIEWER_ROLE_ORGANISER,
          canManage: true,
        ),
      );
      await open(tester, _phone);
      expect(save, findsNothing);
    });
  });

  group('the calendar', () {
    final button = find.text('Add to calendar');

    testWidgets('hands the device one event', (tester) async {
      final sent = <(String, String)>[];
      rig.shareCalendar = (file, {required name, anchor}) async {
        expect(anchor, isNotNull);
        sent.add((name, file));
      };
      visitor();
      await open(tester, _phone);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      expect(sent.single.$1, 'plan.ics');
      expect(sent.single.$2, contains('SUMMARY:${plan().title}\r\n'));
    });

    testWidgets('says so when the device cannot', (tester) async {
      rig.shareCalendar = (file, {required name, anchor}) async =>
          throw StateError('no');
      visitor();
      await open(tester, _phone);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text("Couldn't open your calendar."), findsOneWidget);
    });

    testWidgets('a cancelled plan has none', (tester) async {
      viewer(pb.ViewerState());
      plan().status = pb.BeaconStatus.BEACON_STATUS_CANCELLED;
      await open(tester, _phone);
      expect(button, findsNothing);
    });
  });

  testWidgets('the area is drawn beside the page, with its name only', (
    tester,
  ) async {
    visitor();
    plan().area = loc.AreaSummary(areaId: 'a1', name: 'Shivajinagar');
    final flags = {...kPlansTabletFlags, kFeatureLocation};
    await open(tester, _desktop, flags: flags);
    expect(
      tester.widget<AreaPicture>(find.byType(AreaPicture)).name,
      'Shivajinagar',
    );
    expect(
      find.text('The area only. The meeting point is shown by name.'),
      findsOneWidget,
    );
  });

  for (final (status, words) in [
    (pb.BeaconStatus.BEACON_STATUS_FULL, 'This plan is full'),
    (pb.BeaconStatus.BEACON_STATUS_ENDED, 'This plan has ended'),
    (pb.BeaconStatus.BEACON_STATUS_CANCELLED, 'This plan was cancelled'),
  ]) {
    testWidgets('${statusLabel(status)}: the card beside says why there is no '
        'button', (tester) async {
      viewer(pb.ViewerState());
      plan().status = status;
      await open(tester, _desktop);
      expect(
        find.descendant(of: step, matching: find.text(words)),
        findsOneWidget,
      );
      expect(find.text(statusLabel(status)), findsOneWidget);
      expect(
        find.descendant(of: step, matching: find.byType(AppPillButton)),
        findsNothing,
      );
    });
  }

  for (final width in [_phone, _desktop]) {
    testWidgets('${width.toInt()}: the host reaches the requests, Edit and '
        'Cancel plan', (tester) async {
      viewer(
        pb.ViewerState(
          role: pb.ViewerRole.VIEWER_ROLE_ORGANISER,
          canManage: true,
        ),
      );
      await open(tester, width, height: 1400);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.widgetWithText(AppPillButton, 'Cancel plan'), findsOneWidget);
      await tester.tap(find.widgetWithText(AppPillButton, 'See requests'));
      await tester.pumpAndSettle();
      expect(rig.uri.path, AppRouter.planPeoplePath(kBeaconIdA));
    });
  }

  testWidgets('while the plan is on, someone going checks in first', (
    tester,
  ) async {
    viewer(
      pb.ViewerState(
        participantState: pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED,
        canLeave: true,
      ),
    );
    plan().startAt = beaconView(
      startAt: DateTime.now().subtract(const Duration(minutes: 5)),
    ).beacon.startAt;
    await open(
      tester,
      _phone,
      flags: {...kPlansTabletFlags, kFeatureMessaging},
    );
    expect(
      find.descendant(
        of: step,
        matching: find.widgetWithText(AppPillButton, 'Check in'),
      ),
      findsOneWidget,
    );
    expect(find.text('Add to calendar'), findsNothing);
    // Leaving moves to the menu.
    await tester.tap(find.byTooltip('Plan options'));
    await tester.pumpAndSettle();
    expect(find.text('Leave plan'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    for (final (width, scale) in [
      (320.0, 2.0),
      (_phone, 1.3),
      (_portrait, 2.0),
      (_tablet, 2.0),
      (_desktop, 2.0),
    ]) {
      testWidgets(
        '${width.toInt()} at text $scale, ${brightness.name}: whole',
        (tester) async {
          visitor();
          plan().organiser.displayName = 'Venkatanarasimharajuvaripeta Rao';
          await open(
            tester,
            width,
            textScale: scale,
            height: 1600,
            brightness: brightness,
          );
          expect(ask, findsOneWidget);
          await tester.tap(ask);
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
        },
      );
    }
  }
}
