import 'dart:async';

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/widgets/shell/app_bottom_bar.dart';
import 'package:dzeroth/features/beacons/domain/beacon_labels.dart';
import 'package:dzeroth/features/beacons/presentation/beacon_people_screen.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/detail/plan_detail_phone.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/cards/beacon_row.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/detail/plan_preview.dart'
    show kPlanPreviewTitle;
import 'package:dzeroth/features/beacons/presentation/widgets/shared/plan_skeletons.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/detail/plan_summary.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/shared/plans_activity_filter.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/notifications/domain/notifications_feature_flag.dart';
import 'package:dzeroth/features/search/domain/search_feature_flags.dart';
import 'package:dzeroth/shared/widgets/user/user_list_skeleton.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_gradient_fab.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_round_action.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/plans_tablet_rig.dart';
import 'package:dzeroth/core/theme/app_theme.dart';

const _widths = <double>[360, 599, 600, 839, 840, 1024, 1199, 1200, 1440];
final _hero = find.byKey(const ValueKey('plan-hero'));
final _peopleCard = find.byKey(const ValueKey('plan-people-card'));
final _headline = find.byKey(const ValueKey('plans-headline'));

/// The rig's first plan as the caller's own (Organising, Edit, Cancel).
void _organise(PlansTabletRig rig, {int accepted = 1}) {
  final view = rig.server.public.first;
  view.beacon.acceptedCount = accepted;
  view.viewer = pb.ViewerState(
    role: pb.ViewerRole.VIEWER_ROLE_ORGANISER,
    canManage: true,
  );
}

Finder _inCard(String title, Finder f) => find.descendant(
  of: find.ancestor(of: find.text(title), matching: find.byType(BeaconRow)),
  matching: f,
);

