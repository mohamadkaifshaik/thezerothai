import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../media/media_cache_key.dart';
import '../buttons/app_icon_button.dart';
import '../buttons/app_pill_button.dart';
import '../display/app_network_image.dart';
import '../feedback/app_spinner.dart';

/// One picture full size over a black stage: pinch to zoom up to 5x; Close,
/// Escape or back to leave. For a picture that is not a post's own (a chat
/// photo, an article's image); posts have their own viewer, with the post.
///
/// Give [bytes] for a picture this device holds, or [url] for one it loads
/// (a failed load offers Retry).
class AppImageViewer extends StatefulWidget {
  const AppImageViewer({
    super.key,
    this.bytes,
    this.url = '',
    this.semanticLabel = 'Image',
    this.closeTooltip = 'Close image',
  });

  final Uint8List? bytes;
  final String url;
  final String semanticLabel;
  final String closeTooltip;

  static Future<void> show(BuildContext context, AppImageViewer viewer) =>
      Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute(fullscreenDialog: true, builder: (_) => viewer),
      );

  @override
  State<AppImageViewer> createState() => _AppImageViewerState();
}

class _AppImageViewerState extends State<AppImageViewer> {
  int _attempt = 0;

  Future<void> _retry() async {
    await CachedNetworkImage.evictFromCache(
      widget.url,
      cacheKey: stableMediaCacheKey(widget.url),
    );
    if (mounted) setState(() => _attempt++);
  }

  Widget _picture() {
    final bytes = widget.bytes;
    if (bytes != null) return Image.memory(bytes, fit: BoxFit.contain);
    if (widget.url.isEmpty) return _failed(null);
    return AppNetworkImage(
      widget.url,
      key: ValueKey(_attempt),
      fit: BoxFit.contain,
      placeholder: const Center(child: AppSpinner(size: AppIconSize.xl)),
      errorBuilder: (_) => _failed(_retry),
    );
  }

  Widget _failed(VoidCallback? onRetry) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.sm,
      children: [
        const DzIcon(DzIcons.image, color: AppColors.onPhotoBackground),
        if (onRetry != null)
          AppPillButton(
            label: 'Retry',
            variant: AppButtonVariant.outline,
            compact: true,
            onDark: true,
            onPressed: onRetry,
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          Navigator.of(context).maybePop(),
    },
    child: Focus(
      autofocus: true,
      skipTraversal: true,
      child: Scaffold(
        backgroundColor: AppColors.photoBackground,
        body: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 5,
                  child: Center(
                    child: Semantics(
                      image: true,
                      label: widget.semanticLabel,
                      child: _picture(),
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                top: AppSpacing.sm,
                start: AppSpacing.sm,
                child: AppIconButton(
                  icon: DzIcons.close,
                  tooltip: widget.closeTooltip,
                  color: AppColors.onPhotoBackground,
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
