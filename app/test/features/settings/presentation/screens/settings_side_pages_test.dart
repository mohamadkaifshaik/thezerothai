import 'package:dzeroth/core/feature_flags/shells_feature_flag.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/creator_studio/presentation/creator_studio_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/rigs/settings_tablet_rig.dart';

// Creator Studio is a page of its own at every size (More menu / drawer), not
// a part of Settings.

final _flags = {...kSettingsTabletFlags, kFeatureShells};

void main() {
  for (final width in <double>[390, 1024, 1440]) {
    testWidgets('${width.toInt()}: /creator-studio has no Settings list '
        'beside it', (tester) async {
      final rig = SettingsTabletRig();
      await rig.pump(
        tester,
        width: width,
        height: 900,
        flags: _flags,
        location: AppRouter.creatorStudioPath,
      );
      expect(find.byType(CreatorStudioScreen), findsOneWidget);
      expect(findCategoriesPane(), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('1440: the Settings list has its categories only', (
    tester,
  ) async {
    final rig = SettingsTabletRig();
    await rig.pump(tester, width: 1440, height: 1600, flags: _flags);
    expect(settingsRowTitles(tester, findCategoriesPane()), [
      'Your account',
      'Privacy and safety',
      'Display and data',
      'About and support',
    ]);
  });
}