/// R12: the plan screens on the designs (Plans list, PlanDetail and its
/// visitor states, PlanPeople, My plans). The forms are covered in
/// `plans_form_tablet_test.dart` and `edit_beacon_screen_test.dart`.
void main() {
  group('Plans list: cards and the headline', () {
    testWidgets('390 dp phone chrome and cards follow screen 7 dimensions', (
      tester,
    ) async {
      final rig = PlansTabletRig();
      _organise(rig, accepted: 2);
      rig.server.going[kBeaconIdA] = [
        participant(userId: 'one', name: 'Aanya Rao'),
        participant(userId: 'two', name: 'Kiran Menon'),
      ];
      rig.server.public[1].beacon.acceptedCount = 1;
      rig.server.going[kBeaconIdB] = [participant(userId: 'private')];
      await rig.pump(
        tester,
        width: 390,
        height: 844,
        flags: {
          ...kPlansTabletFlags,
          kFeatureMessaging,
          kFeatureNotifications,
          kFeatureSearch,
        },
      );

      // The shared primary header: the 64 dp row over its 1 dp hairline.
      final header = find.byType(AppBar);
      expect(
        tester.getSize(header).height,
        AppHeaderTokens.row + AppHeaderTokens.divider,
      );
      final account = find.descendant(
        of: header,
        matching: find.byType(AppAvatar),
      );
      expect(tester.getSize(account), const Size.square(40));
      // The account button is the person's own avatar (no photo here, no
      // profile: no initials), never the brand's "D0" mark.
      expect(find.text('D0'), findsNothing);
      expect(
        tester.getSize(find.byType(AppRoundAction)),
        const Size.square(44),
      );
      final fab = tester.getRect(find.byType(AppGradientFab));
      expect(fab.size, const Size.square(58));
      expect(fab.right, 374);
      expect(fab.bottom, 748);
      final bar = find.byType(AppFloatingBottomBar);
      final nav = find
          .descendant(of: bar, matching: find.byType(Material))
          .first;
      expect(tester.getRect(nav), const Rect.fromLTWH(16, 766, 358, 64));
      expect(
        tester.widget<AppFloatingBottomBar>(bar).destinations,
        hasLength(5),
      );

      final row = find.byType(BeaconRow).first;
      final surface = find
          .descendant(of: row, matching: find.byType(Material))
          .first;
      final rect = tester.getRect(surface);
      final shape =
          tester.widget<Material>(surface).shape! as RoundedRectangleBorder;
      expect(rect.left, 16);
      expect(rect.right, 374);
      expect(shape.borderRadius, BorderRadius.circular(20));
      expect(shape.side, const BorderSide(color: Color(0xFFE6EAEE)));
      final tile = find.byKey(const ValueKey('plans-date-tile')).first;
      expect(tester.getSize(tile), const Size.square(48));
      final avatars = find.byKey(const ValueKey('plans-attendee-avatars'));
      expect(tester.getSize(avatars), const Size(56, 32));
      final faces = find.descendant(
        of: avatars,
        matching: find.byType(AppAvatar),
      );
      expect(tester.getSize(faces.first), const Size.square(28));
      expect(
        tester.getTopLeft(faces.last).dx - tester.getTopLeft(faces.first).dx,
        24,
      );
      expect(find.text('AR'), findsOneWidget);
      expect(find.text('KM'), findsOneWidget);
      expect(avatars, findsOneWidget);
      expect(rig.count('people:accepted'), 1);
      expectNoOverflow(tester);
      // Plans hides the floating bar on scroll down like the other tabs, and
      // brings it back, in place, on scroll up.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(tester.getRect(nav).top, greaterThanOrEqualTo(830));
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 100));
      await tester.pumpAndSettle();
      expect(tester.getRect(nav), const Rect.fromLTWH(16, 766, 358, 64));
      expect(tester.getRect(find.byType(AppGradientFab)), fab);
    });

    for (final w in _widths) {
      testWidgets('at ${w.toInt()}: plan cards with the eyebrow and the '
          'viewer\'s part; the headline on the page only', (tester) async {
        final rig = PlansTabletRig();
        _organise(rig);
        await rig.pump(tester, width: w, height: 1000);
        expect(tester.takeException(), isNull);
        expectNoOverflow(tester);

        expect(
          _inCard(
            'Coffee at noon',
            find.text(w < 600 ? 'Coffee · Public' : 'PLAN · COFFEE'),
          ),
          findsOneWidget,
        );
        expect(
          _inCard('Coffee at noon', find.text('Organising')),
          findsOneWidget,
        );
        expect(
          _inCard(
            'Coffee at noon',
            find.text(w < 600 ? '1/3 going' : '1 going'),
          ),
          findsOneWidget,
        );
        // Not the caller's: no part to say.
        expect(_inCard('Evening walk', find.text('Organising')), findsNothing);
        final pane = findPlansPane().evaluate().isNotEmpty;
        expect(_headline, pane ? findsNothing : findsOneWidget);
        expectMinTarget(tester, find.byType(BeaconRow).first);
      });
    }

    testWidgets('a requested and a going plan say so on their cards', (
      tester,
    ) async {
      final rig = PlansTabletRig();
      rig.server.public[1].viewer = pb.ViewerState(
        participantState: pb.ParticipantState.PARTICIPANT_STATE_REQUESTED,
        canWithdraw: true,
      );
      rig.server.public[2].viewer = pb.ViewerState(
        participantState: pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED,
        canLeave: true,
      );
      await rig.pump(tester, width: 360, height: 2000);
      expect(_inCard('Evening walk', find.text('Requested')), findsOneWidget);
      expect(_inCard('Study group', find.text('Going')), findsOneWidget);
    });

    testWidgets('semantics: one button per card with its part', (tester) async {
      final handle = tester.ensureSemantics();
      final rig = PlansTabletRig();
      _organise(rig);
      await rig.pump(tester, width: 360);
      expect(
        find.bySemanticsLabel(
          RegExp(r'^Coffee, Coffee at noon, .*Organising$'),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('Plans list: order and loading', () {
    testWidgets('the page reads headline, then the activity pills, then the '
        'cards', (tester) async {
      final rig = PlansTabletRig();
      await rig.pump(tester, width: 360, height: 1000);
      final headline = tester.getTopLeft(_headline).dy;
      final pills = tester.getTopLeft(find.byKey(kPlansActivityFilterKey)).dy;
      final card = tester.getTopLeft(find.byType(BeaconRow).first).dy;
      expect(headline, lessThan(pills));
      expect(pills, lessThan(card));
    });

    testWidgets('the pills stay reachable with no plans and on an error', (
      tester,
    ) async {
      final rig = PlansTabletRig();
      rig.server.public.clear();
      await rig.pump(tester, width: 360, height: 1000);
      expect(find.byKey(kPlansActivityFilterKey), findsOneWidget);
    });

    testWidgets(
      'loading: plan-card skeletons (20 dp radius on phone), not avatar '
      'rows',
      (tester) async {
        final rig = PlansTabletRig();
        final hold = rig.server.holdList = Completer<void>();
        await rig.pump(tester, width: 360, height: 1000, settle: false);
        expect(find.byType(PlanCardListSkeleton), findsOneWidget);
        expect(find.byType(UserListSkeleton), findsNothing);
        final card = tester.widget<DecoratedBox>(
          find.byKey(kPlanCardSkeletonKey).first,
        );
        expect(
          (card.decoration as BoxDecoration).borderRadius,
          BorderRadius.circular(20),
        );
        expectNoOverflow(tester);
        hold.complete();
        await tester.pumpAndSettle();
        expect(find.byType(PlanCardListSkeleton), findsNothing);
      },
    );

    testWidgets('My plans loading: plan-card skeletons', (tester) async {
      final rig = PlansTabletRig();
      final hold = rig.server.holdList = Completer<void>();
      await rig.pump(
        tester,
        location: AppRouter.plansMinePath,
        width: 360,
        height: 1000,
        settle: false,
      );
      expect(find.byType(PlanCardListSkeleton), findsOneWidget);
      expect(find.byType(UserListSkeleton), findsNothing);
      hold.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('PlanDetail loading: a hero-shaped skeleton', (tester) async {
      final rig = PlansTabletRig();
      final hold = rig.server.holdGet = Completer<void>();
      await rig.pump(
        tester,
        location: AppRouter.planPath(kBeaconIdA),
        width: 360,
        height: 1000,
        settle: false,
      );
      expect(find.byType(PlanDetailSkeleton), findsOneWidget);
      expect(find.byType(UserListSkeleton), findsNothing);
      final hero = tester.widget<DecoratedBox>(
        find.byKey(kPlanHeroSkeletonKey),
      );
      expect(
        (hero.decoration as BoxDecoration).borderRadius,
        BorderRadius.circular(24),
      );
      expectNoOverflow(tester);
      hold.complete();
      await tester.pumpAndSettle();
      expect(find.byType(PlanDetailSkeleton), findsNothing);
    });
  });

  group('PlanDetail: the hero, the People card and the actions', () {
    for (final w in _widths) {
      testWidgets('organiser at ${w.toInt()}: hero, Edit on the organiser '
          'row, People card, Cancel plan with its note', (tester) async {
        final rig = PlansTabletRig();
        _organise(rig);
        await rig.pump(
          tester,
          location: AppRouter.planPath(kBeaconIdA),
          width: w,
          height: 1400,
        );
        expect(tester.takeException(), isNull);
        expectNoOverflow(tester);
        expect(_hero, findsOneWidget);
        expect(
          find.descendant(
            of: _hero,
            matching: find.text(w < 600 ? 'Coffee' : 'PLAN · COFFEE'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: _hero, matching: find.text('Coffee at noon')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: _hero, matching: find.text(kMeetingPointNote)),
          w < 600 ? findsNothing : findsOneWidget,
        );
        expect(
          find.text(w < 600 ? 'Going · 1' : 'People · 1 going'),
          findsOneWidget,
        );
        expect(
          find.text(w < 600 ? '2 of 3 open' : '2 open spots left'),
          findsOneWidget,
        );
        expect(find.text('Edit'), findsOneWidget);
        expect(
          find.widgetWithText(AppPillButton, 'Cancel plan'),
          findsOneWidget,
        );
        expect(
          find.text(
            'You approve each request. Cancel plan asks first; people who '
            'joined get a notification.',
          ),
          w < 600 ? findsNothing : findsOneWidget,
        );
        expectMinTarget(tester, _peopleCard);
      });
    }

    testWidgets('a visitor: Ask to join in the footer; the '
        'People card only counts, with who may see the list', (tester) async {
      final rig = PlansTabletRig();
      rig.server.public.first.viewer = pb.ViewerState(canRequest: true);
      await rig.pump(
        tester,
        location: AppRouter.planPath(kBeaconIdA),
        width: 360,
        height: 1400,
      );
      expect(
        find.widgetWithText(PlanDetailPhoneButton, 'Ask to join'),
        findsOne,
      );
      expect(find.text(kPeopleListNote), findsOneWidget);
      // Not a way into the list: no chevron, no button.
      expect(
        find.descendant(
          of: _peopleCard,
          matching: find.byIcon(Icons.chevron_right),
        ),
        findsNothing,
      );
      expect(find.text('Edit'), findsNothing);
    });

    testWidgets('going, at 2.0 on a phone: the status stays in the footer, '
        'nothing overflows, Leave plan is whole', (tester) async {
      final rig = PlansTabletRig();
      rig.server.public.first.viewer = pb.ViewerState(
        participantState: pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED,
        canLeave: true,
      );
      await rig.pump(
        tester,
        location: AppRouter.planPath(kBeaconIdA),
        width: 360,
        height: 2400,
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expectNoOverflow(tester);
      final pill = tester.getRect(find.text('You’re going'));
      final name = tester.getRect(find.text('Orla'));
      expect(pill.top, greaterThanOrEqualTo(name.bottom));
      expect(find.text('Leave plan'), findsOneWidget);
    });

    testWidgets(
      'RTL at 360: the activity starts at the right of the overview',
      (tester) async {
        final rig = PlansTabletRig();
        await rig.pump(
          tester,
          location: AppRouter.planPath(kBeaconIdA),
          width: 360,
          height: 1400,
          textDirection: TextDirection.rtl,
        );
        expect(tester.takeException(), isNull);
        final hero = tester.getRect(_hero);
        final eyebrow = tester.getRect(
          find.descendant(of: _hero, matching: find.text('Coffee')),
        );
        expect(hero.right - eyebrow.right, lessThan(hero.width / 3));
      },
    );

    testWidgets('the preview draws the same hero', (tester) async {
      final rig = PlansTabletRig();
      await rig.pump(
        tester,
        location: AppRouter.planNewPath,
        width: 1024,
        height: 1100,
        realForms: true,
      );
      // No side column on the tablet layout: the preview is the header's
      // Preview dialog.
      await tester.tap(find.widgetWithText(AppPillButton, kPlanPreviewTitle));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.descendant(
            of: find.byType(Dialog),
            matching: find.byType(PlanSummary),
          ),
          matching: _hero,
        ),
        findsOneWidget,
      );
    });
  });

  group('PlanPeople: request cards', () {
    testWidgets('a request: Decline and Accept pills under it, 48 dp; the '
        'menu has no second Decline', (tester) async {
      final rig = PlansTabletRig();
      _organise(rig);
      rig.server.requests[kBeaconIdA] = [
        participant(
          userId: 'u3',
          name: 'Cy',
          state: pb.ParticipantState.PARTICIPANT_STATE_REQUESTED,
          note: 'Can I bring a friend?',
        ),
      ];
      await rig.pump(
        tester,
        location: AppRouter.planPeoplePath(kBeaconIdA),
        width: 360,
      );
      await tester.tap(find.textContaining('Requests ·'));
      await tester.pumpAndSettle();
      final decline = find.widgetWithText(AppPillButton, 'Decline');
      final accept = find.widgetWithText(AppPillButton, 'Accept');
      expect(decline, findsOneWidget);
      expect(accept, findsOneWidget);
      expectMinTarget(tester, decline);
      expectMinTarget(tester, accept);
      expect(
        tester.getRect(decline).top,
        greaterThan(
          tester.getRect(find.text('“Can I bring a friend?”')).bottom,
        ),
      );
      // The menu keeps only Decline and block.
      await tester.tap(find.byTooltip('Request options'));
      await tester.pumpAndSettle();
      expect(find.text('Decline and block'), findsOneWidget);
      expect(find.text('Decline'), findsOneWidget); // the pill only
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
      expectNoOverflow(tester);
    });
  });

  group('My plans: the phone role chips', () {
    testWidgets('an organised plan has its role chip', (tester) async {
      final rig = PlansTabletRig();
      rig.server.mine.first.viewer = pb.ViewerState(
        role: pb.ViewerRole.VIEWER_ROLE_ORGANISER,
        canManage: true,
      );
      await rig.pump(tester, location: AppRouter.plansMinePath, width: 360);
      expect(_inCard('My run', find.text('Organising')), findsOneWidget);
      expect(_inCard('My lunch', find.text('Organising')), findsNothing);
    });

    testWidgets('an accepted plan shows the going chip', (tester) async {
      final rig = PlansTabletRig();
      rig.server.mine.first.viewer = pb.ViewerState(
        participantState: pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED,
        canLeave: true,
      );
      await rig.pump(tester, location: AppRouter.plansMinePath, width: 360);
      expect(_inCard('My run', find.text('Going')), findsOneWidget);
      expect(find.textContaining("YOU'RE"), findsNothing);
    });
  });
}
