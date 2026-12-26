import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/features/beacons/presentation/widgets/detail/plan_seats_card.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_seats.dart';
import 'package:dzeroth/shared/widgets/primitives/feedback/app_notice_banner.dart';
import 'package:dzeroth/shared/widgets/primitives/inputs/app_segmented_choice.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/plans_tablet_rig.dart';

/// The people of a plan on the design: the seats on top, then the requests
/// with the people going beside them, or one of the two under a switch where
/// there is no room for both.
void main() {
  late PlansTabletRig rig;

  pb.Participant asks(String name, {String note = ''}) => participant(
    userId: name.toLowerCase(),
    handle: name.toLowerCase(),
    name: name,
    state: pb.ParticipantState.PARTICIPANT_STATE_REQUESTED,
    note: note,
  );

  void seed({bool organiser = true, int spots = 3, int accepted = 1}) {
    rig = PlansTabletRig();
    final v = rig.server.public[0] = beaconView(
      startAt: DateTime.now().add(const Duration(days: 2)),
      title: 'Quiet study hour',
      openSpots: spots,
      accepted: accepted,
      canManage: organiser,
      status: accepted >= spots
          ? pb.BeaconStatus.BEACON_STATUS_FULL
          : pb.BeaconStatus.BEACON_STATUS_OPEN,
    );
    if (!organiser) {
      v.viewer = pb.ViewerState(
        participantState: pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED,
        canLeave: true,
      );
    }
    rig.server.going[kBeaconIdA] = [
      for (var i = 0; i < accepted; i++)
        participant(userId: 'g$i', handle: 'g$i', name: 'Goer $i'),
    ];
    rig.server.requests[kBeaconIdA] = [
      asks('Arjun', note: 'I’m finishing a thesis chapter.'),
      asks('Sana'),
    ];
  }

  Future<void> open(
    WidgetTester tester,
    double width, {
    double textScale = 1,
    TextDirection textDirection = TextDirection.ltr,
  }) async {
    await rig.pump(
      tester,
      location: AppRouter.planPeoplePath(kBeaconIdA),
      width: width,
      height: 1000,
      textScale: textScale,
      textDirection: textDirection,
      shareLinks: const ShareLinks(origin: 'https://example.test'),
    );
    expect(tester.takeException(), isNull);
    expectNoOverflow(tester);
  }

  final seats = find.byType(PlanSeatsCard);
  Finder button(String label) => find.widgetWithText(AppPillButton, label);

  for (final width in [390.0, 834.0, 1024.0, 1440.0]) {
    testWidgets('${width.toInt()}: the header names the plan, the seats say '
        'who asked', (tester) async {
      seed();
      await open(tester, width);
      expect(find.text('Quiet study hour'), findsOneWidget);
      expect(find.text('2 spots left, 2 people asked'), findsOneWidget);
      final drawn = tester.widget<AppSeats>(find.byType(AppSeats));
      expect((drawn.taken, drawn.total), (2, 4));
      // The organiser and the one going have a face.
      expect(
        find.descendant(of: seats, matching: find.byType(AppAvatar)),
        findsNWidgets(2),
      );
      expect(find.text('“I’m finishing a thesis chapter.”'), findsOneWidget);
      expect(
        find.text('People who aren’t going can’t see who is.'),
        findsOneWidget,
      );
    });
  }

  for (final width in [390.0, 834.0]) {
    testWidgets('${width.toInt()}: a switch between the requests and the '
        'people going', (tester) async {
      seed();
      await open(tester, width);
      expect(find.text('Going, 2'), findsOneWidget);
      expect(find.text('Goer 0'), findsNothing);
      await tester.tap(find.text('Going, 2'));
      await tester.pumpAndSettle();
      expect(find.text('Goer 0'), findsOneWidget);
      expect(find.text('Organiser, you'), findsOneWidget);
      expect(find.text('Arjun'), findsNothing);
      await tester.tap(find.text('Requests, 2'));
      await tester.pumpAndSettle();
      expect(find.text('Arjun'), findsOneWidget);
    });
  }

  for (final width in [1024.0, 1440.0]) {
    testWidgets('${width.toInt()}: the people going stand beside the requests '
        'and follow an accept', (tester) async {
      seed();
      await open(tester, width);
      expect(find.textContaining('Requests, '), findsNothing);
      final request = tester.getRect(find.text('Arjun'));
      expect(
        tester.getRect(find.text('Goer 0')).left,
        greaterThan(request.right),
      );
      expect(find.text('Organiser, you'), findsOneWidget);
      // Two open, two asking: none would be left to share.
      expect(button('Share plan'), findsNothing);

      await tester.tap(button('Accept').first);
      await tester.pumpAndSettle();
      expect(find.text('1 spot left, 1 person asked'), findsOneWidget);
      expect(
        tester.getRect(find.text('Arjun')).left,
        greaterThan(request.right),
      );
    });
  }

  testWidgets('beside: how many spots stay open, with Share', (tester) async {
    seed(spots: 5);
    await open(tester, 1440);
    expect(find.text('2 spots stay open if you accept both.'), findsOneWidget);
    await tester.tap(button('Share plan'));
    await tester.pumpAndSettle();
    expect(find.text('Copy link'), findsOneWidget);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('a long title is whole in the header at text $scale', (
      tester,
    ) async {
      seed();
      const title = 'Filter coffee, sketching and a slow walk around the lake';
      rig.server.public.first.beacon.title = title;
      await open(tester, 390, textScale: scale);
      expect(
        tester
            .renderObject<RenderParagraph>(find.text(title))
            .didExceedMaxLines,
        isFalse,
      );
    });
  }

  testWidgets('a phone: the switch is as wide as the cards', (tester) async {
    seed();
    await open(tester, 390);
    final track = tester.getRect(
      find.byWidgetPredicate((w) => w is AppSegmentedChoice),
    );
    final card = tester.getRect(seats);
    expect((track.left, track.right), (card.left, card.right));
  });

  testWidgets('a full plan: no Accept to press, and why', (tester) async {
    seed(spots: 2, accepted: 2);
    await open(tester, 390);
    expect(find.text('Full, 2 people asked'), findsOneWidget);
    expect(
      find.text('You can accept again when a spot opens or you add one.'),
      findsOneWidget,
    );
    expect(
      tester.widget<AppPillButton>(button('Accept').first).onPressed,
      isNull,
    );
    expect(
      tester.widget<AppPillButton>(button('Decline').first).onPressed,
      isNotNull,
    );
  });

  testWidgets('someone going: the list with the organiser, no requests', (
    tester,
  ) async {
    seed(organiser: false);
    await open(tester, 1024);
    expect(find.text('2 spots left of 4'), findsOneWidget);
    expect(find.text('Orla'), findsOneWidget);
    expect(find.text('Organiser'), findsOneWidget);
    expect(find.text('Goer 0'), findsOneWidget);
    expect(find.textContaining('Requests'), findsNothing);
    expect(button('Accept'), findsNothing);
    expect(rig.count('people:requested'), 0);
    expect(find.text('2 spots are still open.'), findsOneWidget);
  });

  for (final (width, scale, rtl) in [
    (320.0, 2.0, false),
    (390.0, 1.3, true),
    (834.0, 2.0, false),
    (1024.0, 2.0, true),
    (1440.0, 2.0, false),
  ]) {
    testWidgets('${width.toInt()} at text $scale${rtl ? ' RTL' : ''}: whole', (
      tester,
    ) async {
      seed(spots: 5);
      rig.server.requests[kBeaconIdA]!.first.user.displayName =
          'Venkatanarasimharajuvaripeta Rao';
      await open(
        tester,
        width,
        textScale: scale,
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      );
      expect(seats, findsOneWidget);
    });
  }

  testWidgets('a refresh that fails says so over the requests it keeps', (
    tester,
  ) async {
    seed();
    await open(tester, 390);
    rig.server.refusals.addAll([
      for (var i = 0; i < 3; i++) const NetworkException('offline'),
    ]);
    await tester.fling(find.text('Arjun'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Arjun'), findsOneWidget);
    expect(find.text('Sana'), findsOneWidget);
    expect(find.byType(AppNoticeBanner), findsOneWidget);
  });
}
