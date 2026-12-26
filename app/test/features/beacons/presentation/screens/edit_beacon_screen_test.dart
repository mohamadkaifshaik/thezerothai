import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/beacons/domain/beacons_feature_flag.dart';
import 'package:dzeroth/features/beacons/domain/beacon_labels.dart';
import 'package:dzeroth/features/beacons/presentation/beacons_error_messages.dart';
import 'package:dzeroth/features/beacons/presentation/bloc/edit_beacon_cubit.dart';
import 'package:dzeroth/features/beacons/presentation/edit_beacon_screen.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/form/plan_form_fields.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/shared/format/scheduled_time.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_icon_button.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import '../../../../support/helpers/plan_form.dart';
import '../../../../support/helpers/ui_tooltip_finder.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/rigs/beacons_rig.dart';
import '../../../../support/fakes/fake_beacons_server.dart';
import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/theme_harness.dart' show MatrixEnv;

/// `/plans/:id/edit`: prefilled, the immutable lines read-only, Save only when
/// something changed and open spots cover the people going (Review Focus 4).
void main() {
  late FakeBeaconsServer server;
  final start = DateTime.now().add(const Duration(hours: 2));

  setUp(() {
    server = FakeBeaconsServer();
    server.public.add(
      beaconView(
        startAt: start,
        title: 'Coffee',
        details: 'Bring a book',
        venue: 'Hall',
        openSpots: 3,
        accepted: 2,
        canManage: true,
      ),
    );
  });

  Future<GoRouter> open(WidgetTester tester) => pumpPlansRouter(
    tester,
    beacons: server,
    initialLocation: '/plans/$kBeaconIdA/edit',
    routes: [
      GoRoute(
        path: '/plans/:id',
        builder: (_, state) => stubPage('plan ${state.pathParameters['id']}'),
      ),
      GoRoute(
        path: '/plans/:id/edit',
        builder: (_, state) =>
            EditBeaconScreen(beaconId: state.pathParameters['id']!),
      ),
    ],
  );

  Finder field(String label) => find.byKey(ValueKey('field-$label'));

  bool saveEnabled(WidgetTester tester) =>
      tester
          .widget<AppPillButton>(
            find.widgetWithText(AppPillButton, 'Save changes'),
          )
          .onPressed !=
      null;

  testWidgets('prefilled, read-only lines, Save waits for a change', (
    tester,
  ) async {
    await open(tester);

    expectNoOverflow(tester);
    expect(find.text('Edit plan'), findsOneWidget);
    String text(String label) =>
        tester.widget<TextField>(field(label)).controller!.text;
    expect(text('Title'), 'Coffee');
    expect(text('Details'), 'Bring a book');
    expect(text('Meeting point'), 'Hall');
    expect(find.text('3'), findsOneWidget);
    // F28: the date, time, duration and cost are fields now, with the
    // designs' helper; activity and chat stay as they were set. The
    // audience is a selector now (F28b): a public plan offers Public alone.
    expect(find.byUiTooltip('Pick a date'), findsOneWidget);
    expect(find.byUiTooltip('Pick a time'), findsOneWidget);
    expect(find.text(planEditNotice(2)), findsOneWidget);
    // The plan has details, so "More options" is open.
    expect(planAnswer('Length', '1 hr'), findsOneWidget);
    expect(planAnswer('Cost', 'Free'), findsOneWidget);
    expect(find.text(kPlanSetAtCreation), findsOneWidget);
    expect(find.text('Coffee · Chat: Quiet'), findsOneWidget);
    expect(find.text('Who can see it: Public'), findsNothing);
    expect(planAnswer('Who can see it', 'Everyone'), findsOneWidget);
    expect(find.text(kPlanAudienceWidenNote), findsNothing);
    expect(find.textContaining("can't be changed"), findsNothing);
    expect(saveEnabled(tester), isFalse);

    await tester.enterText(field('Title'), 'Tea');
    await tester.pump();
    expect(saveEnabled(tester), isTrue);
  });

  testWidgets('open spots cannot go below the people going', (tester) async {
    await open(tester);
    // F28 put the date, time, duration and cost above it: scroll to it.
    await tester.ensureVisible(find.byUiTooltip('Fewer spots'));
    await tester.pumpAndSettle();
    await tester.tap(find.byUiTooltip('Fewer spots'));
    await tester.pump();
    expect(find.text('2'), findsOneWidget);
    expect(saveEnabled(tester), isTrue);
    expect(
      tester
          .widget<AppIconButton>(
            find.ancestor(
              of: find.byUiTooltip('Fewer spots'),
              matching: find.byType(AppIconButton),
            ),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('a server refusal keeps the form with its copy', (tester) async {
    await open(tester);
    // The refusal answers the Save, not the load.
    server.refusals.add(ValidationException('bad', field: 'open_spots'));
    await tester.enterText(field('Title'), 'Tea');
    await tester.pump();
    await tester.tap(find.widgetWithText(AppPillButton, 'Save changes'));
    await tester.pumpAndSettle();
    expect(
      find.text("Open spots can't go below the people already going."),
      findsOneWidget,
    );
    expect(find.text('Edit plan'), findsOneWidget);
  });

  testWidgets('a valid save sends only the changed fields and goes back to the '
      'plan', (tester) async {
    final router = await open(tester);
    await tester.enterText(field('Title'), ' Tea ');
    await tester.enterText(field('Meeting point'), 'Library');
    await tester.pump();
    await tester.tap(find.widgetWithText(AppPillButton, 'Save changes'));
    await tester.pumpAndSettle();

    final sent = server.lastUpdate!;
    expect(sent.hasTitle(), isTrue);
    expect(sent.title, 'Tea');
    expect(sent.hasVenue(), isTrue);
    expect(sent.venue, 'Library');
    expect(sent.hasDetails(), isFalse);
    expect(sent.hasOpenSpots(), isFalse);
    expect(server.receivedKeys, hasLength(1));
    expect(router.state.uri.path, '/plans/$kBeaconIdA');
    expect(server.public.single.beacon.title, 'Tea');
    expect(kBeaconTitleMaxLength, 60);
  });

  testWidgets('a line break in the details is refused before sending', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(field('Details'), 'line one\nline two');
    await tester.pump();
    expect(find.text('Use one line of plain text.'), findsOneWidget);
    expect(saveEnabled(tester), isFalse);
  });

  group('leaving with edits (C03)', () {
    Future<GoRouter> openPushed(WidgetTester tester) async {
      final router = await open(tester);
      router.go('/plans/$kBeaconIdA');
      await tester.pumpAndSettle();
      unawaited(router.push<void>('/plans/$kBeaconIdA/edit'));
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets('an untouched form leaves without asking', (tester) async {
      final router = await openPushed(tester);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Discard your changes?'), findsNothing);
      expect(router.state.uri.path, '/plans/$kBeaconIdA');
    });

    testWidgets('platform back with edits asks; Keep editing stays, Discard '
        'leaves', (tester) async {
      final router = await openPushed(tester);
      await tester.enterText(field('Title'), 'Tea');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard your changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/plans/$kBeaconIdA/edit');

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/plans/$kBeaconIdA');
      expect(server.lastUpdate, isNull);
    });

    testWidgets('a successful save leaves without a prompt', (tester) async {
      final router = await openPushed(tester);
      await tester.enterText(field('Title'), 'Tea');
      await tester.pump();
      await tester.tap(find.widgetWithText(AppPillButton, 'Save changes'));
      await tester.pumpAndSettle();
      expect(find.text('Discard your changes?'), findsNothing);
      expect(router.state.uri.path, '/plans/$kBeaconIdA');
      expect(server.lastUpdate, isNotNull);
    });
  });

  group("can't make it", () {
    Future<void> tapCancel(WidgetTester tester) async {
      final cancel = find.widgetWithText(AppPillButton, 'Cancel plan');
      await tester.ensureVisible(cancel);
      await tester.pumpAndSettle();
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(find.text('Cancel this plan?'), findsOneWidget);
    }

    testWidgets('Cancel plan asks; Keep stays; yes cancels and goes back '
        'without asking about the edits', (tester) async {
      final router = await open(tester);
      await tester.enterText(field('Title'), 'Tea');
      await tester.pump();
      await tapCancel(tester);
      await tester.tap(find.text('Keep'));
      await tester.pumpAndSettle();
      expect(server.calls, isNot(contains('cancel')));
      expect(find.text('Edit plan'), findsOneWidget);

      await tapCancel(tester);
      await tester.tap(find.text('Cancel plan').last);
      await tester.pumpAndSettle();
      expect(server.calls, contains('cancel'));
      expect(server.lastUpdate, isNull);
      expect(find.text('Discard your changes?'), findsNothing);
      expect(router.state.uri.path, '/plans/$kBeaconIdA');
    });

    testWidgets('a cancel that fails says why and keeps the form', (
      tester,
    ) async {
      await open(tester);
      server.refusals.add(const NetworkException('offline'));
      await tapCancel(tester);
      await tester.tap(find.text('Cancel plan').last);
      await tester.pumpAndSettle();
      expect(find.text('Edit plan'), findsOneWidget);
      expect(
        find.text(beaconsErrorMessage(const NetworkException('offline'))),
        findsOneWidget,
      );
    });
  });

  // F28: the organiser moves the date and time, the duration or the cost
  // until the plan starts. Seams: a fixed now (tomorrow 9:00) and pickers
  // that answer at once.
  group('date, time, duration and cost (F28)', () {
    final t = DateTime.now();
    var now = DateTime(t.year, t.month, t.day + 1, 9);
    late DateTime start;
    final clockAtOpen = DateTime(t.year, t.month, t.day + 1, 9);
    DateTime? pickedDate;
    TimeOfDay? pickedTime;

    void plan({required DateTime startAt, int accepted = 2}) {
      start = startAt;
      server.public
        ..clear()
        ..add(
          beaconView(
            startAt: startAt,
            title: 'Coffee',
            details: 'Bring a book',
            venue: 'Hall',
            openSpots: 3,
            accepted: accepted,
            canManage: true,
          ),
        );
    }

    Future<GoRouter> openSeamed(WidgetTester tester, {MatrixEnv? env}) =>
        pumpPlansRouter(
          tester,
          beacons: server,
          env: env,
          initialLocation: '/plans/$kBeaconIdA/edit',
          routes: [
            GoRoute(
              path: '/plans/:id',
              builder: (_, state) =>
                  stubPage('plan ${state.pathParameters['id']}'),
            ),
            GoRoute(
              path: '/plans/:id/edit',
              builder: (_, state) => EditBeaconScreen(
                beaconId: state.pathParameters['id']!,
                now: () => now,
                pickDate: (
                  context, {
                  required initial,
                  required first,
                  required last,
                }) async => pickedDate,
                pickTime: (context, {required initial}) async => pickedTime,
              ),
            ),
          ],
        );

    setUp(() {
      now = clockAtOpen;
      pickedDate = null;
      pickedTime = null;
      plan(startAt: now.add(const Duration(hours: 2)));
    });

    Future<void> tapField(WidgetTester tester, Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(AppPillButton, 'Save changes'));
      await tester.pumpAndSettle();
    }

    testWidgets('a new date: Save sends the start alone and goes back', (
      tester,
    ) async {
      final router = await openSeamed(tester);
      final next = DateTime(start.year, start.month, start.day + 1);
      pickedDate = next;
      await tapField(tester, find.byUiTooltip('Pick a date'));
      expect(
        find.descendant(
          of: find.byUiTooltip('Pick a date'),
          matching: find.text(formatScheduledDate(next)),
        ),
        findsOneWidget,
      );
      expect(saveEnabled(tester), isTrue);
      await save(tester);

      final sent = server.lastUpdate!;
      expect(sent.hasStartAt(), isTrue);
      expect(
        sent.startAt.toDateTime(),
        DateTime(
          next.year,
          next.month,
          next.day,
          start.hour,
          start.minute,
        ).toUtc(),
      );
      expect(sent.hasTitle(), isFalse);
      expect(sent.hasDurationMinutes(), isFalse);
      expect(sent.hasCost(), isFalse);
      expect(router.state.uri.path, '/plans/$kBeaconIdA');
    });

    testWidgets('a new time, then the stored one again: nothing to save', (
      tester,
    ) async {
      await openSeamed(tester);
      pickedTime = TimeOfDay(hour: start.hour + 1, minute: start.minute);
      await tapField(tester, find.byUiTooltip('Pick a time'));
      expect(saveEnabled(tester), isTrue);
      pickedTime = TimeOfDay.fromDateTime(start);
      await tapField(tester, find.byUiTooltip('Pick a time'));
      expect(saveEnabled(tester), isFalse);
    });

    testWidgets('the start passing while the form is open keeps the fields '
        'and the unsaved time; the server says "started"', (tester) async {
      await openSeamed(tester);
      pickedTime = TimeOfDay(hour: start.hour + 1, minute: start.minute);
      await tapField(tester, find.byUiTooltip('Pick a time'));
      expect(saveEnabled(tester), isTrue);

      // The stored start passes; any rebuild used to drop the fields.
      now = start.add(const Duration(minutes: 1));
      await tester.enterText(field('Title'), 'Tea');
      await tester.pump();
      expect(find.byUiTooltip('Pick a time'), findsOneWidget);
      expect(find.byUiTooltip('Pick a date'), findsOneWidget);
      expect(find.text(kPlanFixedNow), findsNothing);
      expect(saveEnabled(tester), isTrue);

      server.refusals.add(StateConflictException('started'));
      await save(tester);
      expect(find.text('Edit plan'), findsOneWidget);
      expect(
        find.text(beaconsErrorMessage(StateConflictException('started'))),
        findsOneWidget,
      );
    });

    testWidgets('a stored length that is not one of the answers shows', (
      tester,
    ) async {
      server.public.single.beacon.durationMinutes = 50;
      await openSeamed(tester);
      expect(planAnswer('Length', '50 min'), findsOneWidget);
      expect(saveEnabled(tester), isFalse);
    });

    testWidgets('length and cost send those two only', (tester) async {
      await openSeamed(tester);
      await choosePlan(tester, 'Length', '1 hr 30 min');
      await choosePlan(tester, 'Cost', 'Split evenly');
      expect(planAnswer('Length', '1 hr 30 min'), findsOneWidget);
      await save(tester);

      final sent = server.lastUpdate!;
      expect(sent.durationMinutes, 90);
      expect(sent.cost, pb.BeaconCost.BEACON_COST_SPLIT_EVENLY);
      expect(sent.hasStartAt(), isFalse);
      expect(sent.hasTitle(), isFalse);
    });

    testWidgets('a new start under 5 minutes away is refused before sending', (
      tester,
    ) async {
      await openSeamed(tester);
      pickedTime = TimeOfDay(hour: now.hour, minute: now.minute + 1);
      await tapField(tester, find.byUiTooltip('Pick a time'));
      expect(
        find.text('Pick a time at least 5 minutes from now.'),
        findsOneWidget,
      );
      expect(saveEnabled(tester), isFalse);
      expect(server.lastUpdate, isNull);
    });

    testWidgets('a plan starting in 3 minutes still takes a title edit (its '
        'start is not re-checked)', (tester) async {
      plan(startAt: now.add(const Duration(minutes: 3)));
      await openSeamed(tester);
      expect(find.byUiTooltip('Pick a date'), findsOneWidget);
      await tester.enterText(field('Title'), 'Tea');
      await tester.pump();
      expect(
        find.text('Pick a time at least 5 minutes from now.'),
        findsNothing,
      );
      expect(saveEnabled(tester), isTrue);
      await save(tester);
      expect(server.lastUpdate!.hasStartAt(), isFalse);
      expect(server.lastUpdate!.title, 'Tea');
    });

    testWidgets('a plan that has started: no date, time, duration or cost; '
        'the read-only lines say why; the text still saves', (tester) async {
      plan(startAt: now.subtract(const Duration(minutes: 10)));
      await openSeamed(tester);
      expect(tester.takeException(), isNull);
      expect(find.byUiTooltip('Pick a date'), findsNothing);
      expect(find.byUiTooltip('Pick a time'), findsNothing);
      expect(planChoice('Length'), findsNothing);
      expect(planChoice('Cost'), findsNothing);
      expect(find.text(planEditNotice(2)), findsNothing);
      expect(find.text(kPlanStartedNote), findsOneWidget);
      expect(
        find.text('Starts ${beaconWhenText(server.public.single.beacon)}'),
        findsOneWidget,
      );
      expect(find.text('Cost: Free'), findsOneWidget);

      await tester.enterText(field('Title'), 'Tea');
      await tester.pump();
      await save(tester);
      expect(server.lastUpdate!.title, 'Tea');
      expect(server.lastUpdate!.hasStartAt(), isFalse);
    });

    testWidgets('a server that ignores the new cost: the copy, and the form '
        'stays', (tester) async {
      server.ignoresSchedule = true;
      final router = await openSeamed(tester);
      await choosePlan(tester, 'Cost', 'Split evenly');
      await save(tester);
      expect(find.text(kPlanScheduleNotSaved), findsOneWidget);
      expect(find.text('Edit plan'), findsOneWidget);
      expect(router.state.uri.path, '/plans/$kBeaconIdA/edit');
      expect(saveEnabled(tester), isTrue);
    });

    testWidgets('a schedule change alone asks before leaving', (tester) async {
      final router = await openSeamed(tester);
      router.go('/plans/$kBeaconIdA');
      await tester.pumpAndSettle();
      unawaited(router.push<void>('/plans/$kBeaconIdA/edit'));
      await tester.pumpAndSettle();
      await choosePlan(tester, 'Length', '30 min');
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Discard your changes?'), findsOneWidget);
    });

    for (final (w, scale) in const <(double, double)>[
      (360, 1),
      (360, 2),
      (600, 2),
      (1024, 2),
    ]) {
      testWidgets('at ${w.toInt()} x$scale: no overflow; the date and time '
          'are whole', (tester) async {
        await openSeamed(
          tester,
          env: MatrixEnv(
            brightness: Brightness.light,
            size: Size(w, 900),
            textScale: scale,
          ),
        );
        expect(tester.takeException(), isNull);
        expectNoOverflow(tester);
        for (final tip in ['Pick a date', 'Pick a time']) {
          await tester.ensureVisible(find.byUiTooltip(tip));
          await tester.pumpAndSettle();
          expectMinTarget(tester, find.byUiTooltip(tip), reason: tip);
          final value = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find
                  .descendant(
                    of: find.byUiTooltip(tip),
                    matching: find.byType(Text),
                  )
                  .last,
              matching: find.byType(RichText),
            ),
          );
          expect(value.didExceedMaxLines, isFalse, reason: tip);
        }
      });
    }

    testWidgets('semantics: Day and Time are buttons named with their '
        'value', (tester) async {
      final handle = tester.ensureSemantics();
      await openSeamed(tester);
      expect(
        find.bySemanticsLabel('Day, ${formatScheduledDate(start)}'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Time, ${formatScheduledClock(start)}'),
        findsOneWidget,
      );
      handle.dispose();
    });
  });
}
