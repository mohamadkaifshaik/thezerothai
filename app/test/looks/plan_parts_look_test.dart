import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_facepile.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_scene.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_seats.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';

// How the built-in drawings and the seats look, side by side: a page shows
// only the ones its plans happen to need.

void main() {
  setUpAll(loadScreenFonts);

  Future<void> open(WidgetTester tester, ScreenLook look) async {
    tester.view.physicalSize = look.size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const host = [AppFacepileItem(name: 'Orla Byrne')];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: look.brightness),
        home: Scaffold(
          body: SafeArea(
            minimum: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 16,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final kind in AppSceneKind.values)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.field),
                        child: SizedBox(
                          width: 170,
                          height: 110,
                          child: AppScene(kind),
                        ),
                      ),
                  ],
                ),
                const AppSeats(total: 4, taken: 1, faces: host),
                const AppSeats(total: 6, taken: 3, faces: host),
                const AppSeats(total: 3, taken: 3, faces: host),
                const AppSeats(total: 21, taken: 20, faces: host),
                const AppSeats(total: 4, taken: 2, faces: host, size: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }

  pictureScreen('plan_parts', open, looks: kOverlayLooks);
}
