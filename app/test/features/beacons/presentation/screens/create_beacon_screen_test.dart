import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/beacons/domain/beacons_feature_flag.dart';
import 'package:dzeroth/features/beacons/presentation/create_beacon_screen.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as cpb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';

import '../../../../support/helpers/ui_tooltip_finder.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/rigs/beacons_rig.dart';
import '../../../../support/fakes/fake_beacons_server.dart';
import '../../../../support/helpers/geometry.dart';
import '../../../../support/helpers/plan_form.dart';
import '../../../../support/rigs/theme_harness.dart';

class _MockCommunities extends Mock implements CommunitiesRepository {}

/// `/plans/new`: defaults, client-side rules (R31), the request sent and the
/// navigation to the created plan.
void main() {
  late FakeBeaconsServer server;
  // The screen's clock, fixed per test; every date is built from it.
  final today = DateTime.now();
  final now = DateTime(today.year, today.month, today.day, 12, 0);
  DateTime? pickedDate;
  TimeOfDay? pickedTime;

  setUp(() {
    server = FakeBeaconsServer();
    pickedDate = null;
    pickedTime = null;
  });

  Future<GoRouter> open(
    WidgetTester tester, {
    CommunitiesRepository? communities,
    DateTime Function()? clock,
    Set<String>? features,
    MatrixEnv? env,
    String? communityId,
  }) => pumpPlansRouter(
    tester,
    beacons: server,
    features: features,
    env: env,
    communities: communities,
    initialLocation: '/plans/new',
    routes: [
      GoRoute(path: '/plans', builder: (_, _) => stubPage('plans')),
      GoRoute(
        path: '/plans/new',
        builder: (_, _) => CreateBeaconScreen(
          now: clock ?? () => now,
          communityId: communityId,
          pickDate: (
            context, {
            required initial,
            required first,
            required last,
          }) async => pickedDate ?? initial,
          pickTime: (context, {required initial}) async =>
              pickedTime ?? initial,
        ),
      ),
      GoRoute(
        path: '/plans/:id',
        builder: (_, state) => stubPage('plan ${state.pathParameters['id']}'),
      ),
    ],
  );

  Finder field(String label) => find.byKey(ValueKey('field-$label'));

  /// The form is longer than a phone: scroll a control into view, then tap.
  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  bool createEnabled(WidgetTester tester) {
    final button = tester.widget<AppPillButton>(
      find.widgetWithText(AppPillButton, 'Post plan'),
    );
    return button.onPressed != null;
  }

  Future<void> fillValid(WidgetTester tester) async {
    await tester.enterText(field('Title'), 'Coffee at the hall');
    await tester.enterText(field('Meeting point'), 'Food court, 2nd floor');
    await tester.pump();
  }

  testWidgets('defaults: Coffee, 1 hr, 3 spots, Free, Quiet, Everyone, and '
      'Post plan waits for a title and a meeting point', (tester) async {
    await open(tester);

    expectNoOverflow(tester);
    expect(find.text('New plan'), findsOneWidget);
    expect(find.text('Details'), findsNothing);
    expect(planChoice('Chat'), findsNothing);
    await openPlanOptions(tester);
    expect(find.text('Details'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    for (final (label, answer) in const [
      ('Length', '1 hr'),
      ('Cost', 'Free'),
      ('Chat', 'Quiet'),
      ('Who can see it', 'Everyone'),
    ]) {
      expect(planAnswer(label, answer), findsOneWidget, reason: label);
    }
    expect(tester.widget<AppFilterPill>(planPill('Coffee')).selected, isTrue);
    expect(createEnabled(tester), isFalse);
    await fillValid(tester);
    expect(createEnabled(tester), isTrue);
  });

  testWidgets('an over-long title or venue shows the limit and blocks Create', (
    tester,
  ) async {
    await open(tester);
    await fillValid(tester);
    await tester.enterText(field('Title'), 'x' * (kBeaconTitleMaxLength + 1));
    await tester.pump();
    expect(
      find.text('At most $kBeaconTitleMaxLength characters.'),
      findsOneWidget,
    );
    expect(createEnabled(tester), isFalse);

    await tester.enterText(field('Title'), 'Coffee');
    await tester.enterText(
      field('Meeting point'),
      'x' * (kBeaconVenueMaxLength + 1),
    );
    await tester.pump();
    expect(
      find.text('At most $kBeaconVenueMaxLength characters.'),
      findsOneWidget,
    );
    expect(createEnabled(tester), isFalse);
  });

  testWidgets('a start too soon or too far is refused with its copy', (
    tester,
  ) async {
    await open(tester);
    await fillValid(tester);

    pickedDate = now;
    pickedTime = TimeOfDay.fromDateTime(now.add(const Duration(minutes: 4)));
    await openPlanCalendar(tester);
    await tapVisible(tester, find.byUiTooltip('Pick a time'));
    expect(
      find.text('Pick a time at least 5 minutes from now.'),
      findsOneWidget,
    );
    expect(createEnabled(tester), isFalse);

    pickedDate = now.add(const Duration(days: 31));
    pickedTime = TimeOfDay.fromDateTime(now);
    await openPlanCalendar(tester);
    await tapVisible(tester, find.byUiTooltip('Pick a time'));
    expect(find.text('Pick a time within the next 30 days.'), findsOneWidget);
    expect(createEnabled(tester), isFalse);
  });

  testWidgets('a valid submit sends the request and opens the plan', (
    tester,
  ) async {
    final router = await open(tester);
    await fillValid(tester);
    await openPlanOptions(tester);
    await tester.enterText(field('Details'), ' Bring a book ');
    // The field scrolls itself into view first.
    await tester.pumpAndSettle();
    await tapVisible(tester, planPill('Study'));
    await choosePlan(tester, 'Cost', 'Split evenly');
    await choosePlan(tester, 'Chat', 'Open to chat');
    await tapVisible(tester, find.byUiTooltip('More spots'));
    pickedDate = now.add(const Duration(days: 2));
    pickedTime = const TimeOfDay(hour: 18, minute: 30);
    await openPlanCalendar(tester);
    await tapVisible(tester, find.byUiTooltip('Pick a time'));

    await tester.tap(find.widgetWithText(AppPillButton, 'Post plan'));
    await tester.pumpAndSettle();

    final sent = server.lastCreate!;
    expect(sent.public, isTrue);
    expect(sent.activity, pb.BeaconActivity.BEACON_ACTIVITY_STUDY);
    expect(sent.title, 'Coffee at the hall');
    expect(sent.details, 'Bring a book');
    expect(sent.venue, 'Food court, 2nd floor');
    expect(
      sent.startAt.toDateTime().toLocal(),
      DateTime(now.year, now.month, now.day + 2, 18, 30),
    );
    expect(sent.durationMinutes, 60);
    expect(sent.openSpots, 4);
    expect(sent.cost, pb.BeaconCost.BEACON_COST_SPLIT_EVENLY);
    expect(sent.chatPreference, pb.ChatPreference.CHAT_PREFERENCE_OPEN_TO_CHAT);
    expect(server.receivedKeys, hasLength(1));
    expect(
      router.state.uri.path,
      '/plans/${server.public.single.beacon.beaconId}',
    );
  });

  for (final fromCommunity in [false, true]) {
    testWidgets('a community audience sends its id'
        '${fromCommunity ? ', chosen already when opened from it' : ''}', (
      tester,
    ) async {
      final communities = _MockCommunities();
      when(() => communities.enabled).thenReturn(true);
      when(() => communities.myCommunities(refresh: any(named: 'refresh')))
          .thenAnswer(
            (_) async => MyCommunities(
              communities: [
                cpb.Community(
                  communityId: 'c1',
                  name: 'Gardeners',
                  viewerRole: cpb.CommunityRole.COMMUNITY_ROLE_MEMBER,
                ),
              ],
              canCreate: false,
            ),
          );
      await open(
        tester,
        communities: communities,
        communityId: fromCommunity ? 'c1' : null,
      );
      await fillValid(tester);

      if (!fromCommunity) {
        await choosePlan(tester, 'Who can see it', 'Gardeners');
      }
      await tester.tap(find.widgetWithText(AppPillButton, 'Post plan'));
      await tester.pumpAndSettle();

      expect(server.lastCreate!.communityId, 'c1');
      expect(server.lastCreate!.hasPublic(), isFalse);
    });
  }

  testWidgets('the open-plans limit keeps the form with its copy', (
    tester,
  ) async {
    server.refusals.add(LimitReachedException('no', quota: kBeaconsOpenLimit));
    final router = await open(tester);
    await fillValid(tester);

    await tester.tap(find.widgetWithText(AppPillButton, 'Post plan'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'You can have up to $kMaxOpenBeacons open plans. Cancel one to create '
        'another.',
      ),
      findsOneWidget,
    );
    expect(router.state.uri.path, '/plans/new');
    expect(createEnabled(tester), isTrue);
  });

  testWidgets('the start is re-checked at submit with the current clock', (
    tester,
  ) async {
    var clock = now;
    await open(tester, clock: () => clock);
    await fillValid(tester);
    pickedDate = now;
    pickedTime = TimeOfDay.fromDateTime(now.add(const Duration(minutes: 6)));
    await openPlanCalendar(tester);
    await tapVisible(tester, find.byUiTooltip('Pick a time'));
    expect(createEnabled(tester), isTrue);

    // Two minutes pass before the tap: the start is now 4 minutes out.
    clock = now.add(const Duration(minutes: 2));
    await tester.tap(find.widgetWithText(AppPillButton, 'Post plan'));
    await tester.pumpAndSettle();

    expect(
      find.text('Pick a time at least 5 minutes from now.'),
      findsOneWidget,
    );
    expect(server.calls, isEmpty);
    expect(createEnabled(tester), isFalse);
  });

  testWidgets('what, when and where fit a 393x830 phone without scrolling', (
    tester,
  ) async {
    await open(
      tester,
      features: const {'beacons', 'location'},
      env: const MatrixEnv(
        brightness: Brightness.light,
        size: Size(393, 830),
        textScale: 1.0,
      ),
    );
    expectNoOverflow(tester);
    // Over the pinned Post plan.
    final end = tester.getRect(find.byType(Divider).last).top;
    for (final f in [
      field('Title'),
      planPill('Coffee'),
      find.byUiTooltip('Pick a date'),
      find.byUiTooltip('Pick a time'),
      field('Meeting point'),
    ]) {
      expect(tester.getRect(f).bottom, lessThan(end), reason: '$f');
    }
    expect(
      find.widgetWithText(AppPillButton, 'Post plan').hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets('an over-long Details stays open and visible', (tester) async {
    await open(tester);
    await fillValid(tester);
    await openPlanOptions(tester);
    await tester.enterText(
      field('Details'),
      'x' * (kBeaconDetailsMaxLength + 1),
    );
    await tester.pump();
    expect(
      find.text('At most $kBeaconDetailsMaxLength characters.'),
      findsOneWidget,
    );
    expect(createEnabled(tester), isFalse);
  });

  testWidgets('a ready day sets the start and Post plan sends it', (
    tester,
  ) async {
    await open(tester);
    await fillValid(tester);
    await openPlanDays(tester);
    await tapVisible(tester, planMenuRow('Tomorrow'));
    expect(find.textContaining('10:00'), findsWidgets);
    await tester.tap(find.widgetWithText(AppPillButton, 'Post plan'));
    await tester.pumpAndSettle();
    expect(
      server.lastCreate!.startAt.toDateTime().toLocal(),
      DateTime(now.year, now.month, now.day + 1, 10),
    );
  });

  testWidgets('Now starts ten minutes out; Tonight is offered before 18:45 '
      'only', (tester) async {
    await open(tester);
    await fillValid(tester);
    await openPlanDays(tester);
    expect(planMenuRow('Tonight'), findsOneWidget);
    await tapVisible(tester, planMenuRow('Now'));
    await tester.tap(find.widgetWithText(AppPillButton, 'Post plan'));
    await tester.pumpAndSettle();
    expect(
      server.lastCreate!.startAt.toDateTime().toLocal(),
      DateTime(now.year, now.month, now.day, 12, 10),
    );
  });

  testWidgets('the last optional choices are the next form defaults', (
    tester,
  ) async {
    final router = await open(tester);
    await fillValid(tester);
    await choosePlan(tester, 'Length', '1 hr 30 min');
    await choosePlan(tester, 'Cost', 'Split evenly');
    await tapVisible(tester, find.byUiTooltip('More spots'));
    await tester.tap(find.widgetWithText(AppPillButton, 'Post plan'));
    await tester.pumpAndSettle();

    router.go('/plans/new');
    await tester.pumpAndSettle();
    await openPlanOptions(tester);
    expect(planAnswer('Length', '1 hr 30 min'), findsOneWidget);
    expect(planAnswer('Cost', 'Split evenly'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
  });

  group('leaving with edits (C03)', () {
    /// Starts on the plans stub and pushes the form, so there is a route to
    /// pop back to.
    Future<GoRouter> openPushed(WidgetTester tester) async {
      final router = await open(tester);
      router.go('/plans');
      await tester.pumpAndSettle();
      unawaited(router.push<void>('/plans/new'));
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets('a clean form leaves without asking', (tester) async {
      final router = await openPushed(tester);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Discard this plan?'), findsNothing);
      expect(router.state.uri.path, '/plans');
    });

    testWidgets('closing a dirty form asks; Keep editing stays', (
      tester,
    ) async {
      final router = await openPushed(tester);
      await tester.enterText(field('Title'), 'Coffee');
      await tester.pump();
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Discard this plan?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/plans/new');
      expect(find.text('Coffee'), findsWidgets);
    });

    testWidgets('platform back on a dirty form asks; Discard leaves', (
      tester,
    ) async {
      final router = await openPushed(tester);
      await tester.enterText(field('Title'), 'Coffee');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard this plan?'), findsOneWidget);
      expect(router.state.uri.path, '/plans/new');
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/plans');
    });

    testWidgets('a changed choice counts as an edit', (tester) async {
      await openPushed(tester);
      await choosePlan(tester, 'Length', '30 min');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard this plan?'), findsOneWidget);
    });

    testWidgets('a saved plan goes to its page without a prompt', (
      tester,
    ) async {
      final router = await openPushed(tester);
      await fillValid(tester);
      await tester.tap(find.widgetWithText(AppPillButton, 'Post plan'));
      await tester.pumpAndSettle();
      expect(find.text('Discard this plan?'), findsNothing);
      expect(router.state.uri.path, startsWith('/plans/'));
      expect(router.state.uri.path, isNot('/plans/new'));
    });
  });
}
