import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/moderation/data/moderation_repository.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_header.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_media_grid.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_media_strip.dart';
import 'package:dzeroth/features/timeline/domain/feed_key.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/widgets/primitives/app_avatar.dart';
import 'package:dzeroth/shared/widgets/primitives/app_tab_bar.dart';
import 'package:dzeroth/shared/widgets/user/follow_pill.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/app_fonts.dart';
import '../../../support/profile_hero_finders.dart';
import '../../../support/profile_tablet_rig.dart';

class _MockGraph extends Mock implements GraphRepository {}

class _MockModeration extends Mock implements ModerationRepository {}

class _MockIdentity extends Mock implements IdentityRepository {}

/// The phone Profile (design screen 6): the white header band, the Profile
/// tab bar and the Media grid, over the same data and actions as the wide
/// hero. Real fonts, so the equal tabs fit their share as on a device.
void main() {
  setUpAll(() async {
    await loadAppFonts();
    registerFallbackValue(const FeedKey.home());
  });

  late _MockGraph graphRepository;

  setUp(() {
    graphRepository = _MockGraph();
    when(() => graphRepository.cached(any())).thenReturn(null);
  });

  final hero = find.byKey(const ValueKey('profile-hero-background'));

  identity.Profile profile({String status = ''}) => identity.Profile(
    userId: 'u-kaif',
    handle: 'kaif',
    displayName: 'Kaif Shaik',
    bio: 'hello here iam',
    website: 'https://falkon.com',
    profileStatus: status,
    postsCount: Int64(151),
    followersCount: Int64(5),
    followingCount: Int64(5),
  );

  Future<void> pumpHeader(
    WidgetTester tester, {
    required bool own,
    String status = '',
    bool blocking = false,
    VoidCallback? onEditProfile,
    VoidCallback? onMessage,
    Size size = const Size(390, 900),
    Brightness brightness = Brightness.light,
    ShareLinks? shareLinks,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget child = SingleChildScrollView(
      child: ProfileHeader(
        profile: profile(status: status),
        isOwnProfile: own,
        graphEnabled: !own,
        reportsEnabled: true,
        relationship: own
            ? null
            : graph.Relationship(userId: 'u-kaif', blocking: blocking),
        showPostsCount: true,
        style: ProfileHeaderStyle.hero,
        onEditProfile: onEditProfile,
        onMessage: onMessage,
      ),
    );
    if (shareLinks != null) {
      child = ShareLinksScope(links: shareLinks, child: child);
      // (Read by the header's Share buttons through the scope.)
    }
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<GraphRepository>.value(value: graphRepository),
          RepositoryProvider<ModerationRepository>.value(
            value: _MockModeration(),
          ),
          RepositoryProvider<IdentityRepository>.value(value: _MockIdentity()),
          RepositoryProvider<UnexpectedErrorReporter>.value(value: (e, s) {}),
        ],
        child: MaterialApp(
          theme: buildAppTheme(brightness: brightness),
          home: Scaffold(body: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('header band: own profile', () {
    for (final brightness in Brightness.values) {
      testWidgets('rows, counts and the two pills (${brightness.name})', (
        tester,
      ) async {
        var edits = 0;
        await pumpHeader(
          tester,
          own: true,
          status: 'Life Of Pi',
          onEditProfile: () => edits++,
          brightness: brightness,
          shareLinks: ShareLinks(origin: 'https://dzeroth.com'),
        );
        final scheme = Theme.of(tester.element(hero)).colorScheme;

        // The page-surface band with the hairline, not the navy hero.
        final band =
            tester.widget<DecoratedBox>(hero).decoration as BoxDecoration;
        expect(band.color, scheme.surface);
        expect(tester.getTopLeft(hero).dy, 0);

        // Wordmark, round Share and Settings in the top row.
        expect(find.text('DZEROTH'), findsOneWidget);
        expect(find.byTooltip('Share profile'), findsOneWidget);
        expect(find.byTooltip('Settings'), findsOneWidget);
        expect(
          tester.getTopLeft(find.byTooltip('Settings')).dx,
          greaterThan(tester.getTopLeft(find.byTooltip('Share profile')).dx),
        );

        // 56 dp avatar, name 16 / w700, the status in the theme's accent ink.
        expect(
          tester.getSize(find.byType(AppAvatar).first).width,
          AppProfilePhone.avatar,
        );
        final name = tester.widget<Text>(find.text('Kaif Shaik'));
        expect(name.style?.fontSize, AppProfilePhone.nameSize);
        expect(name.style?.fontWeight, FontWeight.w700);
        final status = tester.widget<Text>(find.text('Life Of Pi'));
        expect(
          status.style?.color,
          tester.element(find.text('Life Of Pi')).appColors.accentText,
        );
        expect(find.text('@kaif'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Life Of Pi')).dx,
          greaterThan(tester.getTopLeft(find.text('Kaif Shaik')).dx),
        );

        // Bio, then the website link in the accent colour.
        expect(find.text('hello here iam'), findsOneWidget);
        final link = tester.widget<Text>(find.text('falkon.com'));
        expect(link.style?.fontWeight, FontWeight.w600);
        expect(find.bySemanticsLabel('Website: falkon.com'), findsOneWidget);

        // Counts: 151 Posts, 5 Followers, 5 Following, in that order.
        final tops = [
          for (final k in ['posts', 'followers', 'following'])
            tester.getTopLeft(heroStat(k)),
        ];
        expect(tops[0].dx, lessThan(tops[1].dx));
        expect(tops[1].dx, lessThan(tops[2].dx));
        expect(tops[0].dy, tops[1].dy);
        expect(
          find.descendant(
            of: heroStat('posts'),
            matching: find.textContaining('151 Posts', findRichText: true),
          ),
          findsOneWidget,
        );

        // Edit profile (filled) and Share profile (outlined), 36 dp pills
        // side by side.
        final edit = find.widgetWithText(FilledButton, 'Edit profile');
        final share = find.widgetWithText(OutlinedButton, 'Share profile');
        expect(edit, findsOneWidget);
        expect(share, findsOneWidget);
        expect(
          tester.getTopLeft(edit).dy,
          closeTo(tester.getTopLeft(share).dy, 0.5),
        );
        expect(
          tester.getSize(edit).width,
          closeTo(tester.getSize(share).width, 0.5),
        );
        final filled = tester.widget<FilledButton>(edit);
        expect(
          filled.style?.backgroundColor?.resolve(const {}),
          scheme.onSurface,
        );
        await tester.tap(edit);
        expect(edits, 1);

        // Edit profile on the own profile: no Follow, no Message.
        expect(find.byType(FollowPill), findsNothing);
        expect(find.byType(MessageButton), findsNothing);
      });
    }

    testWidgets('no share links: no Share, Edit alone fills the row', (
      tester,
    ) async {
      await pumpHeader(tester, own: true, onEditProfile: () {});
      expect(find.byTooltip('Share profile'), findsNothing);
      expect(find.text('Share profile'), findsNothing);
      expect(
        tester.getSize(find.widgetWithText(FilledButton, 'Edit profile')).width,
        greaterThan(300),
      );
    });

    testWidgets('no status field: no status label', (tester) async {
      await pumpHeader(tester, own: true);
      expect(find.text('Life Of Pi'), findsNothing);
    });
  });

  group('header band: another person', () {
    testWidgets('the menu and Message and Follow in place of Edit and Share', (
      tester,
    ) async {
      var messages = 0;
      await pumpHeader(
        tester,
        own: false,
        onMessage: () => messages++,
        shareLinks: ShareLinks(origin: 'https://dzeroth.com'),
      );

      expect(find.text('Edit profile'), findsNothing);
      expect(find.byTooltip('Settings'), findsNothing);
      expect(find.text('Share profile'), findsNothing);
      // Share stays as the round icon; the menu sits beside it.
      expect(find.byTooltip('Share profile'), findsOneWidget);
      expect(find.bySemanticsLabel('More options'), findsOneWidget);
      expect(find.widgetWithText(FollowPill, 'Follow'), findsOneWidget);

      await tester.tap(find.byTooltip('Message @kaif'));
      expect(messages, 1);

      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      expect(find.text('Mute'), findsOneWidget);
      expect(find.text('Block'), findsOneWidget);
      expect(find.text('Report @kaif'), findsOneWidget);
    });

    testWidgets('a blocked profile shows the banner in place of the counts', (
      tester,
    ) async {
      await pumpHeader(tester, own: false, blocking: true);
      expect(find.text('You blocked @kaif'), findsOneWidget);
      expect(heroStat('followers'), findsNothing);
      expect(find.byType(FollowPill), findsNothing);
      expect(find.bySemanticsLabel('More options'), findsOneWidget);
    });
  });

  group('the screen', () {
    testWidgets('own profile: header, the Profile tab bar with Posts '
        'selected, and no navy hero', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: 390, flags: kProfileTabletFlags);

      expect(hero, findsOneWidget);
      final bar = tester.widget<AppTabBar>(
        inProfilePage(find.byType(AppTabBar)),
      );
      // The Notifications-style bar the other tabbed screens use.
      expect(bar.style, AppTabBarStyle.zNotifications);
      expect(bar.selectedIndex, 0);
      expect(
        [for (final t in bar.tabs) t.label],
        ['Posts', 'Reposts', 'Media', 'Articles'],
      );
      // All four tabs share the row (no scroller).
      expect(
        find.descendant(
          of: find.byType(AppTabBar),
          matching: find.byType(SingleChildScrollView),
        ),
        findsNothing,
      );
      // The status-bar icons over the light band stay dark: the app bar draws
      // no light overlay.
      expect(
        tester.widget<AppBar>(find.byType(AppBar)).systemOverlayStyle,
        isNull,
      );
    });

    testWidgets('selecting Media shows a 3-column grid, 2 dp apart, and a '
        'tile opens the photo', (tester) async {
      final rig = ProfileTabletRig()..mediaPosts = 7;
      await rig.pump(tester, width: 390, flags: kProfileTabletFlags);

      await tester.tap(
        find.descendant(
          of: find.byType(AppTabBar),
          matching: find.text('Media'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<AppTabBar>(find.byType(AppTabBar)).selectedIndex, 2);

      expect(find.byType(ProfileMediaGridSliver), findsOneWidget);
      final tiles = find.byType(ProfileMediaThumb);
      expect(tiles, findsWidgets);
      final rects = [
        for (final e in tiles.evaluate())
          tester.getRect(find.byWidget(e.widget)),
      ];
      // Square tiles, three to a row, a 2 dp gap.
      expect(rects.first.width, closeTo(rects.first.height, 0.01));
      final firstRow = rects.where((r) => r.top == rects.first.top).toList();
      expect(firstRow, hasLength(3));
      expect(
        firstRow[1].left - firstRow[0].right,
        closeTo(AppProfilePhone.mediaGap, 0.01),
      );
      // No post card: the grid replaces the rows.
      expect(find.textContaining('media post'), findsNothing);

      await tester.tap(tiles.first, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(rig.uri.path, startsWith('/post/m'));
    });

    testWidgets("another person's profile: Follow and Message, no Edit", (
      tester,
    ) async {
      final rig = ProfileTabletRig();
      await rig.pump(
        tester,
        location: '/profile/$kRigOtherHandle',
        width: 390,
        flags: {...kProfileTabletFlags, 'messaging', 'reports'},
      );

      expect(hero, findsOneWidget);
      expect(find.text('Edit profile'), findsNothing);
      expect(find.byTooltip('Settings'), findsNothing);
      expect(find.byTooltip('Message @$kRigOtherHandle'), findsOneWidget);
      expect(find.widgetWithText(FollowPill, 'Follow'), findsOneWidget);
    });

    testWidgets('large text: the scrolling bar takes over, no label is cut', (
      tester,
    ) async {
      final rig = ProfileTabletRig();
      await rig.pump(
        tester,
        width: 360,
        flags: kProfileTabletFlags,
        textScale: 2,
      );
      await tester.drag(
        find.byType(NestedScrollView),
        const Offset(0, -2000),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<AppTabBar>(find.byType(AppTabBar)).style,
        AppTabBarStyle.zNotifications,
      );
      // The labels no longer fit their equal share: the bar scrolls instead.
      expect(
        find.descendant(
          of: find.byType(AppTabBar),
          matching: find.byType(SingleChildScrollView),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('tablet keeps the navy hero', () {
    testWidgets('1024 dp: the hero stays navy with the Notifications-style '
        'tab bar', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: 1024, flags: kProfileTabletFlags);
      final background =
          tester.widget<DecoratedBox>(hero).decoration as BoxDecoration;
      expect(background.gradient, isNotNull);
      expect(
        tester.widget<AppTabBar>(inProfilePage(find.byType(AppTabBar))).style,
        AppTabBarStyle.zNotifications,
      );
    });
  });
}
