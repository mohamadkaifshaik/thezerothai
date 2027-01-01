import 'package:material_ui/material_ui.dart';

import 'article_preview_card.dart';
import 'post_attachment_frame.dart';
import 'post_content_label_badge.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../features/posts/domain/post_text_parser.dart';
import '../../../../features/profile/presentation/bloc/user_summary_cubit.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../format/relative_time.dart';
import '../../primitives/display/app_avatar.dart';
import '../../primitives/layout/fair_row.dart';
import '../../user/verified_badge.dart';
import '../menus/poll_card.dart';
import 'post_card_link_preview.dart';
import '../media/post_media.dart';
import '../gates/protected_post_box.dart';
import '../gates/unavailable_post_box.dart';

/// What a screen reader says of the media of a post in a card: "with 1 photo",
/// "with 3 photos", "with a video"; null without any. A post holds photos, or
/// one GIF, or one video.
String? spokenMedia(List<common.MediaRef> media) => switch (media) {
  [] => null,
  [final one] when one.contentType.startsWith('video/') => 'with a video',
  [final one] when one.contentType == 'image/gif' => 'with a GIF',
  [_] => 'with 1 photo',
  _ => 'with ${media.length} photos',
};

/// Why a quote's embed is not shown as the quoted post.
enum EmbedPlaceholder {
  /// Deleted, hidden or otherwise gone (`EmbeddedPost.unavailable`).
  unavailable,

  /// The viewer blocks the quoted author (local relationship cache).
  blocked,

  /// The viewer mutes the quoted author.
  muted,

  /// The quoted author protects their posts and the viewer is not an approved
  /// follower (`EMBED_VIEWER_STATE_PROTECTED`): only the author
  /// is shown.
  protected,
}

/// The quoted post inside a QUOTE: a bordered, compact copy
/// of the frozen [pb.EmbeddedPost] snapshot - author, relative time, text
/// (at most [maxTextLines]) and its thumbnails. One level only: it never
/// shows an embed of its own. Tapping it calls [onTap] (opens the quoted
/// post).
///
/// With [placeholder] set it shows the "unavailable / blocked / muted" box
/// instead of any content from the snapshot, so nothing of a hidden author
/// leaks through a copy.
class EmbeddedPostCard extends StatelessWidget {
  const EmbeddedPostCard({
    super.key,
    required this.embedded,
    this.placeholder,
    this.onTap,
    this.now,
    this.maxTextLines = 4,
    this.showLinkPreviews = false,
    this.onOpenLink,
    this.storyPill,
    this.contextCard,
    this.spokenContext,
    this.spokenAs = 'Quoted post',
  });

  final pb.EmbeddedPost embedded;
  final EmbedPlaceholder? placeholder;
  final VoidCallback? onTap;
  final DateTime? now;
  final int maxTextLines;
  final bool showLinkPreviews;

  /// Opens one of the embedded post's link previews. The quoting card passes
  /// its guarded opener here (the Full Story scam-link warning of the quoted
  /// post); null opens the link directly.
  final void Function(Uri uri)? onOpenLink;

  /// The quoted post's Full Story pill (under its text), or null for none.
  final Widget? storyPill;

  /// Readers' context on the quoted post, after everything it carries, and its
  /// words for a screen reader (the card is one node).
  final Widget? contextCard;
  final String? spokenContext;

  /// What a screen reader calls it: a quote, or a post someone linked to.
  final String spokenAs;

