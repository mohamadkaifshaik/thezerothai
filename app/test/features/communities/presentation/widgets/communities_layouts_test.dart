import 'dart:io';
import 'dart:ui' as ui;

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/communities/presentation/widgets/communities_phone.dart';
import 'package:dzeroth/features/communities/presentation/widgets/moderation_log_about.dart';
import 'package:dzeroth/features/communities/presentation/widgets/moderation_log_row.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/layout/app_back_header.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_navy_hero.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_tile_icon.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_side_column.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/helpers/app_fonts.dart';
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
        testWidgets('the look: joined cards on phones, tabbed rows with '
            'Joined pills at wider widths', (tester) async {
          await _open(tester, _pages['communities']!, size);
          expect(find.byTooltip('Back'), phone ? findsOneWidget : findsNothing);
          final row = find.byKey(const ValueKey('mine-$kRigCommunityId'));
          if (phone) {
            expect(tester.widget(row), isA<JoinedCommunityCard>());
            expect(tester.getSize(row), const Size(170, 139));
            expect(find.text('EXPLORE'), findsOneWidget);
            return;
          }
          final tile = tester.getSize(
            find.descendant(of: row, matching: find.byType(AppTileIcon)),
          );
          expect(tile, const Size.square(64));
          expect(
            find.descendant(of: row, matching: find.byType(AppPillButton)),
            findsOneWidget,
          );
          expect(
            find.descendant(of: row, matching: find.text('Joined')),
            findsOneWidget,
          );
        });

        testWidgets('Create opens the form; a row opens the community; '
            'Explore lists the directory', (tester) async {
          final rig = await _open(tester, _pages['communities']!, size);
          await tester.tap(
            phone
                ? find.byType(CreateCommunityCard)
                : find.byTooltip('Create a community'),
          );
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
          await showExploreTab(tester);
          expect(find.byKey(const ValueKey('explore-78')), findsOneWidget);
        });
      });

      group('Community', () {
        testWidgets("the look: the List page's navy hero on a phone; from "
            '600 dp the bar and the navy hero card', (tester) async {
          await _open(tester, _pages['community']!, size);
          expect(
            find.byType(AppNavyHero),
            phone ? findsOneWidget : findsNothing,
          );
          expect(
            find.byType(AppNavyHeroCard),
            phone ? findsNothing : findsOneWidget,
          );
          expect(
            find.widgetWithText(AppBackHeader, 'Community'),
            phone ? findsNothing : findsOneWidget,
          );
          expect(find.text('COMMUNITY'), phone ? findsNothing : findsOneWidget);
          if (phone) {
            final name = tester.widget<Text>(find.text('Chess club'));
            expect(name.style?.fontSize, 26);
          } else {
            // The last word in teal, as the List hero's title.
            expect(find.byType(NavyHeroDisplayTitle), findsOneWidget);
          }
          expect(find.byTooltip('Back'), findsOneWidget);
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
          // The desktop's side column lists the rules too.
          expect(
            find.text('Be kind'),
            desktop ? findsNWidgets(2) : findsOneWidget,
          );
          await _tapTab(tester, 'Posts');
          await tester.tap(find.text('5 Members', findRichText: true));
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
            // On a phone the log is in the hero's options menu.
            if (find.text('Moderation log').evaluate().isEmpty) {
              await tester.tap(find.byTooltip('Community options'));
              await tester.pumpAndSettle();
            }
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
        testWidgets('Preview from 600 dp; Add a rule adds a rule at every '
            'width', (tester) async {
          await _open(tester, _pages['create']!, size);
          // The desktop's preview is the side column's, live beside the form.
          expect(
            find.widgetWithText(AppPillButton, 'Preview'),
            phone || desktop ? findsNothing : findsOneWidget,
          );
          final add = find.widgetWithText(AppPillButton, 'Add a rule');
          expect(tester.widget<AppPillButton>(add).compact, !phone);
          await tester.ensureVisible(add);
          await tester.tap(add);
          await tester.pumpAndSettle();
          expect(createFormField('Rule 1 title'), findsOneWidget);
          if (desktop) {
            await tester.enterText(createFormField('Name'), 'Go club');
            await tester.pump();
            expect(
              find.descendant(
                of: find.byType(AppSideColumn),
                matching: find.text('Go club'),
              ),
              findsOneWidget,
            );
          } else if (!phone) {
            await tester.enterText(createFormField('Name'), 'Go club');
            await tester.tap(find.widgetWithText(AppPillButton, 'Preview'));
            await tester.pumpAndSettle();
            expect(
              find.descendant(
                of: find.byType(Dialog),
                matching: find.text('Go club'),
              ),
              findsOneWidget,
            );
          }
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
