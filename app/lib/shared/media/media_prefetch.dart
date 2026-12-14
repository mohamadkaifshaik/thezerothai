import 'dart:async';
import 'dart:collection';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/media/domain/processed_image.dart'
    show kVideoContentType;
import '../../features/media/domain/video_edit.dart';
import '../../features/settings/presentation/bloc/data_usage_cubit.dart';
import '../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'media_cache_key.dart';

/// Maximum number of prefetched media keys remembered in session memory.
const _kMaxPrefetchedKeys = 400;

/// Session-scoped FIFO set of cache keys already prefetched so repeated
/// rebuilds or scroll reversals do not re-trigger `precacheImage`.
final LinkedHashSet<String> _prefetchedKeys = LinkedHashSet<String>();

/// Test hook to intercept image prefetch requests without hitting the network.
@visibleForTesting
void Function(String url, String? cacheKey)? debugOnPrefetchImage;

/// Clears the session prefetch deduplication set (tests).
@visibleForTesting
void resetPrefetchedMediaCache() => _prefetchedKeys.clear();

/// Whether background media prefetching is allowed right now.
///
/// Enabled on both Wi-Fi and mobile data; only suppressed when the viewer
/// explicitly turned on Data saver.
bool mayPrefetchMedia(BuildContext context) {
  final usage = context.read<DataUsageCubit?>();
  if (usage == null) return true;
  if (!usage.state.loaded) return !usage.state.dataSaver;
  return !usage.state.dataSaver;
}

/// Prefetches a single image [url] into Flutter's image cache and
/// `cached_network_image`'s disk cache. Safe to call repeatedly; deduplicated
/// by [stableMediaCacheKey] and silently ignores network/decode failures.
void prefetchImageUrl(
  BuildContext context,
  String url, {
  int? maxWidth,
  bool bypassDataSaver = false,
}) {
  if (url.isEmpty || !context.mounted) return;
  if (!bypassDataSaver && !mayPrefetchMedia(context)) return;
  final cacheKey = stableMediaCacheKey(url);
  final dedupeKey = maxWidth != null
      ? '${cacheKey ?? url}@$maxWidth'
      : (cacheKey ?? url);
  if (_prefetchedKeys.contains(dedupeKey)) return;
  if (_prefetchedKeys.length >= _kMaxPrefetchedKeys) {
    _prefetchedKeys.remove(_prefetchedKeys.first);
  }
  _prefetchedKeys.add(dedupeKey);

  final hook = debugOnPrefetchImage;
  if (hook != null) {
    hook(url, cacheKey);
    return;
  }

  final ImageProvider provider = ResizeImage.resizeIfNeeded(
    maxWidth,
    null,
    CachedNetworkImageProvider(
      url,
      cacheKey: cacheKey,
      imageRenderMethodForWeb: kMediaRenderMethodForWeb,
    ),
  );
  unawaited(
    precacheImage(
      provider,
      context,
      onError: (_, _) {
        // Allow retry later if the network failed transiently.
        _prefetchedKeys.remove(dedupeKey);
      },
    ).catchError((Object _) {
      _prefetchedKeys.remove(dedupeKey);
    }),
  );
}

/// Prefetches the thumbnail (and optionally full image for non-video media) of
/// [media]. Never fetches sensitive videos.
void prefetchMediaRef(
  BuildContext context,
  common.MediaRef media, {
  bool includeFull = false,
  int? thumbMaxWidth,
}) {
  if (!context.mounted) return;
  final isVideo = media.contentType == kVideoContentType;
  if (isVideo && VideoLabel.warnings(media.videoLabels).isNotEmpty) return;
  if (media.thumbUrl.isNotEmpty) {
    prefetchImageUrl(context, media.thumbUrl, maxWidth: thumbMaxWidth);
  }
  if (!isVideo && includeFull && media.url.isNotEmpty) {
    prefetchImageUrl(context, media.url);
  }
}

/// Prefetches media thumbnails (and optionally full photos) for all attachments
/// in [view], including a quoted post's media when present.
void prefetchPostMedia(
  BuildContext context,
  pb.PostView view, {
  bool includeFull = false,
  int? thumbMaxWidth,
}) {
  if (!context.mounted) return;
  if (!mayPrefetchMedia(context)) return;
  for (final media in view.post.media) {
    prefetchMediaRef(
      context,
      media,
      includeFull: includeFull,
      thumbMaxWidth: thumbMaxWidth,
    );
  }
  if (view.post.hasEmbedded()) {
    for (final media in view.post.embedded.media) {
      prefetchMediaRef(
        context,
        media,
        includeFull: false,
        thumbMaxWidth: thumbMaxWidth,
      );
    }
  }
}
