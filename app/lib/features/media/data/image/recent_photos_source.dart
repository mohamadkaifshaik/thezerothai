import 'dart:typed_data';

export 'recent_photos_source_io.dart'
    if (dart.library.js_interop) 'recent_photos_source_web.dart';

/// How much of the photo library the app may read.
enum RecentPhotosAccess {
  /// The whole library.
  granted,

  /// Only the photos the person chose (iOS limited access, Android 14
  /// "Select photos").
  limited,

  /// No access: not asked yet, refused, or restricted.
  denied,
}

/// One photo of the device library, newest first in [RecentPhotosSource.recent].
/// The bytes are read on demand: a strip of thumbnails never loads the full
/// photos.
class RecentPhoto {
  const RecentPhoto({
    required this.id,
    required this.loadThumbnail,
    required this.loadBytes,
  });

  /// The library's id for the photo; stable while the photo exists.
  final String id;

  /// A small square-ish JPEG for the strip (null when it cannot be read).
  final Future<Uint8List?> Function() loadThumbnail;

  /// The photo to attach: a JPEG whose longer edge is at most 2048 px (the
  /// same bound the system picker uses), or null when it cannot be read.
  final Future<Uint8List?> Function() loadBytes;
}

/// The device's recent photos for the composer's strip. An interface so
/// widget tests never touch a platform channel; the app provides one only on
/// Android and iOS ([createRecentPhotosSource]).
abstract interface class RecentPhotosSource {
  /// The current access, without asking.
  Future<RecentPhotosAccess> access();

  /// Asks for access (the system prompt the first time) and returns the
  /// result.
  Future<RecentPhotosAccess> requestAccess();

  /// Up to [count] photos, newest first. Empty without access.
  Future<List<RecentPhoto>> recent({int count = 30});

  /// With limited access: lets the person change which photos are shared.
  Future<void> manageLimited();

  /// Opens the app's system settings (after a refusal).
  Future<void> openSettings();
}
