import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/identity/v1/identity.pb.dart' as pb;
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_network_image.dart';
import '../../../../shared/widgets/primitives/layout/app_surface.dart';

/// The most viewed posts since the account began (`view_count` is lifetime,
/// not of the period): rows on a phone, a table where there is room.
class TopPostsCard extends StatelessWidget {
  const TopPostsCard({
    super.key,
    required this.posts,
    required this.table,
    this.onAll,
  });

  final List<pb.CreatorTopPost> posts;
  final bool table;

  /// Opens the account's own posts; null while its handle is unknown.
  final VoidCallback? onAll;

  static const title = 'Top posts, all time';

  /// Widths of the columns: the post, then its three numbers.
  static const _flex = [58, 14, 14, 14];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final head = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: AppTypeTokens.weightLabel,
      color: theme.colorScheme.onSurfaceVariant,
    );
    return AppSurface(
      // The end is the link's own padding, so its words end where the rows do.
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: theme.textTheme.titleMedium),
              ),
              if (onAll != null)
                AppPillButton(
                  label: 'All posts',
                  variant: AppButtonVariant.text,
                  compact: true,
                  onPressed: onAll,
                ),
            ],
          ),
          if (table)
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(
                  end: AppSpacing.sm,
                  bottom: 6,
                ),
                child: _columns([
                  Text('Post', style: head),
                  for (final name in const ['Views', 'Likes', 'Replies'])
                    Text(name, textAlign: TextAlign.end, style: head),
                ]),
              ),
            ),
          for (final post in posts)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
              child: _row(context, post),
            ),
        ],
      ),
    );
  }

  static Widget _columns(List<Widget> cells) => Row(
    children: [
      for (final (i, cell) in cells.indexed)
        Expanded(flex: _flex[i], child: cell),
    ],
  );

  Widget _row(BuildContext context, pb.CreatorTopPost post) {
    final theme = Theme.of(context);
    final views = post.viewCount.toInt();
    final likes = post.likeCount.toInt();
    final replies = post.replyCount.toInt();
    final text = post.text.isEmpty ? 'Photo or video' : post.text;
    final words = theme.textTheme.titleSmall?.copyWith(
      fontWeight: AppTypeTokens.weightLabel,
    );
    final number = theme.textTheme.bodyMedium?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    String many(int n, String one, String more) =>
        '${formatCompactCount(n)} ${n == 1 ? one : more}';
    void open() => context.push(AppRouter.postPath(post.postId));
    return Semantics(
      button: true,
      onTap: open,
      label: [
        text,
        viewsSemanticsLabel(views),
        many(likes, 'like', 'likes'),
        many(replies, 'reply', 'replies'),
      ].join(', '),
      excludeSemantics: true,
      child: AppInkWell(
        key: ValueKey('insight-top-${post.postId}'),
        onTap: open,
        child: Container(
          padding: EdgeInsets.symmetric(vertical: table ? AppSpacing.sm : 10),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: context.appColors.hairline)),
          ),
          child: table
              ? _columns([
                  Row(
                    spacing: 12,
                    children: [
                      _Picture(post.thumbUrl, size: 36),
                      Expanded(
                        child: Text(
                          text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: words?.copyWith(fontSize: AppFontSize.label),
                        ),
                      ),
                    ],
                  ),
                  for (final n in [views, likes, replies])
                    Text(
                      formatCompactCount(n),
                      textAlign: TextAlign.end,
                      style: number,
                    ),
                ])
              : Row(
                  spacing: 12,
                  children: [
                    _Picture(post.thumbUrl, size: 44),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: words,
                          ),
                          Text(
                            '${many(views, 'view', 'views')}, '
                            '${many(likes, 'like', 'likes')}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// The post's own small picture, or a mark for one that is only words.
class _Picture extends StatelessWidget {
  const _Picture(this.url, {required this.size});

  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final words = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Center(
        child: DzIcon(
          DzIcons.text,
          size: size / 2,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .28),
      child: SizedBox.square(
        dimension: size,
        child: url.isEmpty
            ? words
            : AppNetworkImage(
                url,
                expand: true,
                decodeWidth: (size * MediaQuery.devicePixelRatioOf(context))
                    .round(),
                errorBuilder: (_) => words,
              ),
      ),
    );
  }
}
