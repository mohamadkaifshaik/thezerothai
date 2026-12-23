import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:dzeroth/features/media/data/image/viewer_photo_io.dart';

/// A [ViewerPhotoIo] with no plugins or network: it says what it is told
/// about saving and sharing, hands out a tiny JPEG (or throws [loadError])
/// and records what was saved and shared.
class FakeViewerPhotoIo implements ViewerPhotoIo {
  FakeViewerPhotoIo({
    this.saveAvailable = false,
    this.shareAvailable = false,
    this.downloadAvailable = false,
    this.loadError,
    this.saveError,
    this.canSaveGate,
    this.bytesGate,
    this.saveGate,
  });

  bool saveAvailable;
  bool shareAvailable;

  /// A browser: saving is a download.
  bool downloadAvailable;

  /// Thrown by [bytesOf] when set (offline, still loading).
  Object? loadError;

  /// Thrown by [save] when set, synchronously, as the real one throws a
  /// photo that cannot be decoded.
  Object? saveError;

  /// While set, [canSave] waits for it (a device still answering).
  Completer<bool>? canSaveGate;

  /// While set, [bytesOf] waits for it before handing out the bytes (a slow
  /// download).
  Completer<void>? bytesGate;

  /// While set, [save] waits for it before it records the save (a slow
  /// gallery).
  Completer<void>? saveGate;

  /// How many times [bytesOf] was asked.
  int loads = 0;

  final List<Uint8List> saved = [];
  final List<Uint8List> shared = [];
  final List<Uint8List> downloaded = [];

  @override
  Future<bool> canSave() async {
    final gate = canSaveGate;
    return gate != null ? gate.future : saveAvailable;
  }

  @override
  bool get canDownload => downloadAvailable;

  @override
  Future<void> download(Uint8List bytes) async => downloaded.add(bytes);

  @override
  bool get canShare => shareAvailable;

  @override
  Future<Uint8List> bytesOf(String url) async {
    loads++;
    await bytesGate?.future;
    final error = loadError;
    if (error != null) throw error;
    return Uint8List.fromList([0xFF, 0xD8, 0xFF, 1]);
  }

  @override
  Future<void> save(Uint8List bytes) {
    final error = saveError;
    if (error != null) throw error;
    final gate = saveGate;
    if (gate == null) {
      saved.add(bytes);
      return Future.value();
    }
    return gate.future.then((_) => saved.add(bytes));
  }

  @override
  Future<void> share(Uint8List bytes, {Rect? anchor}) async {
    shared.add(bytes);
  }
}
