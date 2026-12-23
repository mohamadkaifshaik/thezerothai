import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:share_plus/share_plus.dart';

import '../../../../core/share/native_share.dart';
import '../../../../shared/media/media_cache_key.dart';
import 'photo_download.dart';
import 'photo_gallery.dart';

/// [bytes] as a JPEG: unchanged when they already are one, otherwise decoded
/// and re-encoded at quality 92. Throws [FormatException] when they are not
/// an image.
Uint8List asJpeg(Uint8List bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return bytes;
  }
  img.Image? image;
  try {
    image = img.decodeImage(bytes);
  } on Object {
    image = null;
  }
  if (image == null) throw const FormatException('Not an image.');
  return img.encodeJpg(image, quality: 92);
}

/// What the photo viewer needs to read, save and share a photo, behind one
/// seam so the viewer can be tested without plugins or the network.
abstract interface class ViewerPhotoIo {
  /// Whether this device can save a photo to its gallery.
  Future<bool> canSave();

  /// Whether a photo is saved by downloading it (a browser).
  bool get canDownload;

  /// Whether this device has a native share sheet.
  bool get canShare;

  /// The bytes of the photo at [url], from the image cache when it holds
  /// them, otherwise downloaded. Throws on any failure.
  Future<Uint8List> bytesOf(String url);

  /// Saves [bytes] to the gallery as a JPEG.
  Future<void> save(Uint8List bytes);

  /// Downloads [bytes] as a JPEG through the browser.
  Future<void> download(Uint8List bytes);

  /// Shares [bytes] as a JPEG through the native share sheet. [anchor] is the
  /// global rectangle of the tapped control (iPad and macOS place the popover
  /// there).
  Future<void> share(Uint8List bytes, {Rect? anchor});
}

/// [ViewerPhotoIo] over the gallery channel, the image cache and share_plus.
class DefaultViewerPhotoIo implements ViewerPhotoIo {
  const DefaultViewerPhotoIo();

  @override
  Future<bool> canSave() => canSavePhotoToGallery();

  @override
  bool get canDownload => canDownloadPhoto;

  @override
  bool get canShare => const SharePlusNativeShare().isAvailable;

  @override
  Future<Uint8List> bytesOf(String url) async {
    try {
      final cached = await CachedNetworkImageProvider.defaultCacheManager
          .getFileFromCache(stableMediaCacheKey(url) ?? url);
      if (cached != null) {
        final bytes = await cached.file.readAsBytes();
        if (bytes.isNotEmpty) return bytes;
      }
    } on Object {
      // A cache that cannot be read is a miss: download the photo instead.
    }
    return _download(url);
  }

  Future<Uint8List> _download(String url) async {
    final uri = Uri.parse(url);
    if (!uri.hasAuthority || (uri.scheme != 'https' && uri.scheme != 'http')) {
      throw const FormatException('Invalid photo URL.');
    }
    final client = http.Client();
    try {
      final response = await client
          .get(uri)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw const FormatException('Photo download is unavailable.');
      }
      if (response.bodyBytes.isEmpty) {
        throw const FormatException('The download is empty.');
      }
      return response.bodyBytes;
    } finally {
      client.close();
    }
  }

  @override
  Future<void> save(Uint8List bytes) => savePhotoToGallery(asJpeg(bytes));

  @override
  Future<void> download(Uint8List bytes) async =>
      downloadPhoto(asJpeg(bytes), 'dzeroth-photo.jpg');

  @override
  Future<void> share(Uint8List bytes, {Rect? anchor}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            asJpeg(bytes),
            mimeType: 'image/jpeg',
            name: 'Dzeroth.jpg',
          ),
        ],
        sharePositionOrigin: anchor,
        downloadFallbackEnabled: false,
        mailToFallbackEnabled: false,
      ),
    );
  }
}
