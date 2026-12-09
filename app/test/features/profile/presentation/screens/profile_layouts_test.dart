import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dzeroth/core/feature_flags/ui_shell_feature_flag.dart';
import 'package:dzeroth/core/share/native_share.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/profile/presentation/profile_screen.dart';
import 'package:dzeroth/features/profile/presentation/widgets/avatar_editor.dart';
import 'package:dzeroth/features/profile/presentation/widgets/edit_profile_preview.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_cover_band.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_media_strip.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:dzeroth/shared/widgets/primitives/overlays/sheet_option_row.dart';
import 'package:dzeroth/shared/widgets/user/follow_pill.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/helpers/app_fonts.dart';
import '../../../../support/rigs/edit_profile_harness.dart';
import '../../../../support/fakes/failing_image_cache.dart';
import '../../../../support/helpers/geometry.dart';
import '../../../../support/fixtures/media_fixtures.dart';
import '../../../../support/fixtures/profile_edit_fixtures.dart';
import '../../../../support/helpers/profile_hero_finders.dart';
import '../../../../support/rigs/profile_tablet_rig.dart';

/// The three looks of Profile (the navy hero of the dzeroth-mobile, tablet and
/// desktop Profile mocks) over one set of data, actions and gates. The flag
/// modes and the pane rows live in `profile_tablet_test.dart`.

const _phone = 390.0;
const _tablet = 1024.0;
const _desktop = 1440.0;

const _looks = <String, double>{
  'phone': _phone,
  'tablet': _tablet,
  'desktop': _desktop,
};

const _screenshots = bool.fromEnvironment('EXPLORE_PEOPLE_SCREENSHOTS');

