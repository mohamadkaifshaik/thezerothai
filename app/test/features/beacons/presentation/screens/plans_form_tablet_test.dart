import 'dart:async';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/shell/shell_geometry.dart';
import 'package:dzeroth/features/beacons/domain/beacon_labels.dart';
import 'package:dzeroth/features/beacons/domain/beacons_feature_flag.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/form/plan_form_page.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/cards/beacon_row.dart';
import 'package:dzeroth/features/beacons/presentation/beacon_screen.dart';
import 'package:dzeroth/features/beacons/presentation/create_beacon_screen.dart';
import 'package:dzeroth/features/beacons/presentation/edit_beacon_screen.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/detail/plan_preview.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/detail/plan_summary.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/detail/plan_tips.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/moderation/domain/reports_feature_flag.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/format/scheduled_time.dart';

import '../../../../support/helpers/geometry.dart';
import '../../../../support/helpers/plan_form.dart';
import '../../../../support/helpers/ui_tooltip_finder.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/rigs/context_pane_rig.dart' show expectTabletPanes;
import '../../../../support/rigs/plans_tablet_rig.dart';
import '../../../../support/rigs/tablet_modal_harness.dart' show openDialogRect;
import '../../../../support/rigs/theme_harness.dart';

bool _tabletWidth(double w) =>
    w >= AppBreakpoints.mobile && w < AppBreakpoints.desktop;

/// The create or edit form (the route child).
Finder _formPage() => find.byWidgetPredicate(
  (w) => w is CreateBeaconScreen || w is EditBeaconScreen,
);

Finder _inForm(Finder f) => find.descendant(of: _formPage(), matching: f);

/// [f] inside the preview in the open dialog.
Finder _inDialogPreview(Finder f) => find.descendant(
  of: find.descendant(
    of: find.byType(Dialog),
    matching: find.byType(PlanPreview),
  ),
  matching: f,
);

final _previewAction = find.widgetWithText(AppPillButton, kPlanPreviewTitle);
Finder _field(String label) => find.byKey(ValueKey('field-$label'));
final _tips = find.text(kPlanTipsTitle);
final _cancelCard = find.text("Can't make it?");

final String _editPath = AppRouter.planEditPath(kBeaconIdA);

/// Fills the create form's text fields.
Future<void> _fillCreate(WidgetTester tester) async {
  await tester.enterText(_inForm(_field('Title')), ('  Board games '));
  await tester.enterText(_inForm(_field('Details')), 'Bring snacks');
  await tester.enterText(_inForm(_field('Meeting point')), 'Library hall');
  await tester.pumpAndSettle();
}

