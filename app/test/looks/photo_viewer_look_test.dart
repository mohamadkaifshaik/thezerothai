import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/helpers/dz_finders.dart';
import '../support/fakes/drawn_pictures.dart';
import '../support/fakes/photo_viewer_fakes.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/photo_viewer_rig.dart';

// How a photo looks opened, on the viewer's black in a light app.

const _tablet = ScreenLook('tablet', Size(1024, 768), Brightness.light);
const _desktop = ScreenLook('desktop', Size(1440, 900), Brightness.light);
const _portrait = ScreenLook('portrait', Size(744, 1133), Brightness.light);
const _sideways = ScreenLook('sideways', Size(844, 390), Brightness.light);

Future<PhotoViewerRig> _open(WidgetTester tester, ScreenLook look) async {
  useDrawnPictures();
  final rig = PhotoViewerRig();
  addTearDown(rig.dispose);
  await rig.open(
    tester,
    size: look.size,
    textScale: look.textScale,
    view: rig.view(photos: 4, alt: 'Sunrise over a still lake.'),
    photoIo: FakeViewerPhotoIo(saveAvailable: true, shareAvailable: true),
  );
  await loadDrawnPictures(tester);
  return rig;
}

Future<void> _tap(WidgetTester tester, PhotoViewerRig rig, Finder at) async {
  await tester.tap(at);
  await rig.settle(tester);
  await loadDrawnPictures(tester);
}

void main() {
  setUpAll(loadScreenFonts);

  pictureScreen(
    'photo_viewer',
    _open,
    looks: const [
      kPhoneLight,
      kPhoneLargeText,
      _portrait,
      _tablet,
      _desktop,
      _sideways,
    ],
  );

  pictureScreen('photo_viewer_options', (tester, look) async {
    final rig = await _open(tester, look);
    await _tap(tester, rig, find.byKey(const ValueKey('photo-alt-chip')));
    await _tap(
      tester,
      rig,
      find
          .ancestor(
            of: findDz(DzIcons.moreVertical),
            matching: find.byType(IconButton),
          )
          .first,
    );
  }, looks: const [kPhoneLight, _tablet, _desktop]);

  pictureScreen('photo_viewer_only', (tester, look) async {
    final rig = await _open(tester, look);
    await _tap(tester, rig, find.text('Hide post'));
  }, looks: const [_tablet, _desktop]);
}
