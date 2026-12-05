import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:dzeroth/features/media/data/viewer_photo_io.dart';

/// A [ViewerPhotoIo] with no plugins or network: it says what it is told
/// about saving and sharing, hands out a tiny JPEG (or throws [loadError])
/// and records what was saved and shared.
class FakeViewerPhotoIo implements ViewerPhotoIo {
  FakeViewerPhotoIo({
    this.saveAvailable = false,
    this.shareAvailable = false,
    this.loadError,
    this.saveError,
  });

  bool saveAvailable;
  bool shareAvailable;

  /// Thrown by [bytesOf] when set (offline, still loading).
  Object? loadError;

  /// Thrown by [save] when set, synchronously, as the real one throws a
  /// photo that cannot be decoded.
  Object? saveError;

  final List<Uint8List> saved = [];
  final List<Uint8List> shared = [];

  @override
  Future<bool> canSave() async => saveAvailable;

  @override
  bool get canShare => shareAvailable;

  @override
  Future<Uint8List> bytesOf(String url) async {
    final error = loadError;
    if (error != null) throw error;
    return Uint8List.fromList([0xFF, 0xD8, 0xFF, 1]);
  }

  @override
  Future<void> save(Uint8List bytes) {
    final error = saveError;
    if (error != null) throw error;
    saved.add(bytes);
    return Future.value();
  }

  @override
  Future<void> share(Uint8List bytes, {Rect? anchor}) async {
    shared.add(bytes);
  }
}
