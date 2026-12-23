import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/widgets/post/card/compact_post_row.dart';
import '../../../../shared/widgets/user/verified_badge.dart';

class SavedPhoneHint extends StatelessWidget {
  const SavedPhoneHint(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: AppFonts.body,
          fontSize: AppFontSize.small,
          height: 16 / 13,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class SavedPhoneRow extends StatelessWidget {
  const SavedPhoneRow({
    super.key,
    required this.view,
    required this.onOpen,
    this.openedAt,
    this.actionLabel,
    this.onRemove,
  });

  final pb.PostView view;
  final DateTime? openedAt;
  final VoidCallback onOpen;
  final String? actionLabel;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final post = view.post;
    final visibleEmbed =
        post.hasEmbedded() &&
        !post.embedded.unavailable &&
        view.embedViewerState ==
            pb.EmbedViewerState.EMBED_VIEWER_STATE_UNSPECIFIED;
    final repost = post.kind == pb.PostKind.POST_KIND_REPOST && visibleEmbed;
    final author = repost ? post.embedded.author : post.author;
    final name = author.displayName.isEmpty
        ? author.handle
        : author.displayName;
    final verified = verifiedKindOf(
      brand: author.verified,
      subscriber: author.subscriptionVerified,
    );
    final created = repost
        ? (post.embedded.hasCreatedAt() ? post.embedded.createdAt : null)
        : (post.hasCreatedAt() ? post.createdAt : null);
    final now = DateTime.now();
    final opened = openedAt?.toLocal();
    final time = opened != null
        ? DateUtils.isSameDay(opened, now)
              ? 'Opened today'
              : 'Opened ${_relativeTime(opened, now)}'
        : created == null
        ? ''
        : _relativeTime(created.toDateTime(), now);
    final metadata = [
      if (author.handle.isNotEmpty) '@${author.handle}',
      if (time.isNotEmpty) time,
    ].join(' · ');
    final message = repost ? post.embedded.text : post.text;
    final preview = message.trim().isNotEmpty
        ? message
        : repost
        ? _embeddedPreview(post.embedded)
        : _postPreview(post, visibleEmbed: visibleEmbed);
    return CompactPostRow(
      name: name,
      avatarUrl: author.avatarUrl,
      verified: verified,
      metadata: metadata.isEmpty ? null : TextSpan(text: metadata),
      onOpen: onOpen,
      body: Text(preview, style: CompactPostRow.bodyStyle(theme)),
      trailing: onRemove == null
          ? null
          : _SavedIconButton(
              label: actionLabel!,
              dimension: 40,
              onPressed: onRemove!,
              icon: DzIcon(
                DzIcons.save,
                size: 19,
                fill: 1,
                color: theme.brightness == Brightness.light
                    ? AppPalette.tealText
                    : colors.primary,
              ),
            ),
    );
  }

  String _relativeTime(DateTime time, DateTime now) {
    final days = now.difference(time).inDays;
    if (days >= 7 && days < 28) return '${days ~/ 7}w';
    return formatRelativeTime(time, now);
  }

  String _embeddedPreview(pb.EmbeddedPost embed) {
    if (embed.hasArticle()) return embed.article.title;
    if (embed.media.isNotEmpty) return 'View media';
    return 'View post';
  }

  String _postPreview(pb.Post post, {required bool visibleEmbed}) {
    if (post.hasArticle()) return post.article.title;
    if (post.hasBeacon() && !post.beacon.unavailable) return post.beacon.title;
    if (post.hasPoll()) return 'View poll';
    if (post.media.isNotEmpty) return 'View media';
    if (post.hasEmbedded()) {
      if (!visibleEmbed) return 'Original post unavailable';
      if (post.embedded.text.trim().isNotEmpty) return post.embedded.text;
    }
    return 'View post';
  }
}

class _SavedIconButton extends StatelessWidget {
  const _SavedIconButton({
    required this.label,
    required this.dimension,
    required this.onPressed,
    required this.icon,
  });

  final String label;
  final double dimension;
  final VoidCallback onPressed;
  final Widget icon;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox.square(
            dimension: dimension,
            child: Center(
              child: IconTheme(
                data: IconThemeData(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
                child: icon,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
