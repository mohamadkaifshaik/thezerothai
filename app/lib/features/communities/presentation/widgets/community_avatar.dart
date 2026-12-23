import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/media/media_cache_key.dart';
import '../../../../shared/widgets/primitives/display/app_tile_icon.dart';

/// A community's picture: its avatar in the tile's rounded square when
/// [url] (or a just-picked [bytes]) is set, else the default teal tile
/// with the groups glyph.
///
/// - Square, not round, so a community never reads as a person.
/// - Decoded at display size through the shared media disk cache (rows pass
///   the 96 px thumbnail; the hero and the editor the 400 px image).
/// - **Load error: the default tile**, for this widget's life (cleared when
///   [url] changes). A replaced avatar is deleted from the bucket a day or two
///   later, and one whose uploader deleted their account is gone at once, so
///   a missing object is an expected answer, not a bug.
/// - Decoration only: the name beside it speaks for the row.
class CommunityAvatar extends StatefulWidget {
  const CommunityAvatar({
    super.key,
    required this.url,
    this.bytes,
    this.size = AppSpacing.xxl,
    this.maxDecodePx = 400,
  });

  /// The avatar URL; empty shows the default tile.
  final String url;

  /// A local, unsaved picture; shown instead of [url].
  final Uint8List? bytes;

  final double size;

  /// Upper bound for the decoded width and height in pixels.
  final int maxDecodePx;

  /// The tile's corner radius at [size]: the default tile's ratio.
  static double radiusFor(double size) =>
      size * AppRadius.thumb / AppSpacing.xxl;

  @override
  State<CommunityAvatar> createState() => _CommunityAvatarState();
}

class _CommunityAvatarState extends State<CommunityAvatar> {
  String? _failedUrl;

  @override
  void didUpdateWidget(CommunityAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _failedUrl = null;
  }

  void _onError(String failing) {
    void mark() {
      if (mounted && widget.url == failing && _failedUrl != failing) {
        setState(() => _failedUrl = failing);
      }
    }

    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      mark();
    } else {
      SchedulerBinding.instance.addPostFrameCallback((_) => mark());
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final url = widget.url;
    final local = widget.bytes;
    final showNetwork = local == null && url.isNotEmpty && _failedUrl != url;
    if (local == null && !showNetwork) {
      return AppTileIcon(icon: Icons.groups_outlined, size: size);
    }
    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(
      1,
      widget.maxDecodePx,
    );
    final ImageProvider provider = local != null
        ? MemoryImage(local)
        : CachedNetworkImageProvider(
            url,
            cacheKey: stableMediaCacheKey(url),
            imageRenderMethodForWeb: kMediaRenderMethodForWeb,
          );
    final tint = AppTileIcon.glyphColor(context)
        .withValues(alpha: AppTileIcon.tintAlpha);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(CommunityAvatar.radiusFor(size)),
        child: SizedBox.square(
          dimension: size,
          child: ColoredBox(
            color: tint,
            child: Image(
              image: ResizeImage(
                provider,
                width: pixels,
                height: pixels,
                policy: ResizeImagePolicy.fit,
              ),
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (context, error, stack) {
                if (showNetwork) _onError(url);
                return AppTileIcon(icon: Icons.groups_outlined, size: size);
              },
            ),
          ),
        ),
      ),
    );
  }
}
