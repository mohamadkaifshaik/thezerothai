import 'dart:async';

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/widgets/layout/responsive_scaffold.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rigs/communities_tablet_rig.dart';
import '../../../support/rigs/lists_tablet_rig.dart';
import '../../../support/rigs/plans_tablet_rig.dart';
import '../../../support/rigs/profile_tablet_rig.dart';

// The phone's floating button follows the page (final polish 6a): Plans
// starts a plan, and a community posts there. Lists has an inline New List button.
// The Communities directory has a Create card. A profile, a community's members and the create
// form have none. Home's New post and Messages' New message are covered by
// main_shell_layout_test and conversations_screen_test. Each page runs
// through the real MainShell in its real ShellRoute, at 390 dp.

const _phone = 390.0;

String? _fabTooltip(WidgetTester tester) {
  final fab = find.descendant(
    of: find.byType(ResponsiveScaffold),
    matching: find.byType(FloatingActionButton),
  );
  if (fab.evaluate().isEmpty) return null;
  return tester.widget<FloatingActionButton>(fab.first).tooltip;
}

void main() {
  testWidgets('Plans: New plan, which opens the form', (tester) async {
    final rig = PlansTabletRig();
    await rig.pump(tester, width: _phone);

    expect(_fabTooltip(tester), 'New plan');
    // The header leaves its own New plan out on a phone.
    expect(find.byTooltip('New plan'), findsOneWidget);

    await tester.tap(find.byTooltip('New plan'));
    await tester.pumpAndSettle();
    expect(find.text('New plan stub'), findsOneWidget);
  });

  testWidgets('Lists: Create a new List', (tester) async {
    final rig = ListsTabletRig();
    await rig.pump(tester, width: _phone);

    expect(_fabTooltip(tester), isNull);
    expect(find.text('New List'), findsOneWidget);
    expect(find.byTooltip('Create a new List'), findsOneWidget);
  });

  testWidgets('Communities: Create is available in the page', (tester) async {
    final rig = CommunitiesTabletRig();
    await rig.pump(tester, width: _phone);

    expect(_fabTooltip(tester), isNull);
    expect(find.text('Create a community'), findsOneWidget);
  });

  testWidgets('a community: Post in that community', (tester) async {
    final rig = CommunitiesTabletRig();
    await rig.pump(
      tester,
      location: AppRouter.communityPath(kRigCommunityId),
      width: _phone,
    );

    expect(_fabTooltip(tester), startsWith('Post in '));
  });

  for (final (name, location) in [
    ('members', AppRouter.communityMembersPath(kRigCommunityId)),
    ('create', AppRouter.communityNewPath),
  ]) {
    testWidgets('a community sub-page ($name): none', (tester) async {
      final rig = CommunitiesTabletRig();
      await rig.pump(tester, location: location, width: _phone);

      expect(_fabTooltip(tester), isNull);
    });
  }

  // Every route under a community: its own button or none, never the list's
  // "Create a community", however the page was reached.
  testWidgets('each page of a community stack has its own button', (
    tester,
  ) async {
    final rig = CommunitiesTabletRig();
    await rig.pump(tester, width: _phone);
    expect(_fabTooltip(tester), isNull);

    unawaited(rig.router.push(AppRouter.communityPath(kRigCommunityId)));
    await tester.pumpAndSettle();
    expect(_fabTooltip(tester), startsWith('Post in '));

    unawaited(rig.router.push(AppRouter.communityMembersPath(kRigCommunityId)));
    await tester.pumpAndSettle();
    expect(_fabTooltip(tester), isNull);

    rig.router.pop();
    await tester.pumpAndSettle();
    expect(_fabTooltip(tester), startsWith('Post in '));

    unawaited(
      rig.router.push(AppRouter.communityModerationLogPath(kRigCommunityId)),
    );
    await tester.pumpAndSettle();
    expect(_fabTooltip(tester), isNull);

    rig.router.go(AppRouter.communityNewPath);
    await tester.pumpAndSettle();
    expect(_fabTooltip(tester), isNull);
  });

  testWidgets('the moderation log has no button', (tester) async {
    final rig = CommunitiesTabletRig();
    await rig.pump(
      tester,
      location: AppRouter.communityModerationLogPath(kRigCommunityId),
      width: _phone,
    );

    expect(_fabTooltip(tester), isNull);
  });

  testWidgets('a profile: none', (tester) async {
    final rig = ProfileTabletRig();
    await rig.pump(tester, width: _phone);

    expect(_fabTooltip(tester), isNull);
  });

  testWidgets('from 600 dp there is no floating button (the rail posts)', (
    tester,
  ) async {
    final rig = PlansTabletRig();
    await rig.pump(tester, width: 1024);

    expect(_fabTooltip(tester), isNull);
  });
}
