import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/profile/presentation/profile_edit_error_messages.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/rigs/edit_profile_harness.dart';
import '../../../../support/fixtures/media_fixtures.dart';
import '../../../../support/fixtures/profile_edit_fixtures.dart';
import '../../../../support/rigs/theme_harness.dart';

/// The location and website fields of Edit profile: counters in code
/// points, local checks as inline errors, the host preview, and the server's
/// VALIDATION answers as inline errors, at 360/600/1200 dp.
void main() {
  setUpAll(() {
    registerMediaFallbacks();
    registerFallbackValue(const OnboardingRefreshRequested());
  });

  Finder field(String label) => find.byKey(ValueKey('field-$label'));
  Finder save() => find.widgetWithText(AppPillButton, 'Save');
  bool saveEnabled(WidgetTester tester) =>
      tester.widget<AppPillButton>(save()).onPressed != null;

  // The counter is announced as part of the field's own semantics.
  String label(WidgetTester tester, String fieldLabel) =>
      tester.getSemantics(field(fieldLabel)).label;

  Future<void> type(WidgetTester tester, String label, String text) async {
    await reveal(tester, field(label));
    await tester.enterText(field(label), text);
    await tester.pump();
  }

  testWidgets('phone status validates, saves, and can be cleared', (
    tester,
  ) async {
    final rig = EditProfileRig(profile: editableProfile());
    await openEditProfile(tester, rig);
    await type(tester, 'Status', 'a' * 31);
    expect(find.text('31/30'), findsOneWidget);
    expect(find.text('At most 30 characters.'), findsOneWidget);
    expect(saveEnabled(tester), isFalse);

    await type(tester, 'Status', '  On a walk  ');
    await tester.tap(save());
    await tester.pumpAndSettle();
    expect(rig.repo.calls.single.profileStatus, 'On a walk');
    expect(rig.repo.profile.profileStatus, 'On a walk');
    expect(rig.repo.calls.single.displayName, isNull);
    expect(rig.repo.calls.single.bio, isNull);

    final reopened = EditProfileRig(profile: rig.repo.profile);
    await openEditProfile(tester, reopened);
    expect(find.text('On a walk'), findsOneWidget);
    await type(tester, 'Status', '');
    await tester.tap(save());
    await tester.pumpAndSettle();
    expect(reopened.repo.calls.single.profileStatus, '');
  });

  testWidgets('changing the handle from Edit profile keeps the draft', (
    tester,
  ) async {
    final rig = EditProfileRig(profile: editableProfile());
    await openEditProfile(tester, rig);
    await type(tester, 'Status', 'On a walk');
    await reveal(tester, find.text('Handle'));
    await tester.tap(find.text('Handle'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'kaif_new');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(save());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppPillButton, 'Change handle'));
    await tester.pumpAndSettle();

    expect(find.text('@kaif_new'), findsOneWidget);
    expect(find.text('On a walk'), findsOneWidget);
    expect(rig.repo.calls, isEmpty);
    expect(saveEnabled(tester), isTrue);
  });

  for (final width in kMatrixWidths) {
    final size = Size(width, 900);

    group('at ${width.toInt()}dp', () {
      testWidgets('location: the counter counts code points and 31 is over', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final rig = EditProfileRig(profile: editableProfile());
        await openEditProfile(tester, rig, flags: extrasFlags, size: size);

        await type(
          tester,
          'Location',
          String.fromCharCodes([0x1F600, 0x1F600]),
        );
        expect(label(tester, 'Location'), contains('Characters remaining: 28'));

        await type(tester, 'Location', 'a' * 31);
        expect(find.text('At most 30 characters.'), findsOneWidget);
        expect(
          label(tester, 'Location'),
          contains('Characters over the limit: 1'),
        );
        expect(saveEnabled(tester), isFalse);

        await type(tester, 'Location', 'a' * 30);
        expect(find.text('At most 30 characters.'), findsNothing);
        expect(saveEnabled(tester), isTrue);
        semantics.dispose();
      });

      Future<void> editWebsiteViaLinks(
        WidgetTester tester,
        String value, {
        bool saveModal = true,
      }) async {
        final linksRow = find.byKey(const ValueKey('edit-links-row'));
        await tester.ensureVisible(linksRow);
        await tester.pumpAndSettle();
        await tester.tap(linksRow);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('edit-links-website')),
          value,
        );
        await tester.pump();
        if (saveModal) {
          await tester.tap(find.byKey(const ValueKey('edit-links-save')));
          await tester.pumpAndSettle();
        }
      }

      testWidgets('website: invalid shows inline in Links modal, valid saves', (
        tester,
      ) async {
        final rig = EditProfileRig(profile: editableProfile());
        await openEditProfile(tester, rig, flags: extrasFlags, size: size);

        await editWebsiteViaLinks(tester, 'example', saveModal: false);
        expect(
          find.text(
            'Enter a web address that starts with https:// or http://.',
          ),
          findsOneWidget,
        );
        expect(
          tester
              .widget<AppPillButton>(
                find.byKey(const ValueKey('edit-links-save')),
              )
              .onPressed,
          isNull,
        );

        await tester.enterText(
          find.byKey(const ValueKey('edit-links-website')),
          'https://Example.com/about',
        );
        await tester.pump();
        expect(
          tester
              .widget<AppPillButton>(
                find.byKey(const ValueKey('edit-links-save')),
              )
              .onPressed,
          isNotNull,
        );
        await tester.tap(find.byKey(const ValueKey('edit-links-save')));
        await tester.pumpAndSettle();
        expect(saveEnabled(tester), isTrue);
        expect(find.text('example.com'), findsOneWidget);
      });

      testWidgets(
        'Save adds HTTPS to a bare domain and sends only that field',
        (tester) async {
          final rig = EditProfileRig(
            profile: editableProfile(location: 'Pune'),
          );
          await openEditProfile(tester, rig, flags: extrasFlags, size: size);

          await editWebsiteViaLinks(tester, '  example.com  ');
          await tester.tap(save());
          await tester.pumpAndSettle();

          final call = rig.repo.calls.single;
          expect(call.website, 'https://example.com');
          expect(call.location, isNull);
          expect(call.displayName, isNull);
          expect(find.text('settings'), findsOneWidget);
        },
      );

      testWidgets('clearing both sends empty strings', (tester) async {
        final rig = EditProfileRig(
          profile: editableProfile(location: 'Pune', website: 'https://a.co'),
        );
        await openEditProfile(tester, rig, flags: extrasFlags, size: size);
        expect(field('Location'), findsOneWidget);
        expect(find.text('Pune'), findsOneWidget);

        await type(tester, 'Location', '');
        await editWebsiteViaLinks(tester, '');
        await tester.tap(save());
        await tester.pumpAndSettle();

        final call = rig.repo.calls.single;
        expect(call.location, '');
        expect(call.website, '');
      });

      testWidgets('a server VALIDATION on location shows inline until edited', (
        tester,
      ) async {
        final rig = EditProfileRig(profile: editableProfile());
        rig.repo.failures.add(
          const ValidationException('bad', field: 'location'),
        );
        await openEditProfile(tester, rig, flags: extrasFlags, size: size);
        await type(tester, 'Location', 'Somewhere');

        await tester.tap(save());
        await tester.pumpAndSettle();

        expect(find.text(kLocationRejectedMessage), findsOneWidget);
        expect(saveEnabled(tester), isFalse);
        await type(tester, 'Location', 'Elsewhere');
        expect(find.text(kLocationRejectedMessage), findsNothing);
        expect(saveEnabled(tester), isTrue);
      });

      testWidgets('name: a bidi override or a line break shows inline and '
          'Save stays off (W3-22 L-2c)', (tester) async {
        final rig = EditProfileRig(profile: editableProfile());
        await openEditProfile(tester, rig, flags: extrasFlags, size: size);

        // An override (U+202E) and an interior line separator (U+2028).
        for (final bad in [0x202E, 0x2028]) {
          await type(tester, 'Display name', 'Ka${String.fromCharCode(bad)}if');
          expect(find.text('Use one line of plain text.'), findsOneWidget);
          expect(saveEnabled(tester), isFalse);
        }

        await type(tester, 'Display name', 'Kaif S');
        expect(find.text('Use one line of plain text.'), findsNothing);
        expect(saveEnabled(tester), isTrue);
      });

      testWidgets('bio: a carriage return or a bidi control shows inline, a '
          'line feed is fine (W3-22 L-2c)', (tester) async {
        final rig = EditProfileRig(profile: editableProfile());
        await openEditProfile(tester, rig, flags: extrasFlags, size: size);

        await type(tester, 'Bio', 'one\ntwo');
        expect(
          find.text('Use plain text with simple line breaks.'),
          findsNothing,
        );
        expect(saveEnabled(tester), isTrue);

        await type(tester, 'Bio', 'one\r\ntwo');
        expect(
          find.text('Use plain text with simple line breaks.'),
          findsOneWidget,
        );
        expect(saveEnabled(tester), isFalse);

        await type(tester, 'Bio', 'one${String.fromCharCode(0x202E)}two');
        expect(
          find.text('Use plain text with simple line breaks.'),
          findsOneWidget,
        );
        expect(saveEnabled(tester), isFalse);
      });

      testWidgets('a server VALIDATION on website shows inline until edited', (
        tester,
      ) async {
        final rig = EditProfileRig(profile: editableProfile());
        rig.repo.failures.add(
          const ValidationException('bad', field: 'website'),
        );
        await openEditProfile(tester, rig, flags: extrasFlags, size: size);
        await editWebsiteViaLinks(tester, 'https://example.com');

        await tester.tap(save());
        await tester.pumpAndSettle();

        expect(find.text(kWebsiteRejectedMessage), findsOneWidget);
        expect(saveEnabled(tester), isFalse);
      });
    });
  }
}
