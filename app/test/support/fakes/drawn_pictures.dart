import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// Answers every picture of a test with a small drawn landscape instead of
/// the network, so a screen that is mostly a photo can be pictured. Call
/// [loadDrawnPictures] once the screen is open. It stays for the whole file:
/// reading the real store to put it back would make one, which needs plugins.
void useDrawnPictures() {
  CachedNetworkImageProvider.defaultCacheManager = CacheManager.custom(
    Config(
      'drawn-pictures',
      repo: NonStoringObjectProvider(),
      fileSystem: MemoryCacheSystem(),
      fileService: _DrawnPictures(),
    ),
  );
}

/// The drawn landscape itself (a 4:3 PNG), for a screen that takes bytes.
Uint8List get drawnPicture => _DrawnPictures._bytes;

/// Decoding a picture takes real time, which a widget test does not have.
Future<void> loadDrawnPictures(WidgetTester tester, {int rounds = 4}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await tester.pump(const Duration(seconds: 2));
  }
  // The picture store tidies up ten seconds after the last one.
  await tester.pump(const Duration(seconds: 11));
}

class _DrawnPictures extends FileService {
  static final Uint8List _bytes = _draw();

  static Uint8List _draw() {
    final picture = img.Image(width: 400, height: 300);
    img.fill(picture, color: img.ColorRgb8(0xF6, 0xC4, 0x8F));
    img.fillCircle(
      picture,
      x: 262,
      y: 128,
      radius: 38,
      color: img.ColorRgb8(0xFD, 0xF0, 0xD5),
    );
    img.fillRect(
      picture,
      x1: 0,
      y1: 150,
      x2: 399,
      y2: 180,
      color: img.ColorRgb8(0x17, 0x5C, 0x60),
    );
    img.fillRect(
      picture,
      x1: 0,
      y1: 180,
      x2: 399,
      y2: 299,
      color: img.ColorRgb8(0xE9, 0xA2, 0x6D),
    );
    return img.encodePng(picture);
  }

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async => _Drawn(_bytes);
}

class _Drawn implements FileServiceResponse {
  _Drawn(this.bytes);

  final Uint8List bytes;

  @override
  Stream<List<int>> get content => Stream.value(bytes);
  @override
  int get contentLength => bytes.length;
  @override
  int get statusCode => 200;
  @override
  DateTime get validTill => DateTime.now().add(const Duration(days: 1));
  @override
  String? get eTag => null;
  @override
  String get fileExtension => '.png';
}
