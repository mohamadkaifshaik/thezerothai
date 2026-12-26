import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../media/media_cache_key.dart';

/// A picture from the network: the shared disk cache, the signed link's stable
/// key, a flat fill while it loads and a broken-image glyph when it fails.
///
/// Pass [decodeWidth] (device pixels) for anything smaller than the screen, so
/// a list never decodes full-size photos. A person is `AppAvatar`; a post's
/// own photos are `PostMedia`.
class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage(
    this.url, {
    super.key,
    this.fit = BoxFit.cover,
    this.decodeWidth,
    this.expand = false,
    this.fade = true,
    this.placeholder,
    this.errorBuilder,
  });

  final String url;
  final BoxFit fit;

  /// Null or below 1: decoded at the picture's own size.
  final int? decodeWidth;

  /// Fills its box even while there is nothing to draw.
  final bool expand;

  /// False shows the picture at once, for one that replaces the same picture.
  final bool fade;

  /// While loading; the flat fill when null.
  final Widget? placeholder;

  /// When it fails; [AppImageError] when null.
  final WidgetBuilder? errorBuilder;

  @override
  Widget build(BuildContext context) {
    final px = decodeWidth ?? 0;
    return CachedNetworkImage(
      imageUrl: url,
      cacheKey: stableMediaCacheKey(url),
      imageRenderMethodForWeb: kMediaRenderMethodForWeb,
      fit: fit,
      width: expand ? double.infinity : null,
      height: expand ? double.infinity : null,
      memCacheWidth: px > 0 ? px : null,
      fadeInDuration: fade ? const Duration(milliseconds: 500) : Duration.zero,
      fadeOutDuration: fade ? const Duration(seconds: 1) : Duration.zero,
      placeholder: (context, _) =>
          placeholder ??
          ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHigh),
      errorWidget: (context, _, _) =>
          errorBuilder?.call(context) ?? const AppImageError(),
    );
  }
}

/// What stands where a picture failed to load.
class AppImageError extends StatelessWidget {
  const AppImageError({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colors.surfaceContainerHigh,
      child: Center(
        child: DzIcon(DzIcons.image, color: colors.onSurfaceVariant),
      ),
    );
  }
}
