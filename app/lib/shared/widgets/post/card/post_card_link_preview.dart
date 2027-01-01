import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/share/share_links.dart';
import '../../../../core/theme/app_theme.dart';
import '../link_preview/link_preview_metadata.dart';
import '../link_preview/open_link.dart';
import 'dzeroth_link_card.dart';
import 'post_attachment_frame.dart';

export 'dzeroth_link_card.dart' show forgetInternalLinkPreviews;

/// The card of a link in a post: what a link to this app leads to
/// ([DzerothLinkCard]), or the title and description of another site's page.
class PostLinkPreview extends StatelessWidget {
  const PostLinkPreview({
    super.key,
    required this.uri,
    this.onTap,
    this.compact = false,
  });

  final Uri uri;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final open = onTap ?? () => openLink(context, uri);
    return isOwnLink(uri, ShareLinksScope.maybeOf(context)?.origin)
        ? DzerothLinkCard(uri: uri, onTap: open, compact: compact)
        : _SitePreview(uri: uri, onTap: open, compact: compact);
  }
}

class _SitePreview extends StatefulWidget {
  const _SitePreview({
    required this.uri,
    required this.onTap,
    required this.compact,
  });

  final Uri uri;
  final VoidCallback onTap;
  final bool compact;

  @override
  State<_SitePreview> createState() => _SitePreviewState();
}

class _SitePreviewState extends State<_SitePreview> {
  late Future<LinkPreviewMetadata?> _metadata = fetchLinkPreview(widget.uri);

  @override
  void didUpdateWidget(_SitePreview old) {
    super.didUpdateWidget(old);
    if (old.uri != widget.uri) _metadata = fetchLinkPreview(widget.uri);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<LinkPreviewMetadata?>(
    key: ValueKey(widget.uri),
    future: _metadata,
    builder: (context, snapshot) => _preview(
      context,
      snapshot.connectionState == ConnectionState.done ? snapshot.data : null,
    ),
  );

  Widget _preview(BuildContext context, LinkPreviewMetadata? metadata) {
    final uri = widget.uri;
    final theme = Theme.of(context);
    final fallback = uri.path.isNotEmpty && uri.path != '/'
        ? uri.path
        : uri.host;
    final title = metadata != null && metadata.title.trim().isNotEmpty
        ? metadata.title
        : fallback;
    final description = metadata?.description;
    final card = PostAttachmentFrame(
      onTap: widget.onTap,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: widget.compact ? 64 : 84,
              color: AppPalette.navyDeep,
              alignment: Alignment.center,
              child: const DzIcon(DzIcons.link, color: AppPalette.white),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.compact ? 10 : AppSpacing.smd,
                  vertical: widget.compact ? AppSpacing.sm : 10,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title != uri.host) ...[
                      Text(
                        uri.host,
                        style: AppTextStyles.dzFootnote(theme),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      title,
                      style: AppTextStyles.dzButtonS(theme),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (description != null &&
                        description.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        description,
                        style: AppTextStyles.dzMeta(theme),
                        maxLines: widget.compact ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Semantics(link: true, onTap: widget.onTap, child: card);
  }
}
