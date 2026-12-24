import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dzeroth/core/share/native_share.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/profile/presentation/profile_screen.dart';
import 'package:dzeroth/features/profile/presentation/widgets/avatar_editor.dart';
import 'package:dzeroth/features/profile/presentation/widgets/edit_profile_preview.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_header.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_media_strip.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_scene.dart';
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
import '../../../../support/helpers/ui_tooltip_finder.dart';
import '../../../../support/rigs/profile_tablet_rig.dart';

/// Profile on phone, tablet and desktop over one set of data, actions and gates. The flag
/// modes and the pane rows live in `profile_tablet_test.dart`.

const _phone = 390.0;
const _bandA = 744.0;
const _tablet = 1024.0;
const _desktop = 1440.0;

const _looks = <String, double>{
  'phone': _phone,
  'tablet band A': _bandA,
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

Finder get _header => find.byType(ProfileHeader);

/// The header's avatar: the first one on the page.
double _avatarSize(WidgetTester tester) =>
    tester.getSize(inProfilePage(find.byType(AppAvatar)).first).width;

/// [finder] inside the header (the desktop side column has Follow buttons too).
Finder _inHeader(Finder finder) =>
    find.descendant(of: _header, matching: finder);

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
        testWidgets('the header reads name, handle, bio, meta, counts', (
          tester,
        ) async {
          final rig = ProfileTabletRig();
          await rig.pump(
            tester,
            width: width,
            flags: _fullFlags,
            brightness: brightness,
          );

          final tops = [
            for (final text in [
              'Alice A',
              '@alice',
              'Bio of Alice A.',
              'Mumbai, India',
            ])
              tester.getTopLeft(_inHeader(find.text(text))).dy,
            tester.getTopLeft(heroStat('followers')).dy,
          ];
          expect(tops, [...tops]..sort());
          // Beside it, or under it in the tests' wide font on a phone.
          final (followers, following) = (
            tester.getTopLeft(heroStat('followers')),
            tester.getTopLeft(heroStat('following')),
          );
          expect(
            following.dy > followers.dy || following.dx > followers.dx,
            isTrue,
          );
          expect(
            _inHeader(find.widgetWithText(AppPillButton, 'Edit profile')),
            findsOneWidget,
          );
          expect(_inHeader(find.byUiTooltip('Settings')), findsOneWidget);
          expect(
            _avatarSize(tester),
            width < 600
                ? AppProfileLayout.avatarPhone
                : AppProfileLayout.avatarWide,
          );
        });

        testWidgets(
          'tabs follow the header, Posts selected, with a Pinned-free '
          'feed',
          (tester) async {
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
              greaterThan(tester.getBottomLeft(_header).dy - 1),
            );
          },
        );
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

        testWidgets('Message then Follow beside the photo, the menu on the '
            'drawing, no Edit profile and no Settings', (tester) async {
          await pumpOther(tester);

          expect(_inHeader(find.text('Edit profile')), findsNothing);
          expect(find.byUiTooltip('Settings'), findsNothing);
          expect(
            _inHeader(find.bySemanticsLabel('More options')),
            findsOneWidget,
          );
          final message = _inHeader(
            find.byTooltip('Message @$kRigOtherHandle'),
          );
          expect(message, findsOneWidget);
          expectMinTarget(tester, message, reason: 'Message');
          final follow = _inHeader(find.widgetWithText(FollowPill, 'Follow'));
          expect(tester.getSize(follow).height, 48);
          expect(tester.widget<FollowPill>(follow).primary, isTrue);
          expect(
            tester.getCenter(message).dx,
            lessThan(tester.getCenter(follow).dx),
          );
        });

        testWidgets('the overflow menu holds Block, Mute, Lists and '
            'Report', (tester) async {
          await pumpOther(tester);

          await tester.tap(find.bySemanticsLabel('More options'));
          await tester.pumpAndSettle();

          expect(find.text('Block'), findsOneWidget);
          expect(find.text('Mute'), findsOneWidget);
          expect(find.text('Add or remove from Lists'), findsOneWidget);
          expect(find.text('Report @$kRigOtherHandle'), findsOneWidget);
        });

        testWidgets('Message off: Follow stays right-aligned', (tester) async {
          await pumpOther(tester, flags: {..._fullFlags}..remove('messaging'));

          expect(
            _inHeader(find.byTooltip('Message @$kRigOtherHandle')),
            findsNothing,
          );
          final follow = _inHeader(find.widgetWithText(FollowPill, 'Follow'));
          expect(
            tester.getRect(follow).right,
            greaterThanOrEqualTo(tester.getRect(_header).right - 24),
          );
        });

        testWidgets('graph off: no Follow, Message and the menu '
            'stay', (tester) async {
          await pumpOther(tester, flags: {..._fullFlags}..remove('graph'));

          expect(_inHeader(find.text('Follow')), findsNothing);
          expect(
            _inHeader(find.byTooltip('Message @$kRigOtherHandle')),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: _header,
              matching: find.bySemanticsLabel('More options'),
            ),
            findsOneWidget,
          );
        });

        testWidgets('blocked: the banner replaces the counts, the menu stays, '
            'Follow and Message go', (tester) async {
          final rig = ProfileTabletRig()..blocking = true;
          await pumpOther(tester, rig: rig);

          expect(
            find.descendant(
              of: _header,
              matching: find.text('You blocked @$kRigOtherHandle'),
            ),
            findsOneWidget,
          );
          expect(find.text('Unblock'), findsOneWidget);
          expect(heroStat('followers'), findsNothing);
          expect(_inHeader(find.text('Follow')), findsNothing);
          expect(
            _inHeader(find.byTooltip('Message @$kRigOtherHandle')),
            findsNothing,
          );
          expect(
            find.descendant(
              of: _header,
              matching: find.bySemanticsLabel('More options'),
            ),
            findsOneWidget,
          );
        });

        testWidgets('protected: the header stays, the posts give way to the '
            'protected view', (tester) async {
          final rig = ProfileTabletRig()..otherProtected = true;
          await pumpOther(tester, rig: rig);

          expect(_header, findsOneWidget);
          expect(
            find.descendant(of: _header, matching: find.text('Kaif Shaik')),
            findsOneWidget,
          );
          expect(find.textContaining('protected'), findsWidgets);
        });
      });
    }
  }

  group('flag modes keep the header (phone, tablet and desktop)', () {
    for (final MapEntry(key: look, value: width) in _looks.entries) {
      for (final MapEntry(key: mode, value: flags)
          in kProfileFlagModes.entries) {
        testWidgets('$look, $mode: header, counts and tabs', (tester) async {
          final rig = ProfileTabletRig();
          await rig.pump(tester, width: width, flags: flags);

          expect(_header, findsOneWidget);
          expect(heroStat('followers'), findsOneWidget);
          expect(heroStat('following'), findsOneWidget);
          expect(inProfilePage(find.byType(AppTabBar)), findsOneWidget);
        });
      }

      testWidgets('$look: posts off: the coming-soon body', (tester) async {
        final rig = ProfileTabletRig();
        await rig.pump(
          tester,
          width: width,
          flags: {...kProfileTabletFlags}..remove('posts'),
        );

        expect(_header, findsOneWidget);
        expect(heroStat('followers'), findsOneWidget);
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
        expect(_header, findsOneWidget);
      });
    }
  });

  group('Share profile', () {
    testWidgets('without share links there is no Share anywhere', (
      tester,
    ) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: _phone, flags: _fullFlags);

      expect(find.byUiTooltip('Share profile'), findsNothing);
    });

    for (final MapEntry(key: look, value: width) in _looks.entries) {
      testWidgets('$look: Share offers the handle link', (tester) async {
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

        await tester.tap(find.byUiTooltip('Share profile'));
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

    testWidgets("another person's profile has Share too", (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(
        tester,
        location: '/profile/$kRigOtherHandle',
        width: _phone,
        flags: _fullFlags,
        shareLinks: ShareLinks(origin: 'https://dzeroth.com'),
      );

      expect(find.byUiTooltip('Share profile'), findsOneWidget);
    });
  });

  group('desktop: the side column carries the Media grid', () {
    testWidgets('Media then You might like, beside the header', (tester) async {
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
        greaterThan(tester.getTopRight(_header).dx),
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
  });

  group('the header starts at the top of the screen', () {
    for (final MapEntry(key: look, value: width) in _looks.entries) {
      testWidgets('$look: its top is the body top, the tabs follow it, '
          'then pin under the app bar', (tester) async {
        final rig = ProfileTabletRig();
        await rig.pump(tester, width: width, flags: _fullFlags);

        expect(tester.getTopLeft(_header).dy, 0);
        expect(
          tester.getTopLeft(find.byType(AppTabBar)).dy,
          closeTo(tester.getBottomLeft(_header).dy, 0.5),
          reason: 'the tabs sit right under the header',
        );

        await tester.drag(
          find.byType(NestedScrollView),
          const Offset(0, -2000),
        );
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.byType(AppTabBar)).dy,
          closeTo(kToolbarHeight, 0.5),
          reason: 'pinned under the app bar',
        );
      });
    }

    testWidgets('phone: the drawing runs under the status bar, its '
        'buttons below it', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: _phone, flags: _fullFlags);
      final before = tester.getTopLeft(find.byUiTooltip('Settings')).dy;

      tester.view.padding = const FakeViewPadding(top: 40);
      tester.view.viewPadding = const FakeViewPadding(top: 40);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(_header).dy, 0);
      expect(tester.getTopLeft(find.byUiTooltip('Settings')).dy, before + 40);
    });

    testWidgets('a pushed profile has Back on the drawing', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(
        tester,
        location: '/home',
        width: _phone,
        flags: _fullFlags,
      );
      unawaited(rig.router.push('/profile/$kRigOtherHandle'));
      await tester.pumpAndSettle();

      final back = _inHeader(find.byUiTooltip('Back'));
      expect(back, findsOneWidget);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(rig.router.state.uri.path, '/home');
    });

    testWidgets('the profile at the root of the shell has no Back', (
      tester,
    ) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: _tablet, flags: _fullFlags);

      expect(find.byUiTooltip('Back'), findsNothing);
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
        for (final stat in ['followers', 'following']) {
          final text = find.descendant(
            of: heroStat(stat),
            matching: find.byType(RichText),
          );
          expect(
            tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
            isFalse,
            reason: '$stat is not cut',
          );
          expectInsideHorizontally(tester, text, width);
        }
        expect(find.text('1.23M followers'), findsOneWidget);
        expect(find.bySemanticsLabel('1234567 followers'), findsOneWidget);
        expectInsideHorizontally(
          tester,
          find.descendant(
            of: _header,
            matching: find.textContaining('Bartholomew'),
          ),
          width,
        );
        handle.dispose();
      });
    }

    testWidgets('the display name is a heading', (tester) async {
      final handle = tester.ensureSemantics();
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: _phone, flags: _fullFlags);

      expect(
        tester.getSemantics(
          find.descendant(of: _header, matching: find.text('Alice A')),
        ),
        matchesSemantics(label: 'Alice A', isHeader: true),
      );
      handle.dispose();
    });
  });

  testWidgets('the app bar keeps its back-and-name fade over the header', (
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
                : find.byType(AppScene),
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
            find.widgetWithText(AppPillButton, 'Change photo'),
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
          await tester.tap(find.widgetWithText(AppPillButton, 'Change photo'));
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
        await tester.tap(find.widgetWithText(AppPillButton, 'Close'));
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
      await reveal(tester, find.byKey(const ValueKey('edit-links-row')));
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
