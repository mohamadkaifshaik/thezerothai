import 'dart:io' show FileSystemEntityType;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

typedef DeviceStorageBytes = ({int images, int messages, int speech});

/// Sizes of the app-managed image files, serialized cached messages and the
/// downloads of the speech features.
class DeviceStorageUsage {
  DeviceStorageUsage(this._messageBytes, {Future<int> Function()? speechBytes})
    : _speechBytes = speechBytes;

  final Future<int> Function() _messageBytes;
  final Future<int> Function()? _speechBytes;

  Future<DeviceStorageBytes> read() async {
    final bytes = await Future.wait([
      _imageBytes(),
      _messageBytes(),
      _speechBytes?.call() ?? Future.value(0),
    ]);
    return (images: bytes[0], messages: bytes[1], speech: bytes[2]);
  }

  Future<void> clearImages() async {
    await CachedNetworkImageProvider.defaultCacheManager.emptyCache();
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  }

  Future<int> _imageBytes() async {
    // On web the browser owns the HTTP cache, which the app cannot inspect.
    if (kIsWeb) return 0;
    final cache = CachedNetworkImageProvider.defaultCacheManager;
    if (cache is! CacheManager) return 0;
    final fileSystem = cache.config.fileSystem;
    final directory = (await fileSystem.createFile('storage-probe')).parent;
    var bytes = 0;
    await for (final entry in directory.list(followLinks: false)) {
      final stat = await entry.stat();
      // A cache entry can expire while the directory is being read.
      if (stat.type == FileSystemEntityType.file) bytes += stat.size;
    }
    return bytes;
  }
}
