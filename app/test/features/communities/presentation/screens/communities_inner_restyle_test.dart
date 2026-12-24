import 'dart:async';

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_facepile.dart';
import 'package:dzeroth/features/graph/presentation/widgets/user_list_row.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_card.dart';
import 'package:dzeroth/shared/widgets/primitives/feedback/app_skeleton.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_status_pill.dart';
import 'package:dzeroth/shared/widgets/primitives/inputs/app_text_field.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dzeroth/shared/widgets/primitives/layout/app_page_cover.dart';

import '../../../../support/helpers/ui_tooltip_finder.dart';
import '../../../../support/fakes/failing_image_cache.dart';
import '../../../../support/rigs/communities_tablet_rig.dart';

/// R10b: the four inner screens match the mobile designs
/// (Community, CommunityMembers, CreateCommunity, ModLog). These pin the
/// anatomy: what is present, in what order, at what size and in which type
/// token, at the widths where the layout differs, in RTL and at 2.0.

final _community = AppRouter.communityPath(kRigCommunityId);
final _members = AppRouter.communityMembersPath(kRigCommunityId);
final _log = AppRouter.communityModerationLogPath(kRigCommunityId);

const _widths = <double>[360, 600, 840, 1024, 1440];

final _members5 = find.text('5 members, public', findRichText: true);

Finder _inPage(Finder f) => inCommunitiesPage(f);

/// The style the text is drawn in (inherited parts merged in).
TextStyle _styleOf(WidgetTester tester, Finder f) =>
    (tester.renderObject<RenderParagraph>(f).text as TextSpan).style!;

