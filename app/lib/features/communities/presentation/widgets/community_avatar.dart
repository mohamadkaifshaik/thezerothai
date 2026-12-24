import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/media/media_cache_key.dart';
import '../../../../shared/widgets/primitives/display/app_scene.dart';
import '../../../../shared/widgets/primitives/display/app_tile_icon.dart';

/// A community's picture in a rounded square ([CommunityPicture]): square, not
/// round, so a community never reads as a person. Decoration only: the name
/// beside it speaks for the row.
class CommunityAvatar extends StatelessWidget {
  const CommunityAvatar({
    super.key,
    required this.url,
    this.scene,
    this.bytes,
    this.size = AppSpacing.xxl,
    this.maxDecodePx = 400,
  });

  /// The avatar URL; empty shows [scene].
  final String url;

  /// The drawing of its category; null is the plain tile with the groups
  /// glyph (a community being made).
  final AppSceneKind? scene;

  /// A local, unsaved picture; shown instead of [url].
  final Uint8List? bytes;

  final double size;

  /// Upper bound for the decoded width and height in pixels.
  final int maxDecodePx;

  /// The tile's corner radius at [size]: the default tile's ratio.
  static double radiusFor(double size) =>
      size * AppRadius.thumb / AppSpacing.xxl;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radiusFor(size)),
    child: SizedBox.square(
      dimension: size,
      child: CommunityPicture(
        url: url,
        scene: scene,
        bytes: bytes,
        maxDecodePx: maxDecodePx,
      ),
    ),
  );
}

/// A community's photo over the whole of its box: its avatar when [url] (or a
/// just-picked [bytes]) is set, else the drawing [scene].
///
/// - Decoded at display size through the shared media disk cache (rows pass
///   the 96 px thumbnail; cards and the editor the 400 px image).
/// - **Load error: the drawing**, for this widget's life (cleared when [url]
///   changes). A replaced avatar is deleted from the bucket a day or two
///   later, and one whose uploader deleted their account is gone at once, so
///   a missing object is an expected answer, not a bug.
class CommunityPicture extends StatefulWidget {
  const CommunityPicture({
    super.key,
    required this.url,
    required this.scene,
    this.bytes,
    this.maxDecodePx = 400,
  });

  final String url;
  final AppSceneKind? scene;
  final Uint8List? bytes;
  final int maxDecodePx;

  @override
  State<CommunityPicture> createState() => _CommunityPictureState();
}

class _CommunityPictureState extends State<CommunityPicture> {
  String? _failedUrl;

  @override
  void didUpdateWidget(CommunityPicture oldWidget) {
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

  Widget _drawing(double side) => switch (widget.scene) {
    final scene? => AppScene(scene),
    null => AppTileIcon(icon: Icons.groups_outlined, size: side),
  };

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final box = constraints.biggest;
      final url = widget.url;
      final local = widget.bytes;
      final showNetwork = local == null && url.isNotEmpty && _failedUrl != url;
      if (local == null && !showNetwork) return _drawing(box.shortestSide);
      final pixels = (box.longestSide * MediaQuery.devicePixelRatioOf(context))
          .ceil()
          .clamp(1, widget.maxDecodePx);
      final ImageProvider provider = local != null
          ? MemoryImage(local)
          : CachedNetworkImageProvider(
              url,
              cacheKey: stableMediaCacheKey(url),
              imageRenderMethodForWeb: kMediaRenderMethodForWeb,
            );
      return ExcludeSemantics(
        child: ColoredBox(
          color: AppTileIcon.glyphColor(context)
              .withValues(alpha: AppTileIcon.tintAlpha),
          child: Image(
            image: ResizeImage(
              provider,
              width: pixels,
              height: pixels,
              policy: ResizeImagePolicy.fit,
            ),
            width: box.width,
            height: box.height,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (context, error, stack) {
              if (showNetwork) _onError(url);
              return _drawing(box.shortestSide);
            },
          ),
        ),
      );
    },
  );
}
