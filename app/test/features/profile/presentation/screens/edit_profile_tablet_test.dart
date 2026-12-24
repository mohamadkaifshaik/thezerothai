import 'dart:async';

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/profile/presentation/edit_profile_screen.dart';
import 'package:dzeroth/features/profile/presentation/profile_screen.dart';
import 'package:dzeroth/features/profile/presentation/widgets/edit_profile_preview.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_header.dart';
import 'package:dzeroth/features/search/presentation/widgets/search/app_search_field.dart';
import 'package:dzeroth/features/settings/presentation/settings_screen.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import '../../../../support/rigs/profile_tablet_rig.dart';
import '../../../../support/rigs/tablet_modal_harness.dart'
    show openDialogRect, tabletContentRect;

const _widths = <double>[360, 599, 600, 839, 840, 1024, 1199, 1200];

bool _tabletFlags(Set<String> flags) => true;

bool _bandB(double w) =>
    w >= AppBreakpoints.expanded && w < AppBreakpoints.desktop;

/// The header's "How others see you" action.
Finder _previewAction() => find.descendant(
  of: find.byType(EditProfileScreen),
  matching: find.byTooltip(kEditProfilePreviewTitle),
);

Finder _close() => find.descendant(
  of: find.byType(EditProfileScreen),
  matching: find.byTooltip('Close'),
);

Finder _inPreview(Finder finder) =>
    find.descendant(of: find.byType(EditProfilePreview), matching: finder);

Future<void> _openPreview(WidgetTester tester) async {
  await tester.tap(_previewAction());
  await tester.pumpAndSettle();
  expect(find.text(kEditProfilePreviewTitle), findsOneWidget);
}

Finder _field(String label) => find.byKey(ValueKey('field-$label'));

