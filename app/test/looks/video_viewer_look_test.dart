import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/features/media/domain/video_edit.dart';
import 'package:dzeroth/shared/widgets/post/media/picture_in_picture.dart';
import 'package:dzeroth/shared/widgets/post/media/video_dock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/helpers/dz_finders.dart';
import '../support/fakes/drawn_pictures.dart';
import '../support/fakes/drawn_video.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/photo_viewer_rig.dart';

// How a video looks opened, on the viewer's black in a light app.

const _tablet = ScreenLook('tablet', Size(1024, 768), Brightness.light);
const _desktop = ScreenLook('desktop', Size(1440, 900), Brightness.light);
const _portrait = ScreenLook('portrait', Size(744, 1133), Brightness.light);

Future<PhotoViewerRig> _open(WidgetTester tester, ScreenLook look) async {
  useDrawnPictures();
  useDrawnVideo();
  final rig = PhotoViewerRig();
  addTearDown(rig.dispose);
  final dock = VideoDock(
    pip: PictureInPicture(
      channel: const MethodChannel('dzeroth/pip-look-test'),
      supported: false,
    ),
  );
  addTearDown(dock.dispose);
  await rig.open(
    tester,
    size: look.size,
    textScale: look.textScale,
    dock: dock,
    makePlayer: (url) =>
        DrawnVideoController(url, length: const Duration(seconds: 42)),
    view: rig.video(labels: VideoLabel.ai.bit),
    next: [
      rig.video(
        n: 2,
        author: 'Nikhil Bose',
        text: 'Fog on the Purple Line this morning',
      ),
    ],
  );
  final player = rig.player();
  await player.seekTo(const Duration(seconds: 12));
  await player.pause();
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
    'video_viewer',
    _open,
    looks: const [kPhoneLight, kPhoneLargeText, _portrait, _tablet, _desktop],
  );

  pictureScreen('video_viewer_options', (tester, look) async {
    final rig = await _open(tester, look);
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
  }, looks: const [kPhoneLight, _tablet]);

  pictureScreen('video_viewer_only', (tester, look) async {
    final rig = await _open(tester, look);
    await _tap(tester, rig, find.text('Hide post'));
  }, looks: const [_desktop]);

  pictureScreen('video_viewer_full', (tester, look) async {
    final rig = await _open(tester, look);
    await _tap(tester, rig, find.byTooltip('Full screen'));
  }, looks: const [_tablet, _desktop]);
}
