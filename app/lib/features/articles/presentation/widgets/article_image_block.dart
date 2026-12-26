import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' show MediaRef;
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/display/app_network_image.dart';
import '../../../../shared/widgets/primitives/overlays/app_image_viewer.dart';
import '../../../media/domain/processed_image.dart' show kGifContentType;
import '../../domain/article.dart';

/// An article's inline image in the reader: the server-resolved [media]
/// (thumb here, the full image in the viewer) with its caption under it.
///
/// No [media] (the image was deleted, withheld or is not usable) or [enabled]
/// false (`article_images` off for this reader) shows a quiet placeholder: an
/// unavailable image never fails the article.
class ArticleImageBlock extends StatelessWidget {
  const ArticleImageBlock({
    super.key,
    required this.block,
    required this.media,
    this.enabled = true,
  });

  final ArticleBlock block;
  final MediaRef? media;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ref = enabled ? media : null;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final thumb = ref == null
        ? ''
        : (ref.thumbUrl.isNotEmpty ? ref.thumbUrl : ref.url);
    final Widget picture;
    if (ref == null || thumb.isEmpty) {
      picture = ArticleImagePlaceholder(label: block.altText);
    } else {
      final ratio = ref.width > 0 && ref.height > 0
          ? (ref.width / ref.height).clamp(.4, 2.5).toDouble()
          : 4 / 3;
      picture = Semantics(
        image: true,
        button: true,
        label: block.altText.isEmpty ? 'Image' : block.altText,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: AspectRatio(
            aspectRatio: ratio,
            child: Material(
              color: colors.surfaceContainerHigh,
              child: AppInkWell(
                onTap: () => showArticleImageViewer(
                  context,
                  media: ref,
                  alt: block.altText,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final px =
                        constraints.maxWidth.isFinite &&
                            constraints.maxWidth > 0
                        ? (constraints.maxWidth *
                                  MediaQuery.devicePixelRatioOf(context))
                              .round()
                        : null;
                    return AppNetworkImage(thumb, decodeWidth: px);
                  },
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        picture,
        if (block.caption.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              block.caption,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

/// What stands in for an image the reader cannot show.
class ArticleImagePlaceholder extends StatelessWidget {
  const ArticleImagePlaceholder({super.key, this.label = ''});

  /// The author's alt text, kept for screen readers.
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: label.isEmpty ? 'Image unavailable' : 'Image unavailable. $label',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 96),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DzIcon(DzIcons.image, color: colors.onSurfaceVariant),
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(
                      'Image unavailable',
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: colors.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens [media] full size in the shared viewer.
Future<void> showArticleImageViewer(
  BuildContext context, {
  required MediaRef media,
  String alt = '',
}) {
  // Opening a viewer must not silently start an animated GIF.
  final url = media.contentType == kGifContentType || media.url.isEmpty
      ? media.thumbUrl
      : media.url;
  return AppImageViewer.show(
    context,
    AppImageViewer(url: url, semanticLabel: alt.isEmpty ? 'Image' : alt),
  );
}
