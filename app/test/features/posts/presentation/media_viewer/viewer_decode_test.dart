import 'package:dzeroth/features/posts/presentation/media_viewer/viewer_decode.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const phone = Size(390, 844);

  int decode(Size viewport, double dpr, int w, int h) => viewerDecodeWidth(
    viewport: viewport,
    devicePixelRatio: dpr,
    width: w,
    height: h,
  );

  test('a landscape photo decodes at twice its fitted width', () {
    // 390 dp at 3x is 1170 px on screen; 2x headroom would be 2340, more than
    // the photo, so the photo's own 2048 is the cap.
    expect(decode(phone, 3, 2048, 1152), 2048);
    // At 1x the fitted width is 390 px.
    expect(decode(phone, 1, 1600, 900), 780);
  });

  test('a portrait photo is limited by the viewport height', () {
    // 900 x 2700 fitted to 844 dp tall at 1x: 281.3 px wide on screen.
    expect(decode(phone, 1, 900, 2700), 563);
  });

  test('an old 4096 px upload no longer decodes at full size', () {
    final w = decode(phone, 3, 4096, 4096);
    expect(w, lessThanOrEqualTo(2 * 390 * 3));
    expect(w, 2340);
  });

  test('a small photo is never asked to upscale', () {
    expect(decode(phone, 3, 320, 240), 320);
  });

  test('without a known size, caps at the longest physical side x 2', () {
    expect(decode(phone, 2, 0, 0), 844 * 2 * 2);
    expect(decode(Size.zero, 2, 100, 100), 1);
  });

  test('a tablet keeps more detail than a phone', () {
    expect(
      decode(const Size(1024, 1366), 2, 2048, 1536),
      greaterThan(decode(phone, 2, 2048, 1536)),
    );
  });
}
