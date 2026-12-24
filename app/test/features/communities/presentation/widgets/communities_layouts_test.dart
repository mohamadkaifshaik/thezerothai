import 'dart:io';
import 'dart:ui' as ui;

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/communities/presentation/widgets/moderation_log_about.dart';
import 'package:dzeroth/features/communities/presentation/widgets/moderation_log_row.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/display/app_scene.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_page_cover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/helpers/app_fonts.dart';
import '../../../../support/helpers/ui_tooltip_finder.dart';
import '../../../../support/rigs/communities_tablet_rig.dart';

// Communities, Community, CommunityMembers, ModLog and CreateCommunity from
// the dzeroth-mobile, tablet and desktop mocks: one feature, the same rows
// and actions, three looks. The phone keeps the cover band, a Back button and
// the 52 dp tiles; from 600 dp the page has the bar and the navy hero, no
// Back on the directory (the rail is the way out) and the 64 dp tiles; the
// desktop's log leads with "About this log" (its mock's side box).

const _screenshots = bool.fromEnvironment('COMMUNITIES_SCREENSHOTS');

Future<void> _capture(WidgetTester tester, String name) async {
  if (!_screenshots) return;
  await tester.runAsync(() async {
    final image = await captureImage(tester.element(find.byType(MaterialApp)));
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/artifacts/communities/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

const _sizes = <String, Size>{
  'phone': Size(390, 844),
  'tablet band A': Size(744, 1133),
  'tablet': Size(1024, 768),
  'desktop': Size(1440, 900),
};

final _pages = <String, String>{
  'communities': AppRouter.communitiesPath,
  'community': AppRouter.communityPath(kRigCommunityId),
  'members': AppRouter.communityMembersPath(kRigCommunityId),
  'log': AppRouter.communityModerationLogPath(kRigCommunityId),
  'create': AppRouter.communityNewPath,
};

/// A rig on [location] as a moderator, so every page shows all it has.
Future<CommunitiesTabletRig> _open(
  WidgetTester tester,
  String location,
  Size size, {
  double textScale = 1,
  Brightness brightness = Brightness.light,
}) async {
  final rig = CommunitiesTabletRig();
  rig.server.viewerRole = pb.CommunityRole.COMMUNITY_ROLE_MODERATOR;
  await rig.pump(
    tester,
    location: location,
    width: size.width,
    height: size.height,
    textScale: textScale,
    brightness: brightness,
  );
  return rig;
}

Future<void> _tapTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).first);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    if (_screenshots) await loadAppFonts();
  });

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    final phone = size.width < 600;
    final desktop = size.width >= 1200;

    group('$name (${size.width.toInt()} dp)', () {
      group('Communities', () {
        testWidgets('the look: Back on a phone, one card per joined community '
            'with its drawing', (tester) async {
          await _open(tester, _pages['communities']!, size);
          expect(find.byTooltip('Back'), phone ? findsOneWidget : findsNothing);
          final card = find.byKey(const ValueKey('mine-$kRigCommunityId'));
          expect(tester.getSize(card).width, 156);
          expect(
            find.descendant(of: card, matching: find.byType(AppScene)),
            findsOneWidget,
          );
          expect(
            find.descendant(of: card, matching: find.text('5 members')),
            findsOneWidget,
          );
        });

        testWidgets('Create opens the form; a row opens the community; '
            'the directory is under them', (tester) async {
          final rig = await _open(tester, _pages['communities']!, size);
          await tester.tap(find.text('Create'));
          await tester.pumpAndSettle();
          expect(rig.uri.path, AppRouter.communityNewPath);
          rig.router.pop();
          await tester.pumpAndSettle();
          await tester.tap(
            find.descendant(
              of: find.byKey(const ValueKey('mine-$kRigCommunityId')),
              matching: find.text('Chess club'),
            ),
          );
          await tester.pumpAndSettle();
          expect(rig.uri.path, AppRouter.communityPath(kRigCommunityId));
          rig.router.pop();
          await tester.pumpAndSettle();
          await showDirectory(tester);
          expect(find.byKey(const ValueKey('community-78')), findsOneWidget);
        });
      });

      group('Community', () {
        testWidgets('the look: the drawing with Back on it, then the name, as '
            'on a List', (tester) async {
          await _open(tester, _pages['community']!, size);
          final cover = tester.getRect(find.byType(AppPageCover));
          expect(cover.height, phone ? 110 : 130);
          expect(
            cover.contains(tester.getCenter(find.byUiTooltip('Back'))),
            isTrue,
          );
          expect(
            tester.getTopLeft(find.text('Chess club')).dy,
            greaterThan(cover.bottom),
          );
        });

        testWidgets('the members count opens the members; Joined asks before '
            'leaving; Pin to Home pins; About has the rules', (tester) async {
          final rig = await _open(tester, _pages['community']!, size);
          await tester.tap(find.text('Joined'));
          await tester.pumpAndSettle();
          expect(find.text('Leave Chess club?'), findsOneWidget);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Pin to Home'));
          await tester.pumpAndSettle();
          expect(rig.pinCalls, 1);
          await _tapTab(tester, 'About');
          // The side column lists the rules too.
          expect(
            find.text('Be kind'),
            size.width >= 1024 ? findsNWidgets(2) : findsOneWidget,
          );
          await _tapTab(tester, 'Posts');
          await tester.tap(find.text('5 members, public', findRichText: true));
          await tester.pumpAndSettle();
          expect(rig.uri.path, AppRouter.communityMembersPath(kRigCommunityId));
        });
      });

      group('CommunityMembers', () {
        testWidgets('a moderator can open the moderation log', (tester) async {
          final rig = await _open(tester, _pages['members']!, size);
          expect(find.text('Members'), findsWidgets);
          expect(
            find.text(phone ? 'MODERATORS' : 'Moderators'),
            findsOneWidget,
          );
          expect(find.text('Olivia'), findsOneWidget);
          expect(rig.server.count('log:'), 0);
          await tester.tap(
            find.text(phone ? 'Moderation log' : 'View moderation log'),
          );
          await tester.pumpAndSettle();
          expect(
            rig.uri.path,
            phone
                ? AppRouter.communityMembersPath(kRigCommunityId)
                : AppRouter.communityModerationLogPath(kRigCommunityId),
          );
          expect(rig.server.count('log:'), 1);
          if (phone) {
            expect(
              find.textContaining('Owners and moderators can see this log'),
              findsOneWidget,
            );
            expect(find.text('Olivia'), findsNothing);
            expect(find.byType(ModerationLogRow), findsNWidgets(3));
            await tester.tap(find.text('Members'));
            await tester.pumpAndSettle();
            expect(find.text('Olivia'), findsOneWidget);
          }
        });

        if (phone) {
          testWidgets('the community log shortcut selects the inline log', (
            tester,
          ) async {
            final rig = await _open(tester, _pages['community']!, size);
            await tester.tap(find.byTooltip('Community options'));
            await tester.pumpAndSettle();
            await tester.tap(find.bySemanticsLabel('Moderation log'));
            await tester.pumpAndSettle();
            expect(rig.uri.path, _pages['members']);
            expect(rig.uri.queryParameters['tab'], 'moderation-log');
            expect(find.byType(ModerationLogRow), findsNWidgets(3));
            expect(rig.server.count('log:'), 1);
            await tester.tap(find.text('Members'));
            await tester.pumpAndSettle();
            expect(find.text('Olivia'), findsOneWidget);
          });
        }

        testWidgets('a member has no log link', (tester) async {
          final rig = CommunitiesTabletRig();
          await rig.pump(
            tester,
            location: _pages['members']!,
            width: size.width,
            height: size.height,
          );
          expect(find.text('View moderation log'), findsNothing);
          expect(find.text('Moderation log'), findsNothing);
        });
      });

      group('ModLog', () {
        testWidgets('About this log leads the log on desktop only', (
          tester,
        ) async {
          await _open(tester, _pages['log']!, size);
          expect(find.text('Moderation log'), findsOneWidget);
          expect(find.textContaining('@member1'), findsWidgets);
          expect(
            find.byType(ModerationLogAbout),
            desktop ? findsOneWidget : findsNothing,
          );
        });
      });

      group('CreateCommunity', () {
        testWidgets('the rules open over the form, a page on a phone and a '
            'dialog elsewhere', (tester) async {
          await _open(tester, _pages['create']!, size);
          final rules = find.byKey(const ValueKey('community-rules'));
          await tester.ensureVisible(rules);
          await tester.tap(rules);
          await tester.pumpAndSettle();
          expect(find.byType(Dialog), phone ? findsNothing : findsOneWidget);
          await tester.enterText(createFormField('Rule 1 title'), 'Be kind');
          await tester.tap(find.text('Done'));
          await tester.pumpAndSettle();
          expect(
            find.descendant(of: rules, matching: find.text('1')),
            findsOneWidget,
          );
        });
      });

      if (phone) {
        for (final MapEntry(key: page, value: path) in _pages.entries) {
          testWidgets('$page at text scale 2.0: nothing overflows', (
            tester,
          ) async {
            await _open(tester, path, size, textScale: 2);
            expect(tester.takeException(), isNull);
          });
        }
      }
    });
  }

  group('screenshots', () {
    for (final brightness in Brightness.values) {
      for (final MapEntry(key: name, value: size) in _sizes.entries) {
        for (final MapEntry(key: page, value: path) in _pages.entries) {
          testWidgets('$page $name ${brightness.name}', (tester) async {
            await _open(tester, path, size, brightness: brightness);
            await _capture(tester, '$page-$name-${brightness.name}');
          }, skip: !_screenshots);
        }
      }
    }
  });
}