void main() {
  group('Edit profile: the header action, widths', () {
    for (final MapEntry(key: mode, value: flags) in kProfileFlagModes.entries) {
      for (final w in _widths) {
        testWidgets('$mode at $w: responsive Edit profile header', (
          tester,
        ) async {
          final rig = ProfileTabletRig();
          await rig.pump(
            tester,
            width: w,
            flags: flags,
            location: AppRouter.editProfilePath,
          );
          expect(tester.takeException(), isNull);
          expect(find.byType(EditProfileScreen), findsOneWidget);
          expect(
            _previewAction(),
            w >= AppBreakpoints.mobile && w < AppBreakpoints.desktop
                ? findsOneWidget
                : findsNothing,
          );
          // Close and Save are there in every mode.
          expect(_close(), findsOneWidget);
          expect(find.text('Save'), findsOneWidget);
          // Band B on the tablet layout (T4) and the desktop master-detail
          // (`ui_shell`, >= 1200): the Settings categories beside it, never
          // a context pane.
          final desktop = true && w >= 1200;
          expect(
            find.byType(SettingsCategoriesPane),
            (_tabletFlags(flags) && _bandB(w)) || desktop
                ? findsOneWidget
                : findsNothing,
          );
        });
      }
    }
  });

  group('Edit profile: "How others see you"', () {
    for (final w in <double>[600, 744, 839, 840, 1024, 1199]) {
      testWidgets('at $w: a D 560 dialog on the content area, the saved '
          'profile, Close', (tester) async {
        final rig = ProfileTabletRig();
        await rig.pump(tester, width: w, location: AppRouter.editProfilePath);
        await _openPreview(tester);
        expect(tester.takeException(), isNull);

        final content = tabletContentRect(Size(w, 900));
        final dialog = openDialogRect(tester);
        final max = (content.width - 48).clamp(0, AppSize.dialogMax);
        expect(dialog.width, lessThanOrEqualTo(max + 0.5));
        expect(dialog.center.dx, closeTo(content.center.dx, 1));

        expect(_inPreview(find.byType(ProfileHeader)), findsOneWidget);
        expect(_inPreview(find.text('@$kRigOwnHandle')), findsOneWidget);
        expect(_inPreview(find.text('Bio of Alice A.')), findsOneWidget);
        // No controls: no Edit profile, Follow or menu.
        expect(_inPreview(find.text('Edit profile')), findsNothing);
        expect(_inPreview(find.byType(PopupMenuButton<String>)), findsNothing);
        expect(_inPreview(find.text('Follow')), findsNothing);
        // Nothing unsaved yet: no line about it.
        expect(find.text(kEditProfilePreviewUnsaved), findsNothing);

        final close = find.widgetWithText(AppPillButton, 'Close');
        expect(tester.getSize(close).height, greaterThanOrEqualTo(48));
        await tester.tap(close);
        await tester.pumpAndSettle();
        expect(find.text(kEditProfilePreviewTitle), findsNothing);
        expect(find.byType(EditProfileScreen), findsOneWidget);
      });
    }

    testWidgets('it shows the form as typed, and says so', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: 1024, location: AppRouter.editProfilePath);
      await tester.enterText(_field('Display name'), '  Alice B  ');
      await tester.enterText(_field('Bio'), '');
      await tester.enterText(_field('Location'), 'Pune');
      await tester.pumpAndSettle();
      await _openPreview(tester);

      expect(find.text(kEditProfilePreviewUnsaved), findsOneWidget);
      final header = tester.widget<ProfileHeader>(
        _inPreview(find.byType(ProfileHeader)),
      );
      expect(header.profile.displayName, 'Alice B');
      expect(header.profile.bio, isEmpty);
      expect(header.profile.location, 'Pune');
      // Kept from the saved profile.
      expect(header.profile.handle, kRigOwnHandle);
      expect(header.profile.followersCount.toInt(), 12);
      // An empty optional field draws nothing.
      expect(_inPreview(find.text('Bio of Alice A.')), findsNothing);
      expect(_inPreview(find.textContaining('Pune')), findsOneWidget);
    });

    testWidgets('desktop: the profile stands under the form and follows it', (
      tester,
    ) async {
      final rig = ProfileTabletRig();
      await rig.pump(
        tester,
        width: 1440,
        height: 1600,
        location: AppRouter.editProfilePath,
      );
      expect(_previewAction(), findsNothing);
      expect(find.text(kEditProfilePreviewTitle), findsOneWidget);
      await tester.enterText(_field('Display name'), 'Alice B');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ProfileHeader>(_inPreview(find.byType(ProfileHeader)))
            .profile
            .displayName,
        'Alice B',
      );
    });

    testWidgets('an empty name cannot be saved: others keep the saved one', (
      tester,
    ) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: 744, location: AppRouter.editProfilePath);
      await tester.enterText(_field('Display name'), '   ');
      await tester.pumpAndSettle();
      await _openPreview(tester);
      expect(
        tester
            .widget<ProfileHeader>(_inPreview(find.byType(ProfileHeader)))
            .profile
            .displayName,
        'Alice A',
      );
    });

    testWidgets('the real header: the name w800 and '
        'the phone-size avatar', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: 1024, location: AppRouter.editProfilePath);
      await _openPreview(tester);
      final theme = Theme.of(tester.element(find.byType(EditProfilePreview)));

      final name = tester.widget<RichText>(
        _inPreview(
          find.byWidgetPredicate(
            (w) => w is RichText && w.text.toPlainText().startsWith('Alice A'),
          ),
        ),
      );
      final style = name.text.style!;
      expect(style.fontWeight, FontWeight.w800);
      // The preview is narrower than 600: the phone look.
      expect(style.fontSize, AppProfileLayout.namePhone);
      expect(style.fontFamily, theme.textTheme.titleLarge!.fontFamily);

      final avatar = tester.getRect(_inPreview(find.byType(AppAvatar)));
      // The narrow preview uses the phone's avatar.
      expect(avatar.width, AppProfileLayout.avatarPhone);
      // It sits inside the preview's frame.
      final frame = tester.getRect(find.byType(EditProfilePreview));
      expect(avatar.top, greaterThan(frame.top));
      expect(avatar.bottom, lessThan(frame.bottom));
    });

    testWidgets('inert: the counts and the website open nothing and are not '
        'buttons or links', (tester) async {
      final semantics = tester.ensureSemantics();
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: 1024, location: AppRouter.editProfilePath);
      await _openPreview(tester);

      final followers = _inPreview(find.bySemanticsLabel('12 followers'));
      expect(followers, findsOneWidget);
      final node = tester.getSemantics(followers);
      expect(node.flagsCollection.isButton, isFalse);
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
      final website = tester.getSemantics(
        _inPreview(find.bySemanticsLabel('Website · example.com')),
      );
      expect(website.flagsCollection.isLink, isFalse);
      expect(
        website.getSemanticsData().hasAction(SemanticsAction.tap),
        isFalse,
      );

      await tester.tap(followers);
      await tester.pumpAndSettle();
      expect(rig.uri.path, AppRouter.editProfilePath);
      expect(find.text(kEditProfilePreviewTitle), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('Escape closes it and focus returns to Preview; the header '
        'reads Close, Preview, Save', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: 1024, location: AppRouter.editProfilePath);
      await tester.enterText(_field('Display name'), 'Alice B');
      await tester.pumpAndSettle();

      FocusNode nodeOf(Finder inside) => Focus.of(tester.element(inside.first));
      final close = nodeOf(
        find.descendant(of: _close(), matching: find.byIcon(Icons.close)),
      );
      final preview = nodeOf(
        find.descendant(
          of: _previewAction(),
          matching: find.byIcon(Icons.visibility_outlined),
        ),
      );
      final save = nodeOf(
        find.descendant(
          of: find.byType(EditProfileScreen),
          matching: find.text('Save'),
        ),
      );
      close.requestFocus();
      await tester.pump();
      expect(FocusManager.instance.primaryFocus, close);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus, preview);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus, save);

      // Back to Preview, and open it from the keyboard.
      preview.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text(kEditProfilePreviewTitle), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text(kEditProfilePreviewTitle), findsNothing);
      expect(FocusManager.instance.primaryFocus, preview);
    });

    for (final (w, h) in [(600.0, 960.0), (840.0, 1194.0), (1024.0, 768.0)]) {
      for (final brightness in Brightness.values) {
        testWidgets('text scale 2.0 at $w x $h (${brightness.name}): the '
            'header and the dialog have no overflow and 48 dp targets', (
          tester,
        ) async {
          final rig = ProfileTabletRig();
          await rig.pump(
            tester,
            width: w,
            height: h,
            textScale: 2,
            brightness: brightness,
            location: AppRouter.editProfilePath,
          );
          expect(tester.takeException(), isNull);
          expect(
            tester.getSize(_previewAction()).height,
            greaterThanOrEqualTo(48),
          );
          await tester.tap(_previewAction());
          await tester.pumpAndSettle();
          expect(find.text(kEditProfilePreviewTitle), findsOneWidget);
          expect(tester.takeException(), isNull);
          final dialog = openDialogRect(tester);
          expect(dialog.bottom, lessThanOrEqualTo(h));
          final close = find.widgetWithText(AppPillButton, 'Close');
          await tester.ensureVisible(close);
          expect(tester.getSize(close).height, greaterThanOrEqualTo(48));
        });
      }
    }

    testWidgets('RTL at 1024: the dialog is centred on the content area', (
      tester,
    ) async {
      final rig = ProfileTabletRig();
      await rig.pump(
        tester,
        width: 1024,
        textDirection: TextDirection.rtl,
        location: AppRouter.editProfilePath,
      );
      await _openPreview(tester);
      final content = tabletContentRect(
        const Size(1024, 900),
        textDirection: TextDirection.rtl,
      );
      expect(openDialogRect(tester).center.dx, closeTo(content.center.dx, 1));
      // The avatar sits at the start (right) edge of the preview.
      final frame = tester.getRect(find.byType(EditProfilePreview));
      final avatar = tester.getRect(_inPreview(find.byType(AppAvatar)));
      expect(frame.right - avatar.right, lessThan(frame.width / 3));
    });

    testWidgets('pushed from the profile at 1024: no pane and no Settings '
        'list beside it, the Preview action, back to the profile', (
      tester,
    ) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: 1024);
      await tester.tap(find.widgetWithText(AppPillButton, 'Edit profile'));
      await tester.pumpAndSettle();
      expect(find.byType(EditProfileScreen), findsOneWidget);
      expect(find.byType(SettingsCategoriesPane), findsNothing);
      expect(_previewAction(), findsOneWidget);
      await tester.tap(_close());
      await tester.pumpAndSettle();
      expect(rig.uri.path, AppRouter.profilePath(kRigOwnHandle));
    });

    testWidgets('the own profile pushed over Home, then Edit profile: no '
        'pane, not the Home one', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: 1024, location: AppRouter.homePath);
      unawaited(rig.router.push(AppRouter.profileByIdPath(kRigOwnId)));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);

      await tester.tap(find.widgetWithText(AppPillButton, 'Edit profile'));
      await tester.pumpAndSettle();
      expect(find.byType(EditProfileScreen), findsOneWidget);
      expect(find.byType(AppSearchField), findsNothing);
      expect(find.text("Talked about today"), findsNothing);

      await tester.tap(_close());
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
    });
  });

  group('Edit profile: state across resizes', () {
    testWidgets('the same field and text across 839/840/1199/1200/599/600/'
        '1024; Preview from the header on a tablet', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: 839, location: AppRouter.editProfilePath);
      await tester.enterText(_field('Display name'), 'Alice B');
      await tester.pumpAndSettle();
      EditableTextState field() => tester.state<EditableTextState>(
        find.descendant(
          of: _field('Display name'),
          matching: find.byType(EditableText),
        ),
      );
      final before = field();
      for (final w in <double>[840, 1199, 1200, 599, 600, 1024]) {
        await rig.resize(tester, w);
        expect(tester.takeException(), isNull, reason: '$w');
        expect(field(), same(before), reason: '$w');
        expect(field().textEditingValue.text, 'Alice B', reason: '$w');
        expect(
          _previewAction(),
          w >= AppBreakpoints.mobile && w < AppBreakpoints.desktop
                ? findsOneWidget
                : findsNothing,
          reason: '$w',
        );
      }
    });

    testWidgets('an open preview stays open across 744/1024/1199 and follows '
        'the form', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: 744, location: AppRouter.editProfilePath);
      await tester.enterText(_field('Display name'), 'Alice B');
      await tester.pumpAndSettle();
      await _openPreview(tester);
      for (final w in <double>[1024, 1199, 744]) {
        await rig.resize(tester, w);
        expect(tester.takeException(), isNull, reason: '$w');
        expect(find.text(kEditProfilePreviewTitle), findsOneWidget);
        final content = tabletContentRect(Size(w, 900));
        expect(
          openDialogRect(tester).center.dx,
          closeTo(content.center.dx, 1),
          reason: '$w',
        );
        expect(
          tester
              .widget<ProfileHeader>(_inPreview(find.byType(ProfileHeader)))
              .profile
              .displayName,
          'Alice B',
        );
      }
    });
  });

  group('Edit profile: the discard confirm (D 280-400)', () {
    for (final w in <double>[700, 1024]) {
      testWidgets('at $w: 280-400 wide on the content area; Escape keeps '
          'editing', (tester) async {
        final rig = ProfileTabletRig();
        await rig.pump(tester, width: w, location: AppRouter.editProfilePath);
        await tester.enterText(_field('Display name'), 'Alice B');
        await tester.pumpAndSettle();
        await tester.tap(_close());
        await tester.pumpAndSettle();
        expect(find.text('Discard changes?'), findsOneWidget);
        final dialog = openDialogRect(tester);
        expect(dialog.width, inInclusiveRange(280, 400));
        final content = tabletContentRect(Size(w, 900));
        expect(dialog.center.dx, closeTo(content.center.dx, 1));

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text('Discard changes?'), findsNothing);
        expect(find.byType(EditProfileScreen), findsOneWidget);
        expect(find.text('Alice B'), findsOneWidget);
      });
    }
  });
}
