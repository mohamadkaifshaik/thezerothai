import 'dart:async';

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_facepile.dart';
import 'package:dzeroth/shared/widgets/user/follow_pill.dart';
import 'package:dzeroth/features/graph/presentation/widgets/user_list_row.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_card.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/feedback/app_skeleton.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_status_pill.dart';
import 'package:dzeroth/shared/widgets/primitives/inputs/app_text_field.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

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

const _heroKey = ValueKey('community-hero');

/// "5 Members": the hero's count (a bold number and a muted noun).
final _members5 = find.text('5 Members', findRichText: true);

Finder _inPage(Finder f) => inCommunitiesPage(f);

/// The style the text is drawn in (inherited parts merged in).
TextStyle _styleOf(WidgetTester tester, Finder f) =>
    (tester.renderObject<RenderParagraph>(f).text as TextSpan).style!;

void main() {
  group('Community: the navy hero (the List page design)', () {
    // The phone look; from 600 dp the page has the bar and the hero card.
    for (final w in <double>[360, 599]) {
      testWidgets('$w: the hero holds Back, the name, description, members '
          'and the buttons; the tabs come under it', (tester) async {
        final rig = CommunitiesTabletRig();
        await rig.pump(tester, location: _community, width: w);
        final hero = tester.getRect(find.byKey(_heroKey));
        // Back rides on the hero, in a 48 dp target.
        final back = tester.getRect(find.byTooltip('Back'));
        expect(back.size, const Size.square(48));
        expect(hero.contains(back.center), isTrue);
        final name = tester.getRect(_inPage(find.text('Chess club')));
        final description = tester.getRect(
          _inPage(find.text('Openings, endgames and puzzles')),
        );
        final count = tester.getRect(_inPage(_members5));
        final joined = tester.getRect(_inPage(find.text('Joined')));
        for (final part in [name, description, count, joined]) {
          expect(hero.contains(part.center), isTrue);
        }
        expect(name.top, greaterThanOrEqualTo(back.bottom));
        expect(description.top, greaterThanOrEqualTo(name.bottom));
        expect(count.top, greaterThanOrEqualTo(description.bottom));
        expect(joined.top, greaterThanOrEqualTo(count.bottom));
        final tabs = tester.getRect(_inPage(find.text('Posts')).first);
        expect(tabs.top, greaterThanOrEqualTo(hero.bottom));
        // Flat navy, as the List hero.
        final material = tester.widget<Material>(
          find
              .descendant(
                of: find.byKey(_heroKey),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(material.color, AppPalette.navy);
      });
    }

    for (final w in <double>[360, 1024]) {
      testWidgets('$w: an avatar sits before the name in the hero; none '
          'without one', (tester) async {
        useFailingImageCache();
        final rig = CommunitiesTabletRig();
        await rig.pump(tester, location: _community, width: w);
        expect(
          find.byKey(const ValueKey('community-hero-avatar')),
          findsNothing,
        );

        final withAvatar = CommunitiesTabletRig()
          ..server.avatarUrl = 'https://cdn.test/m/77.webp';
        await withAvatar.pump(tester, location: _community, width: w);
        final avatar = find.byKey(const ValueKey('community-hero-avatar'));
        expect(avatar, findsOneWidget);
        final hero = tester.getRect(find.byKey(_heroKey));
        final box = tester.getRect(avatar);
        final name = tester.getRect(_inPage(find.text('Chess club')));
        expect(hero.contains(box.center), isTrue);
        expect(box.size, Size.square(w < 600 ? 48 : 72));
        expect(box.right, lessThanOrEqualTo(name.left));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the name is in the page once, in the List hero title style', (
      tester,
    ) async {
      final rig = CommunitiesTabletRig();
      await rig.pump(tester, location: _community, width: 360);
      final name = _inPage(find.text('Chess club'));
      expect(name, findsOneWidget);
      final style = _styleOf(tester, name);
      expect(style.fontSize, 26);
      expect(style.fontWeight, FontWeight.w800);
      expect(style.color, AppPalette.white);
    });

    testWidgets('description 14 muted, 2 lines; count bold white', (
      tester,
    ) async {
      final rig = CommunitiesTabletRig();
      rig.server.description = 'Long ' * 60;
      await rig.pump(tester, location: _community, width: 360);
      final description = _inPage(find.textContaining('Long Long'));
      final style = _styleOf(tester, description);
      expect(style.fontSize, 14);
      expect(style.color, AppPalette.mutedOnDark);
      expect(tester.widget<Text>(description).maxLines, 2);
      expect(_inPage(_members5), findsOneWidget);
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

    testWidgets('Joined is the outlined pill on navy; Pin sits beside it', (
      tester,
    ) async {
      final rig = CommunitiesTabletRig();
      await rig.pump(tester, location: _community, width: 360);
      final pill = _inPage(find.widgetWithText(FollowPill, 'Joined'));
      expect(pill, findsOneWidget);
      final widget = tester.widget<FollowPill>(pill);
      expect(widget.style, FollowPillStyle.outlined);
      expect(widget.onDark, isTrue);
      final pin = tester.getRect(
        _inPage(find.widgetWithText(AppPillButton, 'Pin to Home')),
      );
      expect(pin.height, greaterThanOrEqualTo(48));
      expect(tester.getRect(pill).left, greaterThan(pin.right));
    });

    testWidgets('RTL at 360: Back at the right, the name starts at the '
        'right, the facepile leads the members at the right', (tester) async {
      final rig = CommunitiesTabletRig();
      await rig.pump(
        tester,
        location: _community,
        width: 360,
        textDirection: TextDirection.rtl,
      );
      final back = tester.getRect(find.byTooltip('Back'));
      expect(back.center.dx, greaterThan(180));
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
      testWidgets('$w with a 44 dp status bar: the hero starts under it, as '
          "the List page's does", (tester) async {
        addTearDown(tester.view.reset);
        tester.view.padding = const FakeViewPadding(top: 44);
        tester.view.viewPadding = const FakeViewPadding(top: 44);
        final rig = CommunitiesTabletRig();
        await rig.pump(tester, location: _community, width: w);
        expect(tester.getRect(find.byKey(_heroKey)).top, 44);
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
      testWidgets('${about ? 'About' : 'Posts'}: the hero scrolls away and '
          "Home's tab bar pins at the top", (tester) async {
        final rig = CommunitiesTabletRig();
        // Short enough that the page scrolls past the hero.
        await rig.pump(tester, location: _community, width: 360, height: 320);
        if (about) await tapCommunityTab(tester, 'About');
        final bar = find.byType(AppTabBar);
        expect(tester.widget<AppTabBar>(bar).style, AppTabBarStyle.zExplore);
        expect(tester.widget<AppTabBar>(bar).autoWidth, isTrue);
        await tester.drag(
          find.byType(CustomScrollView).first,
          const Offset(0, -500),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(_heroKey).hitTestable(), findsNothing);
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
      expect(find.text('Create a community'), findsOneWidget);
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
      // A 48 dp target on the hero.
      expect(tester.getSize(options), const Size.square(48));
      final node = tester.getSemantics(options);
      // ignore: deprecated_member_use
      expect(node.hasFlag(SemanticsFlag.isButton), isTrue);
      expect(node.tooltip, 'Community options');
      await tester.tap(options);
      await tester.pumpAndSettle();
      expect(find.text('Report Community'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('while it loads the hero, Back and a name-sized placeholder '
        'are already there', (tester) async {
      final rig = CommunitiesTabletRig();
      rig.server.holdGet = Completer<void>();
      await rig.pump(tester, location: _community, width: 360, settle: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(_heroKey), findsOneWidget);
      expect(find.byTooltip('Back'), findsOneWidget);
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

  group('CreateCommunity', () {
    for (final w in _widths) {
      testWidgets('$w: labelled fields (label above), the "n / max" counter, '
          'no rules yet, the outline "Add a rule"', (tester) async {
        final rig = CommunitiesTabletRig();
        await rig.pump(tester, location: AppRouter.communityNewPath, width: w);
        final fields = _inPage(find.byType(AppTextField));
        expect(fields, findsNWidgets(2));
        final name = tester.getRect(
          find.descendant(of: fields.at(0), matching: find.byType(TextField)),
        );
        final label = tester.getRect(_inPage(find.text('Name')));
        expect(label.bottom, lessThanOrEqualTo(name.top + 1));
        expect(_inPage(find.text('0 / 30')), findsOneWidget);
        expect(_inPage(find.text('Rules')), findsOneWidget);
        final add = _inPage(find.widgetWithText(AppPillButton, 'Add a rule'));
        expect(add, findsOneWidget);
        expect(
          tester.widget<AppPillButton>(add).variant,
          AppButtonVariant.outline,
        );
        // Full width of the form (20 dp in on each side) on a phone; sized
        // to its label, at the start, from 600 dp (the tablet and desktop
        // mocks' `.btn.outline.sm`).
        final form = tester.getRect(fields.at(1));
        final pill = tester.getRect(add);
        if (w < 600) {
          expect(pill.width, closeTo(form.width, 1));
        } else {
          expect(pill.width, lessThan(form.width / 2));
          expect(pill.left, closeTo(form.left, 1));
        }
      });
    }

    testWidgets('a rule is a card with a "RULE 1" eyebrow and a 48 dp remove '
        'button, holding its two fields', (tester) async {
      final rig = CommunitiesTabletRig();
      await rig.pump(tester, location: AppRouter.communityNewPath, width: 360);
      await tester.ensureVisible(_inPage(find.text('Add a rule')));
      await tester.tap(_inPage(find.text('Add a rule')));
      await tester.pumpAndSettle();
      final card = _inPage(find.byType(AppCard));
      expect(card, findsOneWidget);
      final eyebrow = find.descendant(of: card, matching: find.text('RULE 1'));
      expect(eyebrow, findsOneWidget);
      final style = _styleOf(tester, eyebrow);
      expect(style.fontSize, 12);
      expect(style.fontWeight, FontWeight.w700);
      expect(style.letterSpacing, closeTo(0.24 * 12, 0.001));
      final remove = find.descendant(
        of: card,
        matching: find.byTooltip('Remove rule 1'),
      );
      expect(tester.getSize(remove).shortestSide, greaterThanOrEqualTo(48));
      expect(
        find.descendant(of: card, matching: find.byType(AppTextField)),
        findsNWidgets(2),
      );
    });

    testWidgets('the preview follows the header: its description is 2 lines '
        'in the header style and its standing line is the count style', (
      tester,
    ) async {
      final rig = CommunitiesTabletRig();
      await rig.pump(tester, location: AppRouter.communityNewPath, width: 1024);
      await tester.enterText(createFormField('Description'), 'Word ' * 80);
      await tester.pumpAndSettle();
      // No pane at any tablet width: the preview is the dialog behind the
      // header action.
      await tester.tap(find.widgetWithText(AppPillButton, 'Preview'));
      await tester.pumpAndSettle();
      Finder inDialog(Finder f) =>
          find.descendant(of: find.byType(Dialog), matching: f);
      final description = inDialog(find.textContaining('Word Word'));
      expect(tester.widget<Text>(description).maxLines, 2);
      final style = _styleOf(tester, description);
      expect(style.fontSize, 14);
      expect(style.fontWeight, FontWeight.w500);
      final standing = _styleOf(
        tester,
        inDialog(find.text('Owner · 1 member')),
      );
      expect(standing.fontSize, 14);
      expect(standing.fontWeight, FontWeight.w700);
    });

    for (final dir in TextDirection.values) {
      testWidgets('$dir: the rule card pads 14 / 6 / 6 / 14 from the start, '
          'the eyebrow starts 14 dp in, the trash sits 6 dp from the end', (
        tester,
      ) async {
        final rig = CommunitiesTabletRig();
        await rig.pump(
          tester,
          location: AppRouter.communityNewPath,
          width: 360,
          textDirection: dir,
        );
        await tester.ensureVisible(_inPage(find.text('Add a rule')));
        await tester.tap(_inPage(find.text('Add a rule')));
        await tester.pumpAndSettle();
        final card = tester.getRect(_inPage(find.byType(AppCard)));
        final eyebrow = tester.getRect(_inPage(find.text('RULE 1')));
        final trash = tester.getRect(_inPage(find.byTooltip('Remove rule 1')));
        if (dir == TextDirection.ltr) {
          expect(eyebrow.left - card.left, 14);
          expect(card.right - trash.right, 6);
        } else {
          expect(card.right - eyebrow.right, 14);
          expect(trash.left - card.left, 6);
        }
        expect(trash.top - card.top, 6);
      });

      testWidgets('$dir: the counter is at the start, under the field, '
          'spoken "0 of 30 characters"', (tester) async {
        final handle = tester.ensureSemantics();
        final rig = CommunitiesTabletRig();
        await rig.pump(
          tester,
          location: AppRouter.communityNewPath,
          width: 360,
          textDirection: dir,
        );
        final field = tester.getRect(createFormField('Name'));
        final counter = tester.getRect(_inPage(find.text('0 / 30')));
        expect(counter.top, greaterThanOrEqualTo(field.bottom));
        if (dir == TextDirection.ltr) {
          expect(counter.left, field.left);
        } else {
          expect(counter.right, field.right);
        }
        expect(find.bySemanticsLabel('0 of 30 characters'), findsOneWidget);
        handle.dispose();
      });
    }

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
      final add = _inPage(find.widgetWithText(AppPillButton, 'Add a rule'));
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add.hitTestable());
      await tester.pumpAndSettle();
      expect(_inPage(find.text('RULE 1')), findsOneWidget);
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
