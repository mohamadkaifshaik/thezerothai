import 'dart:async';
import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/edit_layer.dart';
import '../../../domain/photo_edit.dart';
import 'layer_painter.dart';

/// Decodes the images layers embed ([decodeLayerImages]; replaceable in
/// tests).
typedef LayerImagesDecoder = Future<LayerImages> Function(
  List<EditLayer> layers, {
  LayerImages? reuse,
});

/// The editor's state, shared by the shell and every mode: the edit being
/// made, the alt text, and the images drawn with it (the decoded photo, the
/// layers' embedded images and the Blur mosaic). The session owns every image
/// it holds and disposes them in [dispose].
///
/// Decoding is serialized: one decode runs at a time, always for the latest
/// [edit], so an image is never disposed while another decode still uses it.
class EditorSession extends ChangeNotifier {
  EditorSession({
    required this.initialEdit,
    required this.initialAlt,
    this.preview,
    @visibleForTesting LayerImagesDecoder decodeImages = decodeLayerImages,
  }) : edit = initialEdit,
       alt = initialAlt,
       _decodeImages = decodeImages;

  final LayerImagesDecoder _decodeImages;

  final PhotoEdit initialEdit;
  final String initialAlt;

  /// Shown instead of the photo when there is none to decode (a GIF).
  final Uint8List? preview;

  PhotoEdit edit;
  String alt;

  /// The source, rotated by nothing, at most 1600 px wide.
  ui.Image? photo;
  LayerImages images = LinkedHashMap.identity();

  /// From [mosaicOf], for Blur and the blur redaction.
  ui.Image? mosaic;

  /// The edit [mosaic] was made for.
  PhotoEdit? _mosaicFor;

  /// What [photo] was decoded through: the global image cache keeps a copy
  /// under it, evicted in [_release].
  ImageProvider? _photoProvider;

  bool failed = false;
  bool _disposed = false;

  /// The tail of the decode queue.
  Future<void> _queue = Future.value();

  /// Decodes queued or running; [dispose] leaves the images to the last one.
  int _pending = 0;

  bool get ready => photo != null;

  /// Whether Next would return something other than what the editor opened
  /// with. Layers count, so this never uses [PhotoEdit.isIdentity].
  bool get changed => edit != initialEdit || alt != initialAlt;

  /// Decodes [source] (bounded by [ResizeImage] to 1600 px wide), then the
  /// layer images and the mosaic.
  Future<void> load(Uint8List source) => _enqueue(() async {
    try {
      final image = await _decode(source);
      if (_disposed) {
        image.dispose();
        return;
      }
      photo = image;
    } catch (_) {
      failed = true;
      return;
    }
    await _sync();
  });

  /// Makes [next] the edit, then brings the images up to date with it.
  Future<void> apply(PhotoEdit next) {
    if (_disposed) return Future.value();
    edit = next;
    notifyListeners();
    return _enqueue(_sync);
  }

  void setAlt(String text) {
    if (_disposed || text == alt) return;
    alt = text;
    notifyListeners();
  }

  /// The edit to return on Next, its layers flattened into the markup. An
  /// unchanged edit that is already flattened comes back as [initialEdit]
  /// itself, so the caller sees that nothing needs reprocessing.
  ///
  /// Runs after every pending decode. If an embedded image is still missing
  /// it decodes once more, then throws rather than drop the layer.
  Future<PhotoEdit> finish() async {
    final flattened = initialEdit.layers.isEmpty || initialEdit.markup != null;
    if (edit == initialEdit && flattened) return initialEdit;
    var out = edit;
    await _enqueue(() async {
      final photo = this.photo;
      if (photo == null) return;
      final target = edit;
      if (!_hasImagesFor(target)) {
        images = await _decodeImages(target.layers, reuse: images);
        if (!_hasImagesFor(target)) {
          throw StateError('An embedded image could not be decoded');
        }
      }
      out = target.withLook(
        markup: await flattenLayers(photo, target, images),
        clearMarkup: target.layers.isEmpty,
      );
    });
    return out;
  }

  Future<void> _enqueue(Future<void> Function() job) {
    _pending++;
    final run = _queue.then((_) async {
      try {
        if (!_disposed) await job();
      } finally {
        _pending--;
        if (_disposed && _pending == 0) _release();
      }
      if (!_disposed) notifyListeners();
    });
    _queue = run.catchError((Object _) {});
    return run;
  }

  /// Brings [images] and [mosaic] up to date with the current [edit].
  Future<void> _sync() async {
    final photo = this.photo;
    if (photo == null) return;
    final target = edit;
    try {
      // The result always replaces [images]: the entries it did not keep
      // have been disposed.
      images = await _decodeImages(target.layers, reuse: images);
    } catch (_) {
      return;
    }
    // The old map's dropped images are disposed: repaint with the new one
    // before waiting on the mosaic.
    if (!_disposed) notifyListeners();
    final last = _mosaicFor;
    if (last == null || _mosaicChanged(last, target)) {
      final ui.Image next;
      try {
        next = await mosaicOf(photo, target, images);
      } catch (_) {
        // Blur just does not show; the next apply tries again.
        return;
      }
      if (_disposed) {
        next.dispose();
        return;
      }
      mosaic?.dispose();
      mosaic = next;
      _mosaicFor = target;
    }
  }

  bool _hasImagesFor(PhotoEdit target) => target.layers.every(
    (layer) => switch (layer) {
      PhotoLayer(:final bytes) => images.containsKey(bytes),
      CollageLayer(images: final added) => added.every(images.containsKey),
      _ => true,
    },
  );

  static bool _mosaicChanged(PhotoEdit a, PhotoEdit b) =>
      a.filter != b.filter ||
      a.enhance != b.enhance ||
      a.filterIntensity != b.filterIntensity ||
      a.quarterTurns != b.quarterTurns ||
      // The mosaic pixelates the collage and the photo overlays too.
      !listEquals(
        a.layers.whereType<CollageLayer>().toList(),
        b.layers.whereType<CollageLayer>().toList(),
      ) ||
      !listEquals(
        a.layers.whereType<PhotoLayer>().toList(),
        b.layers.whereType<PhotoLayer>().toList(),
      );

  Future<ui.Image> _decode(Uint8List source) {
    final completer = Completer<ui.Image>();
    final provider = ResizeImage(MemoryImage(source), width: 1600);
    _photoProvider?.evict();
    _photoProvider = provider;
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        stream.removeListener(listener);
        // The cache keeps its own handle; ours is a clone.
        final image = info.image.clone();
        info.dispose();
        if (!completer.isCompleted) completer.complete(image);
      },
      onError: (error, stack) {
        stream.removeListener(listener);
        if (!completer.isCompleted) completer.completeError(error, stack);
      },
    );
    stream.addListener(listener);
    return completer.future;
  }

  void _release() {
    photo?.dispose();
    photo = null;
    // The cache's copy would outlive the editor.
    _photoProvider?.evict();
    _photoProvider = null;
    for (final image in images.values) {
      image.dispose();
    }
    images = LinkedHashMap.identity();
    mosaic?.dispose();
    mosaic = null;
  }

  @override
  void dispose() {
    _disposed = true;
    if (_pending == 0) _release();
    super.dispose();
  }
}
