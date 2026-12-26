import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/communities/presentation/widgets/community_side_boxes.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/layout/app_side_column.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/rigs/communities_tablet_rig.dart';

// The desktop mocks' side boxes of the Community pages: the page lends them
// to the shell's side column (`ShellSideColumn`); without a page's boxes the
// global column stays, and phone and tablet draw nothing there.

const _sizes = <String, Size>{
  'phone': Size(390, 844),
  'tablet': Size(1024, 768),
  'desktop': Size(1440, 900),
};

Future<CommunitiesTabletRig> _open(
  WidgetTester tester,
  String location,
  Size size, {
  Set<String>? flags,
}) async {
  final rig = CommunitiesTabletRig();
  rig.server.viewerRole = pb.CommunityRole.COMMUNITY_ROLE_MODERATOR;
  await rig.pump(
    tester,
    location: location,
    width: size.width,
    height: size.height,
    flags: flags ?? kCommunitiesTabletFlags,
  );
  return rig;
}

Finder _inColumn(Finder f) =>
    find.descendant(of: find.byType(AppSideColumn), matching: f);

void main() {
  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    group('$name (${size.width.toInt()} dp)', () {
      testWidgets(
        'Community: Rules and Moderators beside the page from 1024 dp',
        (tester) async {
          await _open(tester, AppRouter.communityPath(kRigCommunityId), size);
          final beside = size.width >= 1024;
          expect(
            find.byType(CommunitySideBoxes),
            beside ? findsOneWidget : findsNothing,
          );
          if (beside) {
            expect(_inColumn(find.text('Rules')), findsOneWidget);
            expect(_inColumn(find.text('Moderators')), findsOneWidget);
            // The page's boxes replace the global column's cards.
            expect(_inColumn(find.text('Talked about today')), findsNothing);
            expect(
              _inColumn(find.text('Settings')),
              size.width >= 1200 ? findsOneWidget : findsNothing,
            );
          }
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets('Manage: what waits, the moderators and the rules beside '
          'the page from 1024 dp', (tester) async {
        await _open(
          tester,
          AppRouter.communityMembersPath(kRigCommunityId),
          size,
        );
        final beside = size.width >= 1024;
        for (final box in ['Moderators', 'Rules']) {
          expect(
            _inColumn(find.text(box)),
            beside ? findsOneWidget : findsNothing,
          );
        }
        // Nothing can wait in a public community without approval.
        expect(find.text('Waiting for you'), findsNothing);
      });
    });
  }

  testWidgets('a page that lends nothing keeps the global column (Home)', (
    tester,
  ) async {
    await _open(tester, AppRouter.homePath, _sizes['desktop']!);
    expect(find.byType(AppSideColumn), findsOneWidget);
    expect(find.byType(CommunitySideBoxes), findsNothing);
    expect(_inColumn(find.text('Talked about today')), findsOneWidget);
  });

  testWidgets('leaving the page gives the global column back', (tester) async {
    final rig = await _open(
      tester,
      AppRouter.communityPath(kRigCommunityId),
      _sizes['desktop']!,
    );
    expect(find.byType(CommunitySideBoxes), findsOneWidget);
    rig.router.go(AppRouter.homePath);
    await tester.pumpAndSettle();
    expect(find.byType(CommunitySideBoxes), findsNothing);
    expect(_inColumn(find.text('Talked about today')), findsOneWidget);
  });
}