Future<void> _capture(WidgetTester tester, String name) async {
  if (!_screenshots) return;
  await tester.runAsync(() async {
    final image = await captureImage(tester.element(find.byType(MaterialApp)));
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/artifacts/explore-people/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

/// The profile surfaces' flags plus the ones the other person's actions need.
final _fullFlags = {...kProfileTabletFlags, 'messaging', 'lists', 'reports'};

/// The navy hero (dz.css `.hero`).
Finder get _hero => find.byKey(const ValueKey('profile-hero-background'));

/// The hero's avatar: the first one on the page.
double _avatarSize(WidgetTester tester) =>
    tester.getSize(inProfilePage(find.byType(AppAvatar)).first).width;

/// [finder] inside the hero (the desktop side column has Follow buttons too).
Finder _inHero(Finder finder) => find.descendant(of: _hero, matching: finder);

Finder _statLabel(String label) => find.descendant(
  of: _hero,
  matching: find.bySemanticsLabel(RegExp('^\\d+ $label\$')),
);

class _FakeShare implements NativeShare {
  @override
  bool get isAvailable => true;

  @override
  Future<NativeShareStatus> shareUrl(String url, {Rect? anchor}) async =>
      NativeShareStatus.completed;
}

void main() {
  late List<String> clipboard;

  setUpAll(() {
    registerMediaFallbacks();
    registerFallbackValue(const OnboardingRefreshRequested());
  });

  setUp(() {
    clipboard = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );

  for (final MapEntry(key: look, value: width) in _looks.entries) {
    for (final brightness in Brightness.values) {
      group('$look (${width.toInt()}dp), ${brightness.name}: own profile', () {
        testWidgets('the navy hero carries the mock rows in order', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          final rig = ProfileTabletRig();
          await rig.pump(
            tester,
            width: width,
            flags: _fullFlags,
            brightness: brightness,
          );

          expect(_hero, findsOneWidget);
          // The phone band (design screen 6) puts the location in the meta
          // line under the bio; the wide hero puts it under the handle.
          final phone = width < 600;
          final tops = [
            for (final text in [
              'DZEROTH',
              'Alice A',
              '@alice',
              if (phone) 'Bio of Alice A.',
              'Mumbai, India',
              if (!phone) 'Bio of Alice A.',
            ])
              tester
                  .getTopLeft(
                    find.descendant(of: _hero, matching: find.text(text)),
                  )
                  .dy,
          ];
          expect(tops.first, lessThan(tops[1]), reason: 'wordmark first');
          expect(tops[1], lessThan(tops[2]), reason: 'name before handle');
          expect(tops[2], lessThan(tops[3]), reason: 'handle before the rest');
          if (phone) {
            expect(tops[3], lessThan(tops[4]), reason: 'bio before location');
          } else {
            expect(tops[4], greaterThan(tops[1]), reason: 'bio under the name');
          }

          // Posts | Followers | Following, left to right.
          // (The phone's counts wrap in the wide test font: row, then column.)
          final order = [
            for (final l in ['posts', 'followers', 'following'])
              tester.getTopLeft(heroStat(l)),
          ];
          final reading = [...order]
            ..sort((a, b) {
              final rows = a.dy.compareTo(b.dy);
              return rows != 0 ? rows : a.dx.compareTo(b.dx);
            });
          expect(reading, order);
          expect(_statLabel('Posts'), findsOneWidget);

          expect(
            find.descendant(
              of: _hero,
              matching: find.widgetWithText(FilledButton, 'Edit profile'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(of: _hero, matching: find.byTooltip('Settings')),
            findsOneWidget,
          );
          handle.dispose();
        });

        testWidgets('the avatar image is ${width < 600 ? 56 : 88}dp', (
          tester,
        ) async {
          final rig = ProfileTabletRig();
          await rig.pump(
            tester,
            width: width,
            flags: _fullFlags,
            brightness: brightness,
          );

          expect(
            _avatarSize(tester),
            width < 600 ? AppProfilePhone.avatar : AppProfileLayout.wideAvatar,
          );
        });

        testWidgets('the hero is navy in both brightness modes (phone: the '
            'page surface band)', (tester) async {
          final rig = ProfileTabletRig();
          await rig.pump(
            tester,
            width: width,
            flags: _fullFlags,
            brightness: brightness,
          );

          final name = tester.widget<Text>(
            find.descendant(of: _hero, matching: find.text('Alice A')),
          );
          if (width < 600) {
            final scheme = Theme.of(tester.element(_hero)).colorScheme;
            expect(name.style?.color, scheme.onSurface);
            expect(name.style?.fontSize, AppProfilePhone.nameSize);
            expect(name.style?.fontWeight, FontWeight.w700);
            final band =
                tester.widget<DecoratedBox>(_hero).decoration as BoxDecoration;
            expect(band.color, scheme.surface);
            return;
          }
          expect(name.style?.color, AppPalette.pearl);
          expect(name.style?.fontSize, AppProfileLayout.wideNameSize);
        });

        testWidgets('tabs follow the hero, Posts selected, with a Pinned-free '
            'feed', (tester) async {
          final rig = ProfileTabletRig();
          await rig.pump(
            tester,
            width: width,
            flags: _fullFlags,
            brightness: brightness,
          );

          final bar = tester.widget<AppTabBar>(
            inProfilePage(find.byType(AppTabBar)),
          );
          expect(
            [for (final t in bar.tabs) t.label],
            ['Posts', 'Reposts', 'Media', 'Articles'],
          );
          expect(bar.selectedIndex, 0);
          expect(
            tester.getTopLeft(find.byType(AppTabBar)).dy,
            greaterThan(tester.getBottomLeft(_hero).dy - 1),
          );
        });
      });

      group('$look (${width.toInt()}dp), ${brightness.name}: another '
          "person's profile", () {
        Future<ProfileTabletRig> pumpOther(
          WidgetTester tester, {
          Set<String>? flags,
          ProfileTabletRig? rig,
        }) async {
          rig ??= ProfileTabletRig();
          await rig.pump(
            tester,
            location: '/profile/$kRigOtherHandle',
            width: width,
            flags: flags ?? _fullFlags,
            brightness: brightness,
          );
          return rig;
        }

        testWidgets('Follow and Message in the button row, the menu up top, '
            'no Edit profile and no Settings', (tester) async {
          await pumpOther(tester);

          expect(
            find.descendant(of: _hero, matching: find.byType(IconButton)),
            findsWidgets,
          );
          expect(
            find.descendant(
              of: _hero,
              matching: find.byTooltip('Message @$kRigOtherHandle'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(of: _hero, matching: find.text('Follow')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: _hero, matching: find.text('Edit profile')),
            findsNothing,
          );
          expect(find.byTooltip('Settings'), findsNothing);
          expect(
            find.descendant(
              of: _hero,
              matching: find.bySemanticsLabel('More options'),
            ),
            findsOneWidget,
          );
          // Follow, then Message: two equal pills sharing the row (the pair
          // of the own profile), the same height, each a 48dp target.
          final message = _inHero(find.byTooltip('Message @$kRigOtherHandle'));
          final messageButton = find.descendant(
            of: message,
            matching: find.byType(OutlinedButton),
          );
          expect(messageButton, findsOneWidget);
          expect(
            find.descendant(of: message, matching: find.text('Message')),
            findsOneWidget,
          );
          final messagePill = find.descendant(
            of: messageButton,
            matching: find.byType(Material),
          );
          final pill = find.descendant(
            of: _inHero(find.byType(FollowPill)),
            matching: find.byType(DecoratedBox),
          );
          expect(
            tester.getSize(pill.first).height,
            closeTo(tester.getSize(messagePill.first).height, 0.5),
          );
          expect(
            tester.getSize(pill.first).width,
            closeTo(tester.getSize(messagePill.first).width, 0.5),
          );
          expect(
            tester.getCenter(_inHero(find.text('Follow'))).dx,
            lessThan(tester.getCenter(message).dx),
          );
          expectMinTarget(tester, messageButton, reason: 'Message');
        });

        testWidgets('the overflow menu opens in the light or dark theme of '
            'the app, not the hero\'s', (tester) async {
          await pumpOther(tester);

          await tester.tap(find.bySemanticsLabel('More options'));
          await tester.pumpAndSettle();

          expect(find.text('Block'), findsOneWidget);
          expect(find.text('Mute'), findsOneWidget);
          expect(find.text('Add or remove from Lists'), findsOneWidget);
          expect(find.text('Report @$kRigOtherHandle'), findsOneWidget);
          // The menu opens in the app's theme, not the navy hero's.
          expect(
            Theme.of(tester.element(find.text('Block'))).brightness,
            brightness,
          );
        });

        testWidgets('Message off: Follow stays right-aligned', (tester) async {
          await pumpOther(tester, flags: {..._fullFlags}..remove('messaging'));

          expect(
            _inHero(find.byTooltip('Message @$kRigOtherHandle')),
            findsNothing,
          );
          final follow = _inHero(find.widgetWithText(FollowPill, 'Follow'));
          expect(
            tester.getRect(follow).right,
            greaterThanOrEqualTo(tester.getRect(_hero).right - 24),
          );
        });

        testWidgets('graph off: no Follow, the Message pill and the menu '
            'stay', (tester) async {
          await pumpOther(tester, flags: {..._fullFlags}..remove('graph'));

          expect(_inHero(find.text('Follow')), findsNothing);
          expect(
            _inHero(find.byTooltip('Message @$kRigOtherHandle')),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: _hero,
              matching: find.bySemanticsLabel('More options'),
            ),
            findsOneWidget,
          );
        });

        testWidgets('blocked: the banner replaces the stats, the menu stays, '
            'Follow and Message go', (tester) async {
          final rig = ProfileTabletRig()..blocking = true;
          await pumpOther(tester, rig: rig);

          expect(
            find.descendant(
              of: _hero,
              matching: find.text('You blocked @$kRigOtherHandle'),
            ),
            findsOneWidget,
          );
          expect(find.text('Unblock'), findsOneWidget);
          expect(_statLabel('Followers'), findsNothing);
          expect(_inHero(find.text('Follow')), findsNothing);
          expect(
            _inHero(find.byTooltip('Message @$kRigOtherHandle')),
            findsNothing,
          );
          expect(
            find.descendant(
              of: _hero,
              matching: find.bySemanticsLabel('More options'),
            ),
            findsOneWidget,
          );
        });

        testWidgets('protected: the hero stays, the posts give way to the '
            'protected view', (tester) async {
          final rig = ProfileTabletRig()..otherProtected = true;
          await pumpOther(tester, rig: rig);

          expect(_hero, findsOneWidget);
          expect(
            find.descendant(of: _hero, matching: find.text('Kaif Shaik')),
            findsOneWidget,
          );
          expect(find.textContaining('protected'), findsWidgets);
        });
      });
    }
  }

  group('flag modes keep the hero (phone, tablet and desktop)', () {
    for (final MapEntry(key: look, value: width) in _looks.entries) {
      for (final MapEntry(key: mode, value: flags)
          in kProfileFlagModes.entries) {
        testWidgets('$look, $mode: hero, stats and tabs', (tester) async {
          final rig = ProfileTabletRig();
          await rig.pump(tester, width: width, flags: flags);

          expect(_hero, findsOneWidget);
          expect(_statLabel('Followers'), findsOneWidget);
          expect(_statLabel('Following'), findsOneWidget);
          expect(inProfilePage(find.byType(AppTabBar)), findsOneWidget);
        });
      }

      testWidgets('$look: posts off: no Posts stat, the coming-soon body', (
        tester,
      ) async {
        final rig = ProfileTabletRig();
        await rig.pump(
          tester,
          width: width,
          flags: {...kProfileTabletFlags}..remove('posts'),
        );

        expect(_hero, findsOneWidget);
        expect(_statLabel('Posts'), findsNothing);
        expect(_statLabel('Followers'), findsOneWidget);
        expect(find.text("This profile's posts are coming soon."), findsOne);
      });

      testWidgets('$look: profile_tabs off: Posts and Articles only', (
        tester,
      ) async {
        final rig = ProfileTabletRig();
        await rig.pump(
          tester,
          width: width,
          flags: {...kProfileTabletFlags}..remove('profile_tabs'),
        );

        final bar = tester.widget<AppTabBar>(
          inProfilePage(find.byType(AppTabBar)),
        );
        expect([for (final t in bar.tabs) t.label], ['Posts', 'Articles']);
      });

      testWidgets('$look: profile_snapshot off: no Edit profile', (
        tester,
      ) async {
        final rig = ProfileTabletRig();
        await rig.pump(
          tester,
          width: width,
          flags: {...kProfileTabletFlags}..remove('profile_snapshot'),
        );

        expect(find.text('Edit profile'), findsNothing);
        expect(_hero, findsOneWidget);
      });
    }
  });

  group('Share profile', () {
    testWidgets('without share links there is no Share anywhere', (
      tester,
    ) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: _phone, flags: _fullFlags);

      expect(find.byTooltip('Share profile'), findsNothing);
      expect(find.text('Share profile'), findsNothing);
    });

    for (final MapEntry(key: look, value: width) in _looks.entries) {
      testWidgets('$look: the icon and the pill share the handle link', (
        tester,
      ) async {
        final rig = ProfileTabletRig();
        await rig.pump(
          tester,
          width: width,
          flags: _fullFlags,
          shareLinks: ShareLinks(
            origin: 'https://dzeroth.com',
            nativeShare: _FakeShare(),
          ),
        );

        expect(find.byTooltip('Share profile'), findsOneWidget);
        if (width < 600) {
          // On phone, Share lives in the toolbar so Edit profile stays
          // prominent.
          expect(find.text('Share profile'), findsNothing);
          await tester.tap(find.byTooltip('Share profile'));
        } else {
          expect(find.text('Share profile'), findsOneWidget);
          await tester.tap(find.text('Share profile'));
        }
        await tester.pumpAndSettle();
        expect(find.text('Copy link'), findsOneWidget);

        if (width < 600) {
          // The phone's sheet sits under the shell's floating bar in the
          // rig, so the row is run as its own tap would.
          tester
              .widget<SheetOptionRow>(
                find.widgetWithText(SheetOptionRow, 'Copy link'),
              )
              .onTap!();
        } else {
          await tester.tap(find.text('Copy link'));
        }
        await tester.pumpAndSettle();
        expect(clipboard, ['https://dzeroth.com/profile/$kRigOwnHandle']);
      });
    }

    testWidgets("another person's profile has the icon, not the pill", (
      tester,
    ) async {
      final rig = ProfileTabletRig();
      await rig.pump(
        tester,
        location: '/profile/$kRigOtherHandle',
        width: _phone,
        flags: _fullFlags,
        shareLinks: ShareLinks(origin: 'https://dzeroth.com'),
      );

      expect(find.byTooltip('Share profile'), findsOneWidget);
      expect(find.text('Share profile'), findsNothing);
    });
  });

  group('desktop: the side column carries the Media grid', () {
    testWidgets('Media then You might like, beside the hero', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: _desktop, flags: _fullFlags);

      expect(find.byType(ProfileMediaStrip), findsOneWidget);
      expect(find.text('You might like'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byType(ProfileMediaStrip)).dy,
        lessThan(tester.getTopLeft(find.text('You might like')).dy),
      );
      expect(
        tester.getTopLeft(find.byType(ProfileMediaStrip)).dx,
        greaterThan(tester.getTopRight(_hero).dx),
      );
    });

    testWidgets('profile_tabs off: no Media grid', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(
        tester,
        width: _desktop,
        flags: {..._fullFlags}..remove('profile_tabs'),
      );

      expect(find.byType(ProfileMediaStrip), findsNothing);
      expect(find.byType(ProfileMediaStripPlaceholder), findsNothing);
    });

    testWidgets('a page that is not a profile gets no Media grid', (
      tester,
    ) async {
      final rig = ProfileTabletRig();
      await rig.pump(
        tester,
        location: '/profile/$kRigOwnHandle/followers',
        width: _desktop,
        flags: _fullFlags,
      );

      expect(find.byType(ProfileMediaStrip), findsNothing);
    });

    testWidgets('ui_shell off: no side-column Media grid', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(
        tester,
        width: _desktop,
        flags: {..._fullFlags}..remove(kFeatureUiShell),
      );

      expect(find.byType(ProfileMediaStrip), findsNothing);
    });
  });

  group('the hero starts at the top of the screen', () {
    for (final MapEntry(key: look, value: width) in _looks.entries) {
      testWidgets('$look: hero top is the body top, the tabs follow it, '
          'then pin under the app bar', (tester) async {
        final rig = ProfileTabletRig();
        await rig.pump(tester, width: width, flags: _fullFlags);

        expect(tester.getTopLeft(_hero).dy, 0);
        expect(
          tester.getTopLeft(find.byType(AppTabBar)).dy,
          closeTo(tester.getBottomLeft(_hero).dy, 0.5),
          reason: 'the tabs sit right under the hero',
        );

        await tester.drag(
          find.byType(NestedScrollView),
          const Offset(0, -2000),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.byType(AppTabBar)).dy,
          closeTo(kToolbarHeight, 0.5),
          reason: 'pinned under the app bar',
        );
      });
    }

    testWidgets('phone: the status bar inset is the hero\'s own padding', (
      tester,
    ) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: _phone, flags: _fullFlags);
      final before = tester.getTopLeft(find.text('DZEROTH')).dy;

      tester.view.padding = const FakeViewPadding(top: 40);
      tester.view.viewPadding = const FakeViewPadding(top: 40);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(_hero).dy, 0);
      expect(tester.getTopLeft(find.text('DZEROTH')).dy, before + 40);
    });

    testWidgets('a pushed profile has Back first in the hero\'s top row', (
      tester,
    ) async {
      final rig = ProfileTabletRig();
      await rig.pump(
        tester,
        location: '/home',
        width: _phone,
        flags: _fullFlags,
      );
      unawaited(rig.router.push('/profile/$kRigOtherHandle'));
      await tester.pumpAndSettle();

      final back = _inHero(
        find.byType(BackButton).evaluate().isEmpty
            ? find.byTooltip('Back')
            : find.byType(BackButton),
      );
      expect(back, findsOneWidget);
      expect(
        tester.getTopLeft(back).dx,
        lessThan(tester.getTopLeft(find.text('DZEROTH')).dx),
      );
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(rig.router.state.uri.path, '/home');
    });

    testWidgets('the profile at the root of the shell has no Back', (
      tester,
    ) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: _tablet, flags: _fullFlags);

      expect(find.byTooltip('Back'), findsNothing);
    });
  });

  group('ink and contrast in the hero', () {
    testWidgets('the stats and the website link have a Material over the '
        'gradient, with pearl ink', (tester) async {
      // The navy hero: tablet and desktop (the phone band is light).
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: _tablet, flags: _fullFlags);

      final material = tester.widget<Material>(
        find
            .ancestor(
              of: heroStat('followers'),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(material.type, MaterialType.transparency);
      final ink = tester.widget<InkWell>(
        find.descendant(
          of: heroStat('followers'),
          matching: find.byType(InkWell),
        ),
      );
      expect(ink.splashColor, AppProfileLayout.onDarkInk);
      expect(ink.focusColor, AppProfileLayout.onDarkInk);
      expect(ink.hoverColor, AppProfileLayout.onDarkInk);
    });

    testWidgets('the pair of pills is one height, and the Follow spinner '
        'is drawn in the pill\'s ink', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(
        tester,
        location: '/profile/$kRigOtherHandle',
        width: _phone,
        flags: _fullFlags,
        shareLinks: ShareLinks(origin: 'https://dzeroth.com'),
      );
      expect(
        tester.getSize(find.widgetWithText(OutlinedButton, 'Message')).height,
        greaterThanOrEqualTo(AppProfilePhone.buttonHeight),
      );

      await rig.pump(
        tester,
        location: '/profile/$kRigOtherHandle',
        width: _tablet,
        flags: _fullFlags,
      );
      // Follow is the x.com pill, 36dp and pale on the navy hero.
      final follow = find.widgetWithText(FollowPill, 'Follow');
      expect(tester.getSize(_inHero(follow)).height, 48);
      final fill =
          (tester
                      .widget<DecoratedBox>(
                        find
                            .descendant(
                              of: _inHero(follow),
                              matching: find.byType(DecoratedBox),
                            )
                            .first,
                      )
                      .decoration
                  as BoxDecoration)
              .color;
      expect(fill, const Color(0xFFEFF3F4));
      // A busy hero Follow draws its spinner in the pill's own ink.
      final pill = tester.widget<FollowPill>(follow);
      expect(pill.onDark, isTrue);
      expect(pill.large, isTrue);
    });
  });

  group('large text and big numbers', () {
    for (final MapEntry(key: look, value: width) in _looks.entries) {
      testWidgets('$look at 2.0: a 50-character name and 1,234,567 '
          'followers fit and no label is cut', (tester) async {
        final handle = tester.ensureSemantics();
        final rig = ProfileTabletRig()
          ..ownName = 'Bartholomew Montgomery-Featherstonehaugh III Esq'
          ..ownFollowers = 1234567;
        await rig.pump(
          tester,
          width: width,
          height: 1600,
          flags: _fullFlags,
          textScale: 2,
        );

        expect(tester.takeException(), isNull);
        final phone = width < 600;
        for (final label in ['Posts', 'Followers', 'Following']) {
          // The phone band draws "number label" as one line of rich text.
          final text = phone
              ? find.descendant(
                  of: heroStat(label.toLowerCase()),
                  matching: find.byType(RichText),
                )
              : find.descendant(of: _hero, matching: find.text(label));
          expect(text, findsOneWidget, reason: label);
          expect(
            tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
            isFalse,
            reason: '$label is not cut',
          );
          expectInsideHorizontally(tester, text, width);
        }
        expect(
          phone
              ? find.descendant(
                  of: heroStat('followers'),
                  matching: find.textContaining('1.23M', findRichText: true),
                )
              : find.descendant(of: _hero, matching: find.text('1.23M')),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('1234567 Followers'), findsOneWidget);
        expectInsideHorizontally(
          tester,
          find.descendant(
            of: _hero,
            matching: find.textContaining('Bartholomew'),
          ),
          width,
        );
        handle.dispose();
      });
    }

    testWidgets('1.0: a 50-character name wraps beside the avatar, counts are '
        'compact', (tester) async {
      final rig = ProfileTabletRig()..ownFollowers = 1234567;
      await rig.pump(tester, width: _phone, flags: _fullFlags);

      expect(
        find.descendant(
          of: heroStat('followers'),
          matching: find.textContaining('1.23M', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: heroStat('following'),
          matching: find.textContaining('34', findRichText: true),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the display name is a heading', (tester) async {
      final handle = tester.ensureSemantics();
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: _phone, flags: _fullFlags);

      expect(
        tester.getSemantics(
          find.descendant(of: _hero, matching: find.text('Alice A')),
        ),
        matchesSemantics(label: 'Alice A', isHeader: true),
      );
      handle.dispose();
    });
  });

  testWidgets('the app bar keeps its back-and-name fade over the hero', (
    tester,
  ) async {
    final rig = ProfileTabletRig();
    await rig.pump(tester, width: _phone, flags: _fullFlags);

    expect(find.byKey(const ValueKey('profile-appbar-name')), findsOneWidget);
    expect(find.byType(ProfileScreen), findsOneWidget);
  });

  group('Edit profile', () {
    for (final MapEntry(key: look, value: width) in _looks.entries) {
      testWidgets('$look: Edit profile actions in the shell', (tester) async {
        final rig = ProfileTabletRig();
        await rig.pump(
          tester,
          location: AppRouter.editProfilePath,
          width: width,
          flags: _fullFlags,
        );
        expect(find.text('Save'), findsOneWidget);
        expect(find.byTooltip('Close'), findsOneWidget);
        final preview = find.byTooltip(kEditProfilePreviewTitle);
        if (width < AppBreakpoints.mobile) {
          expect(preview, findsNothing);
          expect(find.text('Handle'), findsOneWidget);
        } else {
          await tester.tap(preview);
          await tester.pumpAndSettle();
          expect(find.byType(Dialog), findsOneWidget);
        }
      });
    }

    for (final MapEntry(key: look, value: width) in _looks.entries) {
      testWidgets(
        '$look: the avatar hangs over the full-width cover; Change photo '
        'only from 600',
        (tester) async {
          final rig = EditProfileRig(profile: editableProfile());
          await openEditProfile(
            tester,
            rig,
            flags: extrasFlags,
            size: Size(width, 900),
          );
          final phone = width < AppBreakpoints.mobile;
          final band = tester.getRect(
            phone
                ? find.byKey(const ValueKey('edit-profile-phone-cover'))
                : find.byType(ProfileCoverBand),
          );
          final avatar = tester.getRect(find.byType(AvatarEditor));
          expect(
            band.height,
            phone
                ? AppExplorePeopleLayout.editBandPhone
                : AppExplorePeopleLayout.editBandWide,
          );
          // Half the avatar over the band's bottom edge, the rest below it.
          expect(avatar.top, lessThan(band.bottom));
          expect(avatar.bottom, greaterThan(band.bottom));
          final column = tester.getRect(find.byType(ListView));
          expect(band.left, column.left);
          expect(band.width, column.width);
          if (phone) {
            expect(avatar.size, const Size.square(88));
            expect(avatar.center.dy, band.bottom);
          }
          expect(
            find.widgetWithText(OutlinedButton, 'Change photo'),
            phone ? findsNothing : findsOneWidget,
          );
        },
      );
    }

    testWidgets('Save sends the edit at every width', (tester) async {
      for (final width in _looks.values) {
        final rig = EditProfileRig(profile: editableProfile());
        await openEditProfile(tester, rig, size: Size(width, 900));
        await tester.enterText(
          find.byKey(const ValueKey('field-Display name')),
          'Kaif S',
        );
        await tester.pump();
        await tester.tap(find.widgetWithText(AppPillButton, 'Save'));
        await tester.pumpAndSettle();
        expect(rig.repo.calls.single.displayName, 'Kaif S', reason: '$width');
      }
    });

    testWidgets('the photo can be changed at every width', (tester) async {
      for (final width in _looks.values) {
        final rig = EditProfileRig(profile: editableProfile());
        await openEditProfile(
          tester,
          rig,
          flags: extrasFlags,
          size: Size(width, 900),
        );
        await tester.tap(find.byType(AvatarEditor));
        await tester.pumpAndSettle();
        expect(rig.picker.calls, 1, reason: '$width');
        if (width >= 600) {
          await tester.tap(find.widgetWithText(OutlinedButton, 'Change photo'));
          await tester.pumpAndSettle();
          expect(rig.picker.calls, 2, reason: '$width');
        }
      }
    });

    testWidgets('Close asks before discarding an edit at every width', (
      tester,
    ) async {
      for (final width in _looks.values) {
        final rig = EditProfileRig(profile: editableProfile());
        await openEditProfile(tester, rig, size: Size(width, 900));
        await tester.enterText(
          find.byKey(const ValueKey('field-Display name')),
          'Kaif S',
        );
        await tester.pump();
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.text('Discard changes?'), findsOneWidget, reason: '$width');
        await tester.tap(find.text('Discard'));
        await tester.pumpAndSettle();
        expect(find.text('settings'), findsOneWidget, reason: '$width');
      }
    });

    testWidgets('"How others see you" opens on tablet and desktop', (
      tester,
    ) async {
      for (final width in [_tablet, _desktop]) {
        final rig = EditProfileRig(profile: editableProfile());
        await openEditProfile(tester, rig, size: Size(width, 900));
        await tester.tap(find.byTooltip(kEditProfilePreviewTitle));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget, reason: '$width');
        await tester.tap(find.widgetWithText(TextButton, 'Close'));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('phone at text scale 2.0: nothing overflows', (tester) async {
      final rig = EditProfileRig(
        profile: editableProfile(location: 'Pune', website: 'https://a.co'),
      );
      await openEditProfile(
        tester,
        rig,
        flags: extrasFlags,
        size: const Size(_phone, 844),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      await reveal(tester, find.byKey(const ValueKey('field-Website')));
      expect(tester.takeException(), isNull);
    });
  });

  group('Edit profile screenshots', () {
    setUpAll(() async {
      if (_screenshots) await loadAppFonts();
    });
    for (final brightness in Brightness.values) {
      for (final MapEntry(key: look, value: width) in _looks.entries) {
        testWidgets('edit-profile $look ${brightness.name}', (tester) async {
          useFailingImageCache();
          final rig = ProfileTabletRig();
          await rig.pump(
            tester,
            location: AppRouter.editProfilePath,
            width: width,
            height: width < 600 ? 844 : 900,
            flags: _fullFlags,
            brightness: brightness,
          );
          await _capture(tester, 'edit-profile-$look-${brightness.name}');
        }, skip: !_screenshots);
      }
    }
  });

  group('Profile screenshots', () {
    setUpAll(() async {
      if (_screenshots) await loadAppFonts();
    });
    for (final brightness in Brightness.values) {
      for (final MapEntry(key: look, value: width) in _looks.entries) {
        testWidgets('profile $look ${brightness.name}', (tester) async {
          useFailingImageCache();
          final rig = ProfileTabletRig();
          await rig.pump(
            tester,
            width: width,
            height: width < 600 ? 844 : 900,
            flags: _fullFlags,
            brightness: brightness,
          );
          await _capture(tester, 'profile-$look-${brightness.name}');
        }, skip: !_screenshots);
      }
    }
  });
}