/// Scrolls [f] into view in the form, then taps it.
Future<void> _tapInForm(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// The rig's first plan, organised by the caller (People, Edit, Cancel).
void _organise(PlansTabletRig rig, {int accepted = 0}) {
  final view = rig.server.public.first;
  view.beacon.acceptedCount = accepted;
  view.viewer = pb.ViewerState(
    role: pb.ViewerRole.VIEWER_ROLE_ORGANISER,
    canManage: true,
  );
}

/// The content centre of the tablet shell for a [width] dp window.
double _contentCentre(double width) =>
    AppSize.railCompact + (width - AppSize.railCompact) / 2;

/// Opens the Preview dialog from the header action, runs [check] inside it,
/// and closes it again (the form is behind a scrim while it is open).
Future<void> _peek(WidgetTester tester, Future<void> Function() check) async {
  await _tapInForm(tester, _previewAction);
  expect(find.byType(Dialog), findsOneWidget);
  await check();
  await tester.tap(find.text('Close'));
  await tester.pumpAndSettle();
  expect(find.byType(Dialog), findsNothing);
}

void main() {
  group('the forms at every width', () {
    testWidgets('PlanEdit: a plan that has not started takes a date, time, '
        'length and cost (F28)', (tester) async {
      final rig = PlansTabletRig();
      await rig.pump(
        tester,
        location: _editPath,
        height: 1100,
        realForms: true,
      );
      expect(find.text('Edit plan'), findsOneWidget);
      expect(_inForm(find.byUiTooltip('Pick a date')), findsOneWidget);
      expect(_inForm(find.byUiTooltip('Pick a time')), findsOneWidget);
      expect(planAnswer('Length', '1 hr'), findsOneWidget);
      expect(planAnswer('Cost', 'Free'), findsOneWidget);
      expect(rig.server.calls, ['get']);
    });

    // Ruling 3 (owner, 2026-11-11): both forms carry the meeting point's
    // privacy note at every width.
    for (final (w, h) in const <(double, double)>[(360, 800), (1440, 900)]) {
      for (final location in [AppRouter.planNewPath, _editPath]) {
        testWidgets('$location at ${w.toInt()}: the meeting point guidance', (
          tester,
        ) async {
          final rig = PlansTabletRig();
          await rig.pump(
            tester,
            location: location,
            width: w,
            height: h,
            realForms: true,
          );
          expect(tester.takeException(), isNull);
          expect(_inForm(find.text(kMeetingPointNote)), findsOneWidget);
        });
      }
    }
  });

  group('band B: a pushed form has no context pane', () {
    testWidgets('New plan from the Plans list: the form replaces the '
        'page, with the Preview action and inline tips; back restores it', (
      tester,
    ) async {
      final rig = PlansTabletRig();
      await rig.pump(tester, realForms: true);

      await tester.tap(find.widgetWithText(AppPillButton, 'New plan'));
      await tester.pumpAndSettle();
      expect(find.byType(BeaconRow), findsNothing);
      expect(_previewAction, findsOneWidget);
      expect(_tips, findsOneWidget);
      expectTabletPanes(tester, _formPage(), 1024);

      rig.router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(BeaconRow), findsWidgets);
    });

    testWidgets('Edit from a plan: no Preview action and no cancel box while it '
        'loads, both once it has', (tester) async {
      final rig = PlansTabletRig();
      _organise(rig);
      await rig.pump(
        tester,
        location: AppRouter.planPath(kBeaconIdA),
        realForms: true,
      );
      final hold = rig.server.holdGet = Completer<void>();
      await tester.tap(find.widgetWithText(AppPillButton, 'Edit'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Loading plan'), findsOneWidget);
      expect(_previewAction, findsNothing);
      expect(_cancelCard, findsNothing);

      hold.complete();
      await tester.pumpAndSettle();
      expect(_previewAction, findsOneWidget);
      expect(_cancelCard, findsOneWidget);

      rig.router.pop();
      await tester.pumpAndSettle();
      expect(rig.uri.path, AppRouter.planPath(kBeaconIdA));
    });

    testWidgets('a failed load: no preview and no cancel box over the error, both '
        'after Retry', (tester) async {
      final rig = PlansTabletRig();
      rig.server.refusals.add(const NetworkException('down'));
      await rig.pump(tester, location: _editPath, realForms: true);
      expect(find.text('Retry'), findsOneWidget);
      expect(_previewAction, findsNothing);
      expect(_cancelCard, findsNothing);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(_previewAction, findsOneWidget);
      expect(_cancelCard, findsOneWidget);
    });

    testWidgets('a plan that does not exist: nothing over not-found', (
      tester,
    ) async {
      final rig = PlansTabletRig();
      await rig.pump(
        tester,
        location: AppRouter.planEditPath('1999999999999999999'),
        realForms: true,
      );
      expect(_previewAction, findsNothing);
      expect(_cancelCard, findsNothing);
    });
  });

  group('the live preview (the dialog) follows every field', () {
    testWidgets('create: title, details, meeting point, what, when, '
        'duration, spots, cost and chat', (tester) async {
      final rig = PlansTabletRig();
      rig.pickDate = (
        context, {
        required initial,
        required first,
        required last,
      }) async => initial.add(const Duration(days: 2));
      rig.pickTime = (context, {required initial}) async =>
          const TimeOfDay(hour: 9, minute: 30);
      await rig.pump(
        tester,
        location: AppRouter.planNewPath,
        height: 1100,
        realForms: true,
      );

      await _peek(tester, () async {
        expect(_inDialogPreview(find.text(kPlanPreviewUntitled)), findsOne);
        expect(_inDialogPreview(find.text(kPlanPreviewNoVenue)), findsOne);
        expect(_inDialogPreview(find.text('0 of 3 seats taken')), findsOne);
        expect(_inDialogPreview(find.text('Alice A')), findsOneWidget);
        expect(_inDialogPreview(find.text('Organiser')), findsOneWidget);
        // No details yet: nothing drawn for them.
        expect(_inDialogPreview(find.text('Bring snacks')), findsNothing);
      });

      await _fillCreate(tester);
      await _peek(tester, () async {
        expect(_inDialogPreview(find.text('Board games')), findsOneWidget);
        expect(_inDialogPreview(find.text(kPlanPreviewUntitled)), findsNothing);
        expect(_inDialogPreview(find.text('Bring snacks')), findsOneWidget);
        expect(_inDialogPreview(find.text('Library hall')), findsOneWidget);
        expect(_inDialogPreview(find.text(kPlanPreviewNoVenue)), findsNothing);
        expect(_inDialogPreview(find.text(kMeetingPointNote)), findsOne);
      });

      await _tapInForm(tester, planPill('Walk'));
      await _peek(tester, () async {
        expect(
          _inDialogPreview(find.byIcon(Icons.directions_walk)),
          findsOneWidget,
        );
      });

      await _tapInForm(tester, find.byUiTooltip('Pick a date'));
      await _tapInForm(tester, find.byUiTooltip('Pick a time'));
      String label(String tooltip) => tester
          .widget<Text>(
            find
                .descendant(
                  of: find.byUiTooltip(tooltip),
                  matching: find.byType(Text),
                )
                .last,
          )
          .data!;
      expect(label('Pick a time'), contains('9:30'));
      await _peek(tester, () async {
        expect(
          _inDialogPreview(
            find.text(
              '${label('Pick a date')} at ${label('Pick a time')} · 60 min',
            ),
          ),
          findsOneWidget,
        );
      });

      await choosePlan(tester, 'Length', '1 hr 30 min');
      await _peek(tester, () async {
        expect(
          _inDialogPreview(find.textContaining(RegExp(r' · 90 min$'))),
          findsOneWidget,
        );
      });

      await _tapInForm(tester, find.byUiTooltip('More spots'));
      await _peek(tester, () async {
        expect(_inDialogPreview(find.text('0 of 4 seats taken')), findsOne);
      });

      await choosePlan(tester, 'Cost', 'Split evenly');
      await _peek(tester, () async {
        expect(_inDialogPreview(find.text('Cost: Split evenly')), findsOne);
      });

      await choosePlan(tester, 'Chat', 'Open to chat');
      await _peek(tester, () async {
        expect(_inDialogPreview(find.text('Chat: Open to chat')), findsOne);
      });
      expect(rig.server.calls, isEmpty);
    });

    testWidgets('create without a loaded profile: no organiser row', (
      tester,
    ) async {
      final rig = PlansTabletRig();
      await rig.pump(
        tester,
        location: AppRouter.planNewPath,
        realForms: true,
        profile: false,
      );
      await _peek(tester, () async {
        expect(_inDialogPreview(find.text('Organiser')), findsNothing);
        expect(_inDialogPreview(find.text(kPlanPreviewUntitled)), findsOne);
      });
    });

    // The organiser's snapshot keeps both tick bits (brand and subscriber).
    for (final (brand, subscriber) in const [(false, true), (true, false)]) {
      testWidgets('create: the organiser keeps verified=$brand and '
          'subscriptionVerified=$subscriber', (tester) async {
        final rig = PlansTabletRig();
        await rig.pump(
          tester,
          location: AppRouter.planNewPath,
          realForms: true,
          viewer: identity.Profile(
            userId: 'u-alice',
            handle: 'alice',
            displayName: 'Alice A',
            verified: brand,
            subscriptionVerified: subscriber,
          ),
        );
        await _peek(tester, () async {
          final organiser = tester
              .widget<PlanPreview>(
                find.descendant(
                  of: find.byType(Dialog),
                  matching: find.byType(PlanPreview),
                ),
              )
              .beacon
              .organiser;
          expect(organiser.handle, 'alice');
          expect(organiser.verified, brand);
          expect(organiser.subscriptionVerified, subscriber);
        });
      });
    }

    testWidgets('edit: the text, the seats and the status follow, as the '
        'server would store them', (tester) async {
      final rig = PlansTabletRig();
      _organise(rig, accepted: 2);
      await rig.pump(
        tester,
        location: _editPath,
        height: 1100,
        realForms: true,
      );
      await _peek(tester, () async {
        expect(_inDialogPreview(find.text('2 of 3 seats taken')), findsOne);
        expect(_inDialogPreview(find.text('Full')), findsNothing);
        expect(_inDialogPreview(find.text('Orla')), findsOneWidget);
      });

      await tester.enterText(_inForm(_field('Title')), ' Tea at four ');
      await tester.enterText(_inForm(_field('Meeting point')), 'Library');
      await tester.pumpAndSettle();
      await _peek(tester, () async {
        expect(_inDialogPreview(find.text('Tea at four')), findsOneWidget);
        expect(_inDialogPreview(find.text('Library')), findsOneWidget);
      });

      await _tapInForm(tester, find.byUiTooltip('Fewer spots'));
      await _peek(tester, () async {
        expect(_inDialogPreview(find.text('2 of 2 seats taken')), findsOne);
        expect(_inDialogPreview(find.text('Full')), findsOneWidget);
      });
      await _tapInForm(tester, find.byUiTooltip('More spots'));
      await _peek(tester, () async {
        expect(_inDialogPreview(find.text('2 of 3 seats taken')), findsOne);
        expect(_inDialogPreview(find.text('Full')), findsNothing);
      });
      expect(rig.server.calls, ['get']);
    });

    // F28: the edit form's date, time, duration and cost move the preview
    // too, and its when line equals the form's own labels.
    testWidgets('edit: the date, time, duration and cost follow', (
      tester,
    ) async {
      final rig = PlansTabletRig();
      _organise(rig);
      rig.pickDate = (
        context, {
        required initial,
        required first,
        required last,
      }) async => initial.add(const Duration(days: 2));
      rig.pickTime = (context, {required initial}) async =>
          const TimeOfDay(hour: 21, minute: 15);
      await rig.pump(
        tester,
        location: _editPath,
        height: 1100,
        realForms: true,
      );

      await _tapInForm(tester, find.byUiTooltip('Pick a date'));
      await _tapInForm(tester, find.byUiTooltip('Pick a time'));
      String label(String tooltip) => tester
          .widget<Text>(
            find
                .descendant(
                  of: find.byUiTooltip(tooltip),
                  matching: find.byType(Text),
                )
                .last,
          )
          .data!;
      expect(label('Pick a time'), contains('9:15'));
      await _peek(tester, () async {
        expect(
          _inDialogPreview(
            find.text(
              '${label('Pick a date')} at ${label('Pick a time')} · 60 min',
            ),
          ),
          findsOneWidget,
        );
      });

      await choosePlan(tester, 'Length', '2 hr');
      await _peek(tester, () async {
        expect(
          _inDialogPreview(find.textContaining(RegExp(r' · 120 min$'))),
          findsOneWidget,
        );
      });
      await choosePlan(tester, 'Cost', 'Everyone pays their own');
      await _peek(tester, () async {
        expect(
          _inDialogPreview(find.text('Cost: Everyone pays their own')),
          findsOneWidget,
        );
      });
      expect(rig.server.calls, ['get']);
    });
  });

  group('the organiser row in Plan Detail and the preview', () {
    for (final (w, scale) in const <(double, double)>[
      (320, 1),
      (360, 1),
      (360, 2),
      (599, 1),
      (599, 2),
    ]) {
      testWidgets('phone detail at ${w.toInt()} x$scale: the role below '
          'the organiser name', (tester) async {
        final rig = PlansTabletRig();
        await rig.pump(
          tester,
          location: AppRouter.planPath(kBeaconIdA),
          width: w,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        final label = find.text('Organiser');
        expect(
          tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
          isFalse,
        );
        final name = find.text('Orla');
        expect(
          tester.getRect(label).top,
          greaterThanOrEqualTo(tester.getRect(name).bottom),
        );
        expect(tester.getRect(label).left, tester.getRect(name).left);
      });
    }

    testWidgets('the Preview dialog at 2.0: the organiser label gives way, '
        'nothing overflows', (tester) async {
      final rig = PlansTabletRig();
      await rig.pump(
        tester,
        location: AppRouter.planNewPath,
        width: 840,
        height: 1194,
        textScale: 2,
        realForms: true,
      );
      expect(tester.takeException(), isNull);
      await _peek(tester, () async {
        expect(tester.takeException(), isNull);
        final label = _inDialogPreview(find.text('Organiser'));
        expect(label, findsOneWidget);
        final row = find.ancestor(of: label, matching: find.byType(Row)).first;
        expect(
          tester.getRect(label).right,
          lessThanOrEqualTo(tester.getRect(row).right),
        );
      });
    });
  });

  group('the preview is the plan page (hierarchy, weights, meeting point)', () {
    testWidgets('create a plan: the page draws the same summary with the '
        'same styles as its preview', (tester) async {
      final rig = PlansTabletRig();
      await rig.pump(
        tester,
        location: AppRouter.planNewPath,
        height: 1100,
        realForms: true,
      );
      await _fillCreate(tester);

      TextStyle style(Finder f) => tester.widget<Text>(f).style!;
      late final TextStyle previewTitle;
      late final TextStyle previewVenue;
      late final TextStyle previewNote;
      await _peek(tester, () async {
        previewTitle = style(_inDialogPreview(find.text('Board games')));
        previewVenue = style(_inDialogPreview(find.text('Library hall')));
        previewNote = style(_inDialogPreview(find.text(kMeetingPointNote)));
        final previewTop = tester.getTopLeft(
          _inDialogPreview(find.text(kMeetingPointNote)),
        );
        final previewVenueBottom = tester.getBottomLeft(
          _inDialogPreview(find.text('Library hall')),
        );
        expect(
          previewTop.dy,
          previewVenueBottom.dy,
          reason: 'note under venue',
        );
      });

      await tester.tap(find.text('Post plan'));
      await tester.pumpAndSettle();
      final page = find.byType(BeaconScreen);
      expect(page, findsOneWidget);
      Finder inPage(Finder f) => find.descendant(of: page, matching: f);
      expect(inPage(find.byType(PlanSummary)), findsOneWidget);
      expect(style(inPage(find.text('Board games'))), previewTitle);
      expect(style(inPage(find.text('Library hall'))), previewVenue);
      expect(style(inPage(find.text(kMeetingPointNote))), previewNote);
      expect(previewTitle.fontWeight, FontWeight.w800);
    });
  });

  group('the Preview dialog', () {
    for (final w in <double>[600, 744, 839, 840, 1024, 1199]) {
      testWidgets('create at ${w.toInt()}: a D 560 on the content area with '
          'the form as typed', (tester) async {
        final rig = PlansTabletRig();
        await rig.pump(
          tester,
          location: AppRouter.planNewPath,
          width: w,
          height: 1100,
          realForms: true,
        );
        await _fillCreate(tester);
        await _tapInForm(tester, _previewAction);

        expect(find.byType(Dialog), findsOneWidget);
        expect(_inDialogPreview(find.text('Board games')), findsOneWidget);
        expect(_inDialogPreview(find.text('Library hall')), findsOneWidget);
        expect(_inDialogPreview(find.text(kMeetingPointNote)), findsOneWidget);
        expect(_inDialogPreview(find.text('Bring snacks')), findsOneWidget);
        expect(_inDialogPreview(find.text('Alice A')), findsOneWidget);
        final content = w - AppSize.railCompact;
        final rect = openDialogRect(tester);
        expect(
          rect.width,
          lessThanOrEqualTo(
            content - 48 < AppSize.dialogMax ? content - 48 : AppSize.dialogMax,
          ),
        );
        expect(rect.center.dx, closeTo(_contentCentre(w), 1));
        // The preview lines start where the dialog title does.
        expect(
          tester.getTopLeft(_inDialogPreview(find.byType(PlanSummary))).dx,
          closeTo(
            tester
                .getTopLeft(
                  find.descendant(
                    of: find.byType(Dialog),
                    matching: find.text(kPlanPreviewTitle),
                  ),
                )
                .dx,
            1,
          ),
        );

        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(rig.server.calls, isEmpty);
      });
    }

    for (final w in <double>[744, 1024]) {
      testWidgets('edit at ${w.toInt()}: the dialog shows the plan with the '
          'edits', (tester) async {
        final rig = PlansTabletRig();
        await rig.pump(
          tester,
          location: _editPath,
          width: w,
          height: 1100,
          realForms: true,
        );
        await tester.enterText(_inForm(_field('Title')), 'Tea at four');
        await tester.pumpAndSettle();
        await _tapInForm(tester, _previewAction);
        expect(_inDialogPreview(find.text('Tea at four')), findsOneWidget);
        expect(_inDialogPreview(find.text(kMeetingPointNote)), findsOne);
        expect(openDialogRect(tester).center.dx, closeTo(_contentCentre(w), 1));
        expect(rig.server.calls, ['get']);
      });

      testWidgets('edit at ${w.toInt()} while loading and after a failure: '
          'no Preview action and no cancel box', (tester) async {
        final rig = PlansTabletRig();
        final hold = rig.server.holdGet = Completer<void>();
        await rig.pump(tester, location: _editPath, width: w, realForms: true);
        expect(_previewAction, findsNothing);
        expect(_cancelCard, findsNothing);
        hold.complete();
        await tester.pumpAndSettle();
        expect(_previewAction, findsOneWidget);
        expect(_cancelCard, findsOneWidget);

        final failed = PlansTabletRig();
        failed.server.refusals.add(const NetworkException('down'));
        await failed.pump(
          tester,
          location: _editPath,
          width: w,
          realForms: true,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(_previewAction, findsNothing);
        expect(_cancelCard, findsNothing);
      });
    }
  });

  group('beside the form', () {
    Finder card() => find.byType(PlanDraftCard);

    for (final (w, beside) in const <(double, bool)>[
      (360, false),
      (744, false),
      (919, false),
      (920, true),
      (1024, true),
      (1200, true),
      (1440, true),
    ]) {
      testWidgets(
        'New plan at ${w.toInt()}: ${beside ? 'the finished card on the right' : 'no card, Preview after the form'}, and the tips',
        (tester) async {
          final rig = PlansTabletRig();
          await rig.pump(
            tester,
            location: AppRouter.planNewPath,
            width: w,
            height: 1100,
            realForms: true,
          );
          expect(card(), beside ? findsOneWidget : findsNothing);
          expect(_previewAction, findsOneWidget);
          for (final tip in kPlanTips) {
            expect(_inForm(find.text(tip)), findsOneWidget);
          }
          final field = tester.getRect(_inForm(_field('Title')));
          if (beside) {
            expect(
              tester.getRect(card()).left,
              greaterThanOrEqualTo(field.right),
            );
          }
          expect(field.width, lessThanOrEqualTo(AppSize.readableMax));
          expectNoOverflow(tester);
        },
      );
    }

    testWidgets('the card follows the form, and nothing in it can be pressed', (
      tester,
    ) async {
      final rig = PlansTabletRig();
      await rig.pump(
        tester,
        location: AppRouter.planNewPath,
        height: 1100,
        realForms: true,
      );
      Finder onCard(String text) =>
          find.descendant(of: card(), matching: find.text(text));
      expect(onCard(kPlanPreviewUntitled), findsOneWidget);
      expect(onCard('3 spots left'), findsOneWidget);

      await tester.enterText(_inForm(_field('Title')), 'Board games');
      await tester.enterText(_inForm(_field('Meeting point')), 'Library hall');
      await _tapInForm(tester, find.byUiTooltip('More spots'));
      expect(onCard('Board games'), findsOneWidget);
      expect(onCard('Library hall'), findsOneWidget);
      expect(onCard('4 spots left'), findsOneWidget);

      await tester.tap(onCard('Board games'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(rig.uri.path, AppRouter.planNewPath);
      expect(rig.server.calls, isEmpty);
    });

    testWidgets('across 919 and 920 what was typed stays', (tester) async {
      final rig = PlansTabletRig();
      await rig.pump(
        tester,
        location: AppRouter.planNewPath,
        width: 919,
        height: 1100,
        realForms: true,
      );
      await tester.enterText(_inForm(_field('Title')), 'Board games');
      for (final w in const <double>[920, 1300, 700, 390]) {
        await rig.resize(tester, w);
        expect(_inForm(find.text('Board games')), findsWidgets);
        expectNoOverflow(tester);
      }
    });
  });

  group('date and time pickers (T2 deferred them here)', () {
    for (final w in <double>[599, 600, 744, 1024, 1199, 1200, 1440]) {
      final tablet = _tabletWidth(w);
      // D1: the desktop layout centres them on the shell's feed column.
      final desktop = w >= 1200;
      for (final (tooltip, name) in [
        ('Pick a date', 'date'),
        ('Pick a time', 'time'),
      ]) {
        testWidgets('$name at ${w.toInt()}: centred on the '
            '${tablet
                ? 'content area'
                : desktop
                ? 'desktop column'
                : 'window'}', (tester) async {
          final rig = PlansTabletRig();
          await rig.pump(
            tester,
            location: AppRouter.planNewPath,
            width: w,
            height: 1100,
            realForms: true,
          );
          await _tapInForm(tester, find.byUiTooltip(tooltip));
          expect(
            find.byType(name == 'date' ? DatePickerDialog : TimePickerDialog),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
          final rect = openDialogRect(tester);
          expect(
            rect.center.dx,
            closeTo(
              tablet
                  ? _contentCentre(w)
                  : desktop
                  ? ShellGeometry.desktopColumnFor(
                      Size(w, 1100),
                      EdgeInsets.zero,
                      master: false,
                      side: false,
                      wide: true,
                      railWidth: tester
                          .getSize(find.byType(NavigationRail))
                          .width,
                    ).center.dx
                  : w / 2,
              1,
            ),
          );
          if (tablet) {
            // Inside the content area, 24 dp off its edges at least.
            expect(
              rect.left,
              greaterThanOrEqualTo(AppSize.railCompact + 24 - 1),
            );
            expect(rect.right, lessThanOrEqualTo(w - 24 + 1));
          }
          // Cancel keeps the start as it was.
          final before = tester
              .widget<Text>(
                find
                    .descendant(
                      of: find.byUiTooltip(tooltip),
                      matching: find.byType(Text),
                    )
                    .last,
              )
              .data;
          await tester.tap(find.text('Cancel').last);
          await tester.pumpAndSettle();
          expect(find.byType(Dialog), findsNothing);
          expect(
            tester
                .widget<Text>(
                  find
                      .descendant(
                        of: find.byUiTooltip(tooltip),
                        matching: find.byType(Text),
                      )
                      .last,
                )
                .data,
            before,
          );
        });
      }
    }

    testWidgets('a date picked in the content-area dialog reaches the form', (
      tester,
    ) async {
      final rig = PlansTabletRig();
      await rig.pump(
        tester,
        location: AppRouter.planNewPath,
        height: 1100,
        realForms: true,
      );
      final start = DateTime.now().add(const Duration(hours: 1));
      await _tapInForm(tester, find.byUiTooltip('Pick a date'));
      // Switch to typing the date and pick the day after the default start.
      await tester.tap(find.byIcon(Icons.edit_outlined).last);
      await tester.pumpAndSettle();
      final next = DateTime(start.year, start.month, start.day + 1);
      await tester.enterText(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        ),
        '${next.month}/${next.day}/${next.year}',
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(
              find
                  .descendant(
                    of: find.byUiTooltip('Pick a date'),
                    matching: find.byType(Text),
                  )
                  .last,
            )
            .data,
        formatScheduledDate(next),
      );

      await _peek(tester, () async {
        expect(
          _inDialogPreview(find.textContaining(formatScheduledDate(next))),
          findsOneWidget,
        );
      });
    });
  });

  group('the plan page\'s dialogs and menu on the tablet layout', () {
    for (final w in <double>[700, 1024]) {
      testWidgets('at ${w.toInt()} the Cancel plan confirm is a D 280-400 on '
          'the content area', (tester) async {
        final rig = PlansTabletRig();
        _organise(rig);
        await rig.pump(
          tester,
          location: AppRouter.planPath(kBeaconIdA),
          width: w,
          height: 1000,
        );
        await _tapInForm(
          tester,
          find.widgetWithText(AppPillButton, 'Cancel plan'),
        );
        expect(find.text('Cancel this plan?'), findsOneWidget);
        final rect = openDialogRect(tester);
        expect(rect.width, inInclusiveRange(280, 400));
        expect(rect.center.dx, closeTo(_contentCentre(w), 1));
        await tester.tap(find.text('Keep'));
        await tester.pumpAndSettle();
        expect(rig.count('cancel'), 0);
      });

      for (final (location, title) in [
        (AppRouter.planNewPath, 'Discard this plan?'),
        (AppRouter.planEditPath(kBeaconIdA), 'Discard your changes?'),
      ]) {
        testWidgets('at ${w.toInt()} "$title" is a D 280-400 on the content '
            'area', (tester) async {
          final rig = PlansTabletRig();
          await rig.pump(
            tester,
            location: location,
            width: w,
            height: 1000,
            realForms: true,
          );
          await tester.enterText(
            _inForm(find.byType(TextField)).first,
            'Changed',
          );
          await tester.pumpAndSettle();
          await tester.tap(_inForm(find.byTooltip('Close')));
          await tester.pumpAndSettle();
          expect(find.text(title), findsOneWidget);
          final rect = openDialogRect(tester);
          expect(rect.width, inInclusiveRange(280, 400));
          expect(rect.center.dx, closeTo(_contentCentre(w), 1));
        });
      }
    }

    for (final w in <double>[834, 1024]) {
      testWidgets('at ${w.toInt()} Plan options stays an anchored menu', (
        tester,
      ) async {
        final rig = PlansTabletRig();
        await rig.pump(
          tester,
          location: AppRouter.planPath(kBeaconIdA),
          width: w,
          flags: {...kPlansTabletFlags, kFeatureMessaging, kFeatureReports},
        );
        final button = find.byUiTooltip('Plan options');
        expect(button, findsOneWidget);
        expect(
          find.ancestor(
            of: button,
            matching: find.byType(PopupMenuButton<String>),
          ),
          findsOneWidget,
        );
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('Report plan'), findsOneWidget);
        expect(find.byType(Dialog), findsNothing);
        expect(find.byType(BottomSheet), findsNothing);
        // Anchored: the menu opens at the button, not centred.
        final menu = tester.getRect(
          find
              .ancestor(
                of: find.text('Report plan'),
                matching: find.byType(Material),
              )
              .first,
        );
        expect((menu.top - tester.getRect(button).top).abs(), lessThan(100));
      });
    }
  });

  group('beacons off (the router sends these routes to /plans; should one '
      'show anyway)', () {
    final off = {...kPlansTabletFlags}..remove(kFeatureBeacons);
    for (final location in [AppRouter.planNewPath, _editPath]) {
      testWidgets('$location at 1024: no context pane and no preview', (
        tester,
      ) async {
        final rig = PlansTabletRig();
        await rig.pump(tester, location: location, flags: off, realForms: true);
        expect(tester.takeException(), isNull);
        expect(find.byType(PlanPreview), findsNothing);
      });
    }
  });

  group('RTL and focus', () {
    testWidgets('band B in RTL: no pane, the form beside the rail on the '
        'right, the tips marks at the start', (tester) async {
      final rig = PlansTabletRig();
      await rig.pump(
        tester,
        location: AppRouter.planNewPath,
        textDirection: TextDirection.rtl,
        realForms: true,
      );
      expect(tester.takeException(), isNull);
      final page = tester.getRect(_formPage());
      final rail = tester.getRect(find.byKey(const ValueKey('tablet-rail')));
      expect(rail.right, 1024);
      expect(page.right, rail.left);
      expect(page.left, 0);
      // The tips' check marks sit at the start (right) of each line.
      final tip = _inForm(find.text(kPlanTips.first));
      final mark = find.descendant(
        of: find.ancestor(of: tip, matching: find.byType(Row)).first,
        matching: find.byIcon(Icons.check_circle_outline),
      );
      expect(tester.getRect(mark).left, greaterThan(tester.getRect(tip).right));
    });

    for (final w in <double>[744, 1024]) {
      testWidgets('at ${w.toInt()}: Close, then the first field', (
        tester,
      ) async {
        final rig = PlansTabletRig();
        await rig.pump(
          tester,
          location: AppRouter.planNewPath,
          width: w,
          realForms: true,
        );
        bool focused(Finder f) => Focus.of(tester.element(f)).hasPrimaryFocus;
        final close = _inForm(find.byIcon(Icons.close));
        Focus.of(tester.element(close)).requestFocus();
        await tester.pump();
        expect(focused(close), isTrue);
        // Post plan is disabled until the form is valid: it takes no focus.
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final title = tester.widget<EditableText>(
          find.descendant(
            of: _field('Title'),
            matching: find.byType(EditableText),
          ),
        );
        expect(title.focusNode.hasFocus, isTrue);
      });
    }
  });

  group('tablet matrix', () {
    for (final (name, location) in [
      ('PlanCreate', AppRouter.planNewPath),
      ('PlanEdit', AppRouter.planEditPath(kBeaconIdA)),
    ]) {
      forEachThemeAndWidth(
        '$name: no overflow, the rail pinned at 0',
        (tester, env) async {
          final rig = PlansTabletRig();
          await rig.pump(
            tester,
            location: location,
            width: env.size.width,
            height: env.size.height,
            textScale: env.textScale,
            brightness: env.brightness,
            realForms: true,
          );
          expect(tester.takeException(), isNull);
          expect(
            tester.getRect(find.byKey(const ValueKey('tablet-rail'))).left,
            0,
          );
          expectTabletPanes(tester, _formPage(), env.size.width);
          expect(_previewAction, findsOneWidget);
          expect(
            location == AppRouter.planNewPath ? _tips : _cancelCard,
            findsOneWidget,
          );
          expect(
            ShellGeometry.maybeOf(tester.element(_formPage()))?.tablet,
            isTrue,
          );
        },
        widths: kTabletMatrixWidths,
        textScales: kTabletTextScales,
        heights: kTabletHeights,
      );
    }
  });
}