void main() {
  group('Community: the drawing and the header', () {
    for (final w in _widths) {
      testWidgets('$w: Back on the drawing; then the name, description, '
          'members and the buttons; the tabs come under them', (tester) async {
        final rig = CommunitiesTabletRig();
        await rig.pump(tester, location: _community, width: w);
        final cover = tester.getRect(find.byType(AppPageCover));
        final back = tester.getRect(find.byUiTooltip('Back'));
        expect(cover.contains(back.center), isTrue);
        final parts = [
          _inPage(find.text('Chess club')),
          _inPage(find.text('Openings, endgames and puzzles')),
          _inPage(_members5),
          _inPage(find.text('Joined')),
          _inPage(find.text('Posts')).first,
        ];
        var top = cover.bottom;
        for (final part in parts) {
          final rect = tester.getRect(part);
          expect(rect.top, greaterThanOrEqualTo(top));
          top = rect.bottom;
        }
      });
    }

    for (final w in <double>[360, 1024]) {
      testWidgets('$w: a photo sits before the name; none without one', (
        tester,
      ) async {
        useFailingImageCache();
        final photo = find.byKey(const ValueKey('community-header-photo'));
        final rig = CommunitiesTabletRig();
        await rig.pump(tester, location: _community, width: w);
        expect(photo, findsNothing);

        final withPhoto = CommunitiesTabletRig()
          ..server.avatarUrl = 'https://cdn.test/m/77.webp';
        await withPhoto.pump(tester, location: _community, width: w);
        final box = tester.getRect(photo);
        expect(box.size, const Size.square(52));
        expect(
          box.right,
          lessThan(tester.getRect(_inPage(find.text('Chess club'))).left),
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a long description stands whole', (tester) async {
      final rig = CommunitiesTabletRig();
      rig.server.description = 'Long ' * 30;
      await rig.pump(tester, location: _community, width: 360);
      final text = _inPage(find.textContaining('Long Long'));
      expect(tester.widget<Text>(text).maxLines, isNull);
      expect(tester.takeException(), isNull);
    });

    for (final w in _widths) {
      testWidgets('$w: the three most recently joined members are a '
          'facepile, a quarter overlapped, the first on top, before the '
          'count', (tester) async {
        final rig = CommunitiesTabletRig();
        await rig.pump(tester, location: _community, width: w);
        expect(rig.server.calls, contains(contains('members:')));
        final pile = _inPage(find.byType(AppFacepile));
        expect(pile, findsOneWidget);
        final faces = find.descendant(
          of: pile,
          matching: find.byType(AppAvatar),
        );
        expect(faces, findsNWidgets(3));
        final size = tester.getSize(pile).height;
        final first = tester.getRect(
          find.descendant(
            of: pile,
            matching: find.byKey(const ValueKey('app-facepile-0')),
          ),
        );
        final second = tester.getRect(
          find.descendant(
            of: pile,
            matching: find.byKey(const ValueKey('app-facepile-1')),
          ),
        );
        expect(second.left - first.left, size * 0.75);
        // Paint order: the first is the Stack's last child.
        final stack = tester.widget<Stack>(
          find.descendant(of: pile, matching: find.byType(Stack)).first,
        );
        expect(stack.children.last.key, const ValueKey('app-facepile-0'));
        final count = tester.getRect(_inPage(_members5));
        expect(tester.getRect(pile).right, lessThan(count.left));
        // Decoration: the count speaks.
        expect(
          find.descendant(of: pile, matching: find.byType(ExcludeSemantics)),
          findsWidgets,
        );
      });
    }

    testWidgets('RTL at 360: the name starts at the '
        'right, the facepile leads the members at the right', (tester) async {
      final rig = CommunitiesTabletRig();
      await rig.pump(
        tester,
        location: _community,
        width: 360,
        textDirection: TextDirection.rtl,
      );
      final name = tester.getRect(_inPage(find.text('Chess club')));
      expect(name.right, greaterThan(300));
      final pile = tester.getRect(_inPage(find.byType(AppFacepile)));
      final count = tester.getRect(_inPage(_members5));
      expect(pile.left, greaterThan(count.left));
    });

    for (final w in <double>[320, 360, 600]) {
      testWidgets('$w x2.0: nothing overflows and Joined keeps its label', (
        tester,
      ) async {
        final rig = CommunitiesTabletRig();
        await rig.pump(
          tester,
          location: _community,
          width: w,
          height: 900,
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
        expect(_inPage(find.text('Joined')), findsOneWidget);
        expect(_inPage(find.text('Chess club')), findsOneWidget);
      });
    }

    for (final w in <double>[360, 599]) {
      testWidgets('$w with a 44 dp status bar: the drawing runs behind it, its '
          'buttons do not', (tester) async {
        addTearDown(tester.view.reset);
        tester.view.padding = const FakeViewPadding(top: 44);
        tester.view.viewPadding = const FakeViewPadding(top: 44);
        final rig = CommunitiesTabletRig();
        await rig.pump(tester, location: _community, width: w);
        expect(tester.getRect(find.byType(AppPageCover)).top, 0);
        expect(
          tester.getRect(find.byUiTooltip('Back')).top,
          greaterThanOrEqualTo(44),
        );
      });
    }

    testWidgets('another route is unaffected: the Communities list still '
        'starts below the status bar', (tester) async {
      addTearDown(tester.view.reset);
      tester.view.padding = const FakeViewPadding(top: 44);
      tester.view.viewPadding = const FakeViewPadding(top: 44);
      final rig = CommunitiesTabletRig();
      await rig.pump(tester, width: 360);
      expect(tester.getRect(findCommunitiesPage()).top, 44);
      final members = CommunitiesTabletRig();
      await members.pump(tester, location: _members, width: 360);
      expect(tester.getRect(findCommunitiesPage()).top, 44);
    });

    for (final about in [false, true]) {
      testWidgets('${about ? 'About' : 'Posts'}: the header scrolls away and '
          "Home's tab bar pins at the top", (tester) async {
        final rig = CommunitiesTabletRig();
        await rig.pump(tester, location: _community, width: 360);
        if (about) await tapCommunityTab(tester, 'About');
        final bar = find.byType(AppTabBar);
        expect(tester.widget<AppTabBar>(bar).style, AppTabBarStyle.zExplore);
        expect(tester.widget<AppTabBar>(bar).autoWidth, isTrue);
        // Short enough that the page scrolls past the header.
        tester.view.physicalSize = const Size(360, 350);
        await tester.pumpAndSettle();
        await tester.drag(
          find.byType(CustomScrollView).first,
          const Offset(0, -500),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AppPageCover).hitTestable(), findsNothing);
        expect(
          tester.getRect(bar).top,
          tester.getRect(findCommunitiesPage()).top,
        );
      });
    }

    for (final w in <double>[600, 1440]) {
      testWidgets('$w: while it loads, the tabs are where they will be: the '
          'placeholder is the loaded header block for block', (tester) async {
        final rig = CommunitiesTabletRig();
        rig.server.holdGet = Completer<void>();
        // One line, as the placeholder draws it (a longer one adds its
        // second line when it arrives).
        rig.server.description = 'Openings';
        await rig.pump(tester, location: _community, width: w, settle: false);
        await tester.pump(const Duration(milliseconds: 100));
        final tab = find.descendant(
          of: find.byType(AppTabBar),
          matching: find.text('Posts'),
        );
        final loading = tester.getTopLeft(tab).dy;
        rig.server.holdGet!.complete();
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(tab).dy, closeTo(loading, 1));
      });
    }

    testWidgets("on a phone the shell's floating button posts into the "
        'community, and the header has no second Post', (tester) async {
      final rig = CommunitiesTabletRig();
      await rig.pump(tester, location: _community, width: 360);
      expect(find.byType(FloatingActionButton), findsOneWidget);
      expect(find.byTooltip('Post in Chess club'), findsOneWidget);
      expect(_inPage(find.text('Post')), findsNothing);
      // The directory offers Create in the page.
      final list = CommunitiesTabletRig();
      await list.pump(tester, width: 360);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.text('Create'), findsOneWidget);
    });

    testWidgets('the unavailable community is the design\'s: a 40 dp muted '
        'icon, a 17 sp w800 title, the lower-case copy', (tester) async {
      final rig = CommunitiesTabletRig();
      rig.server.getError = const NotFoundException('gone');
      await rig.pump(tester, location: _community, width: 360);
      final title = _inPage(find.text('This community is unavailable'));
      expect(title, findsOneWidget);
      final style = _styleOf(tester, title);
      expect(style.fontSize, 17);
      expect(style.fontWeight, FontWeight.w800);
      expect(
        _inPage(find.text("You can't view this community right now.")),
        findsOneWidget,
      );
      final icon = _inPage(find.byIcon(Icons.groups_outlined));
      expect(tester.getSize(icon), const Size.square(40));
      expect(find.text('This Community is unavailable'), findsNothing);
    });

    testWidgets('Community options is one button, named, with the report '
        'item', (tester) async {
      final handle = tester.ensureSemantics();
      final rig = CommunitiesTabletRig();
      await rig.pump(
        tester,
        location: _community,
        width: 360,
        flags: {...kCommunitiesTabletFlags, 'reports'},
      );
      final options = find.byTooltip('Community options');
      expect(options, findsOneWidget);
      final node = tester.getSemantics(options);
      // ignore: deprecated_member_use
      expect(node.hasFlag(SemanticsFlag.isButton), isTrue);
      expect(node.label, contains('Community options'));
      await tester.tap(options);
      await tester.pumpAndSettle();
      expect(find.text('Report Community'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('while it loads the drawing, Back and a placeholder '
        'are already there', (tester) async {
      final rig = CommunitiesTabletRig();
      rig.server.holdGet = Completer<void>();
      await rig.pump(tester, location: _community, width: 360, settle: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(AppPageCover), findsOneWidget);
      expect(find.byUiTooltip('Back'), findsOneWidget);
      expect(_inPage(find.text('Chess club')), findsNothing);
      expect(find.byType(AppSkeletonBlock), findsWidgets);
      rig.server.holdGet!.complete();
      await tester.pumpAndSettle();
    });
  });

  group('CommunityMembers', () {
    for (final w in _widths.where((w) => w >= 600)) {
      testWidgets('$w: the name under "Members" is 13 w500; badges are the '
          'teal tint; avatars are 40 dp', (tester) async {
        final rig = CommunitiesTabletRig();
        rig.server.viewerRole = pb.CommunityRole.COMMUNITY_ROLE_OWNER;
        await rig.pump(tester, location: _members, width: w);
        final sub = _styleOf(tester, _inPage(find.text('Chess club')));
        expect(sub.fontSize, 13);
        expect(sub.fontWeight, FontWeight.w500);
        final pills = tester.widgetList<AppStatusPill>(
          _inPage(find.byType(AppStatusPill)),
        );
        expect(pills, isNotEmpty);
        for (final p in pills) {
          expect(p.tone, AppStatusTone.info);
        }
        final avatar = _inPage(find.byType(AppAvatar)).first;
        expect(tester.getSize(avatar), const Size.square(40));
      });
    }

    for (final (w, divider) in [
      (360.0, false),
      (599.0, false),
      (600.0, true),
      (1024.0, true),
    ]) {
      testWidgets('$w: the handle is 13 sp; rows have '
          '${divider ? 'a' : 'no'} hairline', (tester) async {
        final rig = CommunitiesTabletRig();
        await rig.pump(tester, location: _members, width: w);
        final handle = _styleOf(tester, _inPage(find.text('@member1')));
        expect(handle.fontSize, 13);
        final dividers = _inPage(
          find.descendant(
            of: find.byType(UserListRow),
            matching: find.byType(Divider),
          ),
        );
        expect(dividers, divider ? findsWidgets : findsNothing);
      });
    }

    testWidgets('rows start 16 dp in (RTL: from the right)', (tester) async {
      for (final dir in TextDirection.values) {
        final rig = CommunitiesTabletRig();
        await rig.pump(
          tester,
          location: _members,
          width: 360,
          textDirection: dir,
        );
        final page = tester.getRect(findCommunitiesPage());
        final avatar = tester.getRect(_inPage(find.byType(AppAvatar)).first);
        if (dir == TextDirection.ltr) {
          expect(avatar.left - page.left, 16);
        } else {
          expect(page.right - avatar.right, 16);
        }
      }
    });

    testWidgets('2.0 at 360: nothing overflows', (tester) async {
      final rig = CommunitiesTabletRig();
      rig.server.viewerRole = pb.CommunityRole.COMMUNITY_ROLE_OWNER;
      await rig.pump(
        tester,
        location: _members,
        width: 360,
        height: 900,
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('New community', () {
    /// Opens the rules, which start with one to write.
    Future<void> openRules(WidgetTester tester) async {
      final row = _inPage(find.byKey(const ValueKey('community-rules')));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
    }

    for (final w in _widths) {
      testWidgets('$w: labelled fields (label above) with their "n / max" '
          'counter, then what can be switched', (tester) async {
        final handle = tester.ensureSemantics();
        final rig = CommunitiesTabletRig();
        await rig.pump(tester, location: AppRouter.communityNewPath, width: w);
        final fields = _inPage(find.byType(AppTextField));
        expect(fields, findsNWidgets(2));
        final name = tester.getRect(
          find.descendant(of: fields.at(0), matching: find.byType(TextField)),
        );
        expect(
          tester.getRect(_inPage(find.text('Name'))).bottom,
          lessThanOrEqualTo(name.top + 1),
        );
        expect(
          tester.getRect(_inPage(find.text('0 / 30'))).top,
          greaterThanOrEqualTo(name.bottom),
        );
        expect(find.bySemanticsLabel('0 of 30 characters'), findsOneWidget);
        for (final row in [
          'Private community',
          'Approve posts first',
          'Rules',
        ]) {
          expect(_inPage(find.text(row)), findsOneWidget);
        }
        handle.dispose();
      });
    }

    testWidgets('a rule is a card with its number, a 48 dp Remove and two '
        'fields', (tester) async {
      final rig = CommunitiesTabletRig();
      await rig.pump(tester, location: AppRouter.communityNewPath, width: 360);
      await openRules(tester);
      final card = find.byType(AppCard);
      expect(card, findsOneWidget);
      expect(
        find.descendant(of: card, matching: find.text('Rule 1')),
        findsOneWidget,
      );
      expect(
        tester.getSize(find.byTooltip('Remove rule 1')).shortestSide,
        greaterThanOrEqualTo(48),
      );
      expect(
        find.descendant(of: card, matching: find.byType(AppTextField)),
        findsNWidgets(2),
      );
    });

    testWidgets('RTL and 2.0 at 360 with a rule: nothing overflows', (
      tester,
    ) async {
      final rig = CommunitiesTabletRig();
      await rig.pump(
        tester,
        location: AppRouter.communityNewPath,
        width: 360,
        height: 900,
        textScale: 2,
        textDirection: TextDirection.rtl,
      );
      await openRules(tester);
      expect(find.text('Rule 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('ModLog', () {
    Future<CommunitiesTabletRig> openLog(
      WidgetTester tester, {
      double width = 360,
      double textScale = 1,
      TextDirection dir = TextDirection.ltr,
    }) async {
      final rig = CommunitiesTabletRig();
      rig.server.viewerRole = pb.CommunityRole.COMMUNITY_ROLE_MODERATOR;
      await rig.pump(
        tester,
        location: _log,
        width: width,
        height: 900,
        textScale: textScale,
        textDirection: dir,
      );
      return rig;
    }

    for (final w in _widths) {
      testWidgets('$w: a 40 dp tile (navy 6 %, radius 12), the sentence with '
          'its names in bold, a 12 sp time, a hairline', (tester) async {
        await openLog(tester, width: w);
        final tile = find.byKey(const ValueKey('moderation-log-tile')).first;
        expect(tester.getSize(tile), const Size.square(40));
        final box = tester.widget<Container>(tile).decoration! as BoxDecoration;
        expect(box.borderRadius, BorderRadius.circular(AppRadius.thumb));
        final sentence = _inPage(
          find.byWidgetPredicate(
            (w) =>
                w is RichText && w.text.toPlainText() == '@mo banned @member1',
          ),
        );
        expect(sentence, findsOneWidget);
        final root = tester.widget<RichText>(sentence).text as TextSpan;
        final bold = <String>[];
        root.visitChildren((s) {
          if (s is TextSpan &&
              s.style?.fontWeight == FontWeight.w700 &&
              s.text != null) {
            bold.add(s.text!);
          }
          return true;
        });
        expect(bold, ['@mo', '@member1']);
        expect(root.style?.fontSize, 15);
        expect(root.style?.fontWeight, FontWeight.w500);
      });
    }

    testWidgets('the header names the community: "Chess club · Moderators '
        'only", one GetCommunity', (tester) async {
      final rig = await openLog(tester);
      expect(
        _inPage(find.text('Chess club · Moderators only')),
        findsOneWidget,
      );
      expect(rig.server.count('get:'), 1);
      expect(rig.server.count('log:'), 1);
    });

    testWidgets('the subtitle is one line, ellipsized', (tester) async {
      await openLog(tester, textScale: 2);
      final p = tester.renderObject<RenderParagraph>(
        _inPage(find.textContaining('Moderators only')),
      );
      expect(p.maxLines, 1);
    });

    for (final (name, error) in <(String, AppException)>[
      (
        'FEATURE_DISABLED (the flag is off)',
        const FeatureDisabledException('off', feature: 'communities'),
      ),
      ('a network failure', const NetworkException('offline')),
    ]) {
      testWidgets('GetCommunity fails with $name: the subtitle stays '
          'reserved and empty, and the log still renders', (tester) async {
        final rig = CommunitiesTabletRig();
        rig.server.viewerRole = pb.CommunityRole.COMMUNITY_ROLE_MODERATOR;
        rig.server.getError = error;
        await rig.pump(tester, location: _log, width: 360, height: 900);
        expect(find.textContaining('Moderators only'), findsNothing);
        expect(find.text('@mo banned @member1'), findsOneWidget);
        // The line is held: the first row is as low as with a name.
        final held = tester.getTopLeft(find.byKey(const ValueKey('log-1'))).dy;
        final named = CommunitiesTabletRig();
        named.server.viewerRole = pb.CommunityRole.COMMUNITY_ROLE_MODERATOR;
        await named.pump(tester, location: _log, width: 360, height: 900);
        expect(tester.getTopLeft(find.byKey(const ValueKey('log-1'))).dy, held);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a viewer who cannot read the log (FORBIDDEN not_moderator) '
        'sees the sentence and no "Moderators only" over it', (tester) async {
      final rig = CommunitiesTabletRig();
      rig.server.logError = CommunityForbiddenException(
        CommunityForbiddenReason.notModerator,
      );
      await rig.pump(tester, location: _log, width: 360);
      expect(find.text('Only moderators can do that.'), findsOneWidget);
      expect(find.textContaining('Moderators only'), findsNothing);
      expect(rig.server.count('get:'), 1);
    });

    testWidgets('RTL and 2.0 at 360: nothing overflows', (tester) async {
      await openLog(tester, textScale: 2, dir: TextDirection.rtl);
      expect(tester.takeException(), isNull);
    });
  });
}
