import 'dart:typed_data';

import 'package:logging/logging.dart';

import '../../domain/image_processor.dart'
    show GifPreparer, ImageProcessor, ImagePurpose;
import '../../domain/image_processor.dart' deferred as fallback_img;
import '../../domain/image_size_plan.dart' show ImageQuality;
import '../../domain/photo_edit.dart';
import '../../domain/processed_image.dart';
import '../../domain/processing_cancellation.dart';
import '../../domain/raster_gif_preparer.dart';
import '../../domain/raster_image_processor.dart';
import 'worker_raster_codec_web.dart';

final _log = Logger('media.image_processor');

class _DeferredIsolateImageProcessor implements ImageProcessor {
  const _DeferredIsolateImageProcessor();

  @override
  Future<ProcessedImage> process(
    Uint8List bytes,
    ImagePurpose purpose, {
    ProcessingCancellation? cancellation,
    ImageQuality? quality,
    PhotoEdit? edit,
  }) async {
    await fallback_img.loadLibrary();
    return fallback_img.IsolateImageProcessor().process(
      bytes,
      purpose,
      cancellation: cancellation,
      quality: quality,
      edit: edit,
    );
  }
}

class _DeferredIsolateGifPreparer implements GifPreparer {
  const _DeferredIsolateGifPreparer();

  @override
  Future<ProcessedImage> prepare(Uint8List bytes) async {
    await fallback_img.loadLibrary();
    return fallback_img.IsolateGifPreparer().prepare(bytes);
  }
}

/// Web: decode/resize/encode in a Web Worker (app/web/image_worker.js), so
/// the UI keeps running while up to four photos are prepared. A browser
/// without `Worker` / `OffscreenCanvas` (or a worker that breaks the size
/// contract) lazily loads the `package:image` fallback.
ImageProcessor createPlatformImageProcessor() {
  if (!WorkerRasterCodec.available) {
    return const _DeferredIsolateImageProcessor();
  }
  return FallbackImageProcessor(
    primary: const RasterImageProcessor(WorkerRasterCodec()),
    fallback: const _DeferredIsolateImageProcessor(),
    onFallback: (reason) =>
        _log.warning('image worker unavailable, using package:image: $reason'),
  );
}

/// Web: the GIF's first frame is decoded and its JPEG still and BlurHash
/// pixels are encoded in the same worker, so the thumbnail no longer runs on
/// the UI thread; `package:image` remains a lazily-loaded fallback.
GifPreparer createPlatformGifPreparer() {
  if (!WorkerRasterCodec.available) {
    return const _DeferredIsolateGifPreparer();
  }
  return FallbackGifPreparer(
    primary: const RasterGifPreparer(WorkerRasterCodec()),
    fallback: const _DeferredIsolateGifPreparer(),
    onFallback: (reason) =>
        _log.warning('gif worker unavailable, using package:image: $reason'),
  );
}
