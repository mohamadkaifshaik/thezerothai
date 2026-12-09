import 'package:dzeroth/features/media/data/video/video_conversion.dart';
import 'package:flutter_test/flutter_test.dart';

/// The posted clip's bitrate: as sharp as Instagram's 1080p (3.5 Mbit/s)
/// when that fits, otherwise the most that keeps the whole clip under the
/// 96 MiB upload cap, and never below the old 2.1 Mbit/s.
void main() {
  /// Bytes of a clip of [seconds] at [videoBitrate] with 128 kbit/s audio.
  double bytes(int videoBitrate, double seconds) =>
      (videoBitrate + 128000) * seconds / 8;

  test('a short clip gets the full 3.5 Mbit/s', () {
    expect(videoBitrateFor(const Duration(seconds: 15)), 3500000);
    expect(videoBitrateFor(const Duration(minutes: 3)), 3500000);
  });

  test('a long clip gets the most that still fits the upload cap', () {
    for (final minutes in [4, 5]) {
      final length = Duration(minutes: minutes);
      final rate = videoBitrateFor(length);
      expect(rate, lessThan(3500000), reason: '$minutes min');
      expect(rate, greaterThanOrEqualTo(2100000), reason: '$minutes min');
      expect(
        bytes(rate, length.inSeconds + 1.0),
        lessThan(maxClipBytes * 0.95),
        reason: '$minutes min fits with room for the container',
      );
    }
  });

  test('an untrimmed clip of unknown length plans for the 5-minute limit', () {
    expect(videoBitrateFor(null), videoBitrateFor(const Duration(minutes: 5)));
  });

  test('the encoder is asked for that rate, peaks capped just above it', () {
    const edit = ClipEdit(length: Duration(seconds: 20));
    final args = encodeClip('in.mp4', 'out.mp4', web: false, edit: edit);
    expect(args[args.indexOf('-b:v') + 1], '3500k');
    expect(args[args.indexOf('-maxrate') + 1], '3920k');
    expect(args[args.indexOf('-bufsize') + 1], '7840k');

    final web = encodeClip('in.mp4', 'out.mp4', web: true, edit: edit);
    expect(web, isNot(contains('-b:v')), reason: 'quality-based on the web');
    expect(web[web.indexOf('-maxrate') + 1], '3920k');
  });
}
