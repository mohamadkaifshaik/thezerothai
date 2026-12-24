import 'package:dzeroth/features/media/domain/media_feature_flag.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/profile/domain/profile_edit_feature_flag.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/rigs/edit_profile_harness.dart';
import '../../../../support/fixtures/media_fixtures.dart';
import '../../../../support/fixtures/profile_edit_fixtures.dart';
import '../../../../support/rigs/theme_harness.dart';

/// Edit profile's `profile_extras` gating and layout: without the
/// flag nothing can be set (a saved value is only removable, see
/// `edit_profile_clear_only_test.dart`); with it the location and
/// website show at 360/600/1200 dp, light and dark, without overflow.
void main() {
  setUpAll(() {
    registerMediaFallbacks();
    registerFallbackValue(const OnboardingRefreshRequested());
  });

  // With nothing saved there is nothing to set or remove. (With saved values
  // the screen shows them read-only with Remove: edit_profile_clear_only_test.)
  group('flag off, nothing saved', () {
    for (final width in kMatrixWidths) {
      testWidgets('shows no location or website at ${width.toInt()}dp, '
          'and a name save sends none', (tester) async {
        final rig = EditProfileRig(profile: editableProfile());
        await openEditProfile(
          tester,
          rig,
          flags: {kFeatureProfileSnapshot, kFeatureMedia},
          size: Size(width, 900),
        );

        expect(find.text('City or area'), findsNothing);
        expect(find.text('Website'), findsNothing);
        expect(find.text('Display name'), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey('field-Display name')),
          'Kaif S',
        );
        await tester.pump();
        await tester.tap(find.widgetWithText(AppPillButton, 'Save'));
        await tester.pumpAndSettle();

        final call = rig.repo.calls.single;
        expect(call.displayName, 'Kaif S');
        expect(call.hasExtras, isFalse);
      });
    }
  });

  group('flag on', () {
    forEachThemeAndWidth('shows the location and website, no overflow', (
      tester,
      env,
    ) async {
      final rig = EditProfileRig(profile: editableProfile());
      await openEditProfile(
        tester,
        rig,
        flags: extrasFlags,
        size: env.size,
        brightness: env.brightness,
        textScale: env.textScale,
      );

      expect(tester.takeException(), isNull);
      await reveal(tester, find.text('City or area'));
      expect(find.text('City or area'), findsOneWidget);
      await reveal(tester, find.text('Links'));
      expect(find.text('Links'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, textScales: const [1.0, 2.0]);

    testWidgets('320dp at text scale 2.0 does not overflow', (tester) async {
      final rig = EditProfileRig(profile: editableProfile());
      await openEditProfile(
        tester,
        rig,
        flags: extrasFlags,
        size: const Size(320, 640),
        textScale: 2,
        brightness: Brightness.dark,
      );

      expect(tester.takeException(), isNull);
      await reveal(tester, find.text('Links'));
      expect(tester.takeException(), isNull);
    });
  });

  group('media off, profile_extras on', () {
    const noMedia = {kFeatureProfileSnapshot, kFeatureProfileExtras};

    testWidgets('location and website show', (tester) async {
      final rig = EditProfileRig(profile: editableProfile());
      await openEditProfile(tester, rig, flags: noMedia);

      expect(find.text('City or area'), findsOneWidget);
      expect(find.text('Links'), findsOneWidget);
    });

    testWidgets('location and website can still be saved', (tester) async {
      final rig = EditProfileRig(profile: editableProfile());
      await openEditProfile(tester, rig, flags: noMedia);

      await tester.enterText(
        find.byKey(const ValueKey('field-Location')),
        'Pune',
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(AppPillButton, 'Save'));
      await tester.pumpAndSettle();

      final call = rig.repo.calls.single;
      expect(call.location, 'Pune');
      expect(find.text('settings'), findsOneWidget);
    });
  });
}
