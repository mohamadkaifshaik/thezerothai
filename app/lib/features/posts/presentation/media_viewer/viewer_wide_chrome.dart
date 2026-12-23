import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../engagement/presentation/widgets/post_engagement_bar.dart';
import '../../../../shared/widgets/post/card/post_action_bar.dart';
import 'photo_bottom_panel.dart';

/// The side padding of the viewers' top row in a [window] wide window; the
/// screen's Close stands at its start.
double viewerBarPadding(double window) =>
    window >= AppBreakpoints.desktop ? 20 : AppSpacing.smd;

/// The row over the photo or video on tablets and desktop: room for the
/// screen's Close, [title] in the middle, then [actions] and the post button.
class ViewerTopBar extends StatelessWidget {
  const ViewerTopBar({
    super.key,
    required this.title,
    required this.actions,
    required this.post,
  });

  final Widget title;
  final List<Widget> actions;
  final ViewerPostButton post;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: AppPostsLayout.viewerBar,
    child: Padding(
      padding: EdgeInsets.symmetric(
        horizontal: viewerBarPadding(MediaQuery.sizeOf(context).width),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Row(
          spacing: AppSpacing.sm,
          children: [
            const SizedBox(width: AppPostsLayout.photoButton),
            Expanded(child: Center(child: title)),
            // Each as tall as itself, not as the row.
            for (final action in actions) UnconstrainedBox(child: action),
            // The one label that grows with the text size.
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth * .4),
              child: post,
            ),
          ],
        ),
      ),
    ),
  );
}

/// "2 of 4".
class ViewerCounter extends StatelessWidget {
  const ViewerCounter({super.key, required this.index, required this.count});

  final int index;
  final int count;

  @override
  Widget build(BuildContext context) => Text(
    '$index of $count',
    maxLines: 1,
    overflow: TextOverflow.fade,
    softWrap: false,
    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontSize: AppFontSize.body,
      fontWeight: FontWeight.w700,
      color: AppColors.onPhotoBackground,
    ),
  );
}

/// "Hide post" while the post is beside the photo or video, "Show post"
/// (white, the way back) while it is not.
class ViewerPostButton extends StatelessWidget {
  const ViewerPostButton({
    super.key,
    required this.shown,
    required this.onPressed,
  });

  final bool shown;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    // Points where the post goes, or comes from: the end edge.
    final toRight = shown == (Directionality.of(context) == TextDirection.ltr);
    return AppPillButton(
      label: shown ? 'Hide post' : 'Show post',
      icon: toRight ? Icons.chevron_right : Icons.chevron_left,
      variant: shown ? AppButtonVariant.dark : AppButtonVariant.white,
      singleLine: true,
      onPressed: onPressed,
    );
  }
}

/// The one row under the photo while the post is hidden: who posted it and
/// what they said, the thumbnails, and the actions.
class ViewerPostRow extends StatelessWidget {
  const ViewerPostRow({
    super.key,
    required this.view,
    required this.engagement,
    this.middle,
  });

  final pb.PostView view;

  /// The `engagement` flag: without it there are no actions.
  final bool engagement;
  final Widget? middle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(
      horizontal: viewerBarPadding(MediaQuery.sizeOf(context).width),
      vertical: AppSpacing.sm,
    ),
    child: Row(
      spacing: AppSpacing.md,
      children: [
        Expanded(child: _Author(post: view.post)),
        ?middle,
        Expanded(
          child: engagement
              ? Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppPhotoPanel.sideActionsWidth,
                    ),
                    child: PostEngagementBar(
                      view: view,
                      style: PostActionBarStyle.photoViewerWide,
                      layout: PostActionBarLayout.spread,
                      iconSize: AppPhotoPanel.actionIcon,
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    ),
  );
}

class _Author extends StatelessWidget {
  const _Author({required this.post});

  final pb.Post post;

  @override
  Widget build(BuildContext context) {
    final author = post.author;
    final name = author.displayName.isEmpty
        ? '@${author.handle}'
        : author.displayName;
    final caption = post.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final open = viewerProfileOpener(context, author.userId);
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontSize: AppFontSize.body,
      color: AppColors.onPhotoBackground,
    );
    return Semantics(
      link: open != null,
      label: open == null ? name : 'Open profile of $name',
      value: caption,
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        onTap: open,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Row(
            spacing: AppSpacing.smd,
            children: [
              AppAvatar(
                url: author.avatarUrl,
                name: author.displayName,
                radius: AppPhotoPanel.authorAvatar / 2,
              ),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (caption.isNotEmpty)
                      Text(
                        caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style,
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
