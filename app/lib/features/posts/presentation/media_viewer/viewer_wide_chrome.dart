import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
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

/// Whether a text field has the focus (a reply typed beside the photo or
/// video): the viewers leave its keys alone.
bool get viewerIsTyping =>
    FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<EditableText>() !=
    null;

/// Turns to the post before and after in a viewer that goes through posts;
/// null at an end.
typedef ViewerPager = ({VoidCallback? previous, VoidCallback? next});

/// Up and down beside the photo or video, with [middle] between them (the
/// next photo of the same post).
class ViewerPagerArrows extends StatelessWidget {
  const ViewerPagerArrows({
    super.key,
    required this.pager,
    required this.noun,
    this.middle,
  });

  final ViewerPager pager;

  /// What they turn to: "video", "post".
  final String noun;
  final Widget? middle;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: AppSpacing.smd,
    children: [
      ViewerRoundButton(
        tooltip: 'Previous $noun',
        icon: DzIcons.chevronUp,
        onPressed: pager.previous,
        size: AppPostsLayout.viewerArrow,
      ),
      ?middle,
      ViewerRoundButton(
        tooltip: 'Next $noun',
        icon: DzIcons.chevronDown,
        onPressed: pager.next,
        size: AppPostsLayout.viewerArrow,
      ),
    ],
  );
}

/// A round grey control over the black stage, with a white glyph.
class ViewerRoundButton extends StatelessWidget {
  const ViewerRoundButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.size = AppPostsLayout.photoButton,
    this.iconSize,
  });

  final String tooltip;
  final DzIconData icon;
  final VoidCallback? onPressed;
  final double size;

  /// Null: the theme's.
  final double? iconSize;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: DzIcon(icon, size: iconSize),
    style: IconButton.styleFrom(
      minimumSize: Size.square(size),
      backgroundColor: AppPhotoPanel.pill,
      disabledBackgroundColor: AppPhotoPanel.pill,
      foregroundColor: AppColors.onPhotoBackground,
      disabledForegroundColor: AppPhotoPanel.muted,
    ),
  );
}

/// The title of the top row: "2 of 4", "Videos".
class ViewerTitle extends StatelessWidget {
  const ViewerTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.fade,
    softWrap: false,
    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontSize: AppFontSize.body,
      fontWeight: AppTypeTokens.weightUi,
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
      icon: toRight ? DzIcons.chevronRight : DzIcons.back,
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
      child: AppInkWell(
        focusOutset: AppFocusEdge.aroundText,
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
                      style: style?.copyWith(
                        fontWeight: AppTypeTokens.weightUi,
                      ),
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