  static String placeholderMessage(EmbedPlaceholder placeholder) {
    return switch (placeholder) {
      EmbedPlaceholder.unavailable => 'This post is unavailable',
      EmbedPlaceholder.blocked => 'You blocked this account',
      EmbedPlaceholder.muted => 'You muted this account',
      EmbedPlaceholder.protected =>
        'This post is from an account that protects its posts.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final author = applyUserSummaryOverlay(
      embedded.author,
      watchUserSummary(context, embedded.author.userId),
    );
    final hidden = placeholder;
    if (hidden == EmbedPlaceholder.protected) {
      return ProtectedPostBox(author: author);
    }
    if (hidden != null) {
      return UnavailablePostBox(message: placeholderMessage(hidden));
    }
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final name = author.displayName.isEmpty
        ? '@${author.handle}'
        : author.displayName;
    final verified = verifiedKindOf(
      brand: author.verified,
      subscriber: author.subscriptionVerified,
    );
    final reference = now ?? DateTime.now();
    final created = embedded.hasCreatedAt()
        ? embedded.createdAt.toDateTime()
        : null;
    final time = created == null ? '' : formatRelativeTime(created, reference);
    final spoken = created == null
        ? ''
        : formatRelativeTimeSpoken(created, reference);

    // The feed post's header type: name as the post's, handle and time in
    // the post's muted body type.
    final meta = AppTextStyles.dzBody(theme).copyWith(color: muted);
    final card = PostAttachmentFrame(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm + AppSpacing.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Large text: the time gives way before the name does.
            FairRow(
              keep: {if (time.isNotEmpty) 2: .5, 0: 1},
              children: [
                AppAvatar(
                  url: author.avatarUrl,
                  radius: AppSpacing.sm,
                  name: author.displayName.isEmpty
                      ? author.handle
                      : author.displayName,
                ),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                if (verified != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  VerifiedBadge(
                    kind: verified,
                    nameStyle: theme.textTheme.titleSmall,
                  ),
                ],
                const SizedBox(width: AppSpacing.xs),
                Flexible(
                  child: Text(
                    '@${author.handle}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: meta,
                  ),
                ),
                if (time.isNotEmpty)
                  Flexible(
                    child: Text(
                      ' · $time',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: meta,
                    ),
                  ),
              ],
            ),
            if (embedded.contentLabel !=
                    pb.ContentLabel.CONTENT_LABEL_UNSPECIFIED ||
                (embedded.media.isEmpty && embedded.madeWithAi)) ...[
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  PostContentLabelBadge(
                    label: embedded.contentLabel,
                    compact: true,
                  ),
                  if (embedded.media.isEmpty && embedded.madeWithAi)
                    const AiGeneratedBadge(),
                ],
              ),
            ],
            if (embedded.text.isNotEmpty &&
                !(embedded.hasArticle() &&
                    embedded.text == embedded.article.title)) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                embedded.text,
                maxLines: maxTextLines,
                overflow: TextOverflow.ellipsis,
                // The feed post's own body type, so a quote reads the same.
                style: AppTextStyles.dzBody(theme),
              ),
            ],
            ?storyPill,
            if (showLinkPreviews)
              for (final uri in postLinks(embedded.text)) ...[
                const SizedBox(height: AppSpacing.sm),
                PostLinkPreview(
                  key: ValueKey(uri),
                  uri: uri,
                  compact: true,
                  onTap: onOpenLink == null ? null : () => onOpenLink!(uri),
                ),
              ],
            if (embedded.media.isNotEmpty && !embedded.hasArticle()) ...[
              const SizedBox(height: AppSpacing.sm),
              PostMedia(
                postId: embedded.postId,
                media: embedded.media,
                postMadeWithAi: embedded.madeWithAi,
                showPageIndicator: PostMedia.hasNoText(embedded.text),
                // A phone holds a single photo or video to 400 dp, as the
                // post's own media: a tall clip no longer fills the screen.
                maxHeight:
                    MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
                    ? AppSize.postMediaPhoneMaxHeight
                    : null,
              ),
            ],
            if (embedded.hasArticle()) ...[
              const SizedBox(height: AppSpacing.sm),
              ArticlePreviewCard(article: embedded.article),
            ],
            // The frozen poll definition, compact and read-only; the
            // whole card opens the original for live results.
            if (embedded.hasPoll()) ...[
              const SizedBox(height: AppSpacing.xs),
              PollEmbedSummary(poll: embedded.poll, now: reference),
            ],
            ?contextCard,
          ],
        ),
      ),
    );

    return Semantics(
      container: true,
      button: onTap != null,
      label: [
        '$spokenAs by $name',
        // The tick's own node is excluded with the rest: it is said here.
        ?verified?.label,
        '@${author.handle}',
        if (spoken.isNotEmpty) spoken,
        if (embedded.text.isNotEmpty) embedded.text,
        ?spokenMedia(embedded.media),
        if (embedded.hasPoll())
          PollEmbedSummary.summary(embedded.poll, reference),
        ?spokenContext,
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: card,
    );
  }
}
