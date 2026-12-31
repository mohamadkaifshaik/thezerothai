import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../primitives/buttons/app_ink_well.dart';

/// The one context line above a post: a muted icon in the avatar column and
/// muted text (`communities.md` §3). There is exactly one row per post,
/// so a caller picks the variant: [PostContextLabel.repost] wins over
/// [PostContextLabel.community]. Later labels (Pinned) add a named
/// constructor here rather than a second row.
///
/// Display only: 0 RPCs. [onTap] is non-null only for a tappable variant.
/// The height of a tappable context label's target.
const double kPostContextLabelTapHeight = AppSpacing.lg;

class PostContextLabel extends StatelessWidget {
  const PostContextLabel({
    super.key,
    required this.icon,
    required this.text,
    this.semanticsLabel,
    this.onTap,
    this.trailing,
    this.homeReferenceStyle = false,
  });

  final bool homeReferenceStyle;

  /// 'name reposted' (the viewer's own reads "You reposted").
  factory PostContextLabel.repost({
    Key? key,
    required common.AuthorSnapshot reposter,
    required bool isOwn,
    Widget? trailing,
    bool homeReferenceStyle = false,
  }) => PostContextLabel(
    key: key,
    icon: DzIcons.repost,
    homeReferenceStyle: homeReferenceStyle,
    text: repostedByLabel(reposter, isOwn),
    trailing: trailing,
  );

  /// the community name with a people icon. Tappable only with [onTap].
  factory PostContextLabel.community({
    Key? key,
    required String name,
    VoidCallback? onTap,
    Widget? trailing,
  }) => PostContextLabel(
    key: key,
    icon: DzIcons.people,
    text: name,
    // The article label starts with the community name (communities.md §4).
    semanticsLabel: name,
    onTap: onTap,
    trailing: trailing,
  );

  /// The author's own post that its community's post approval holds:
  /// "Waiting for approval in name" or "Not approved in name". Never tappable
  /// (the community feed does not list it).
  factory PostContextLabel.communityHeld({
    Key? key,
    required String name,
    required bool declined,
    Widget? trailing,
  }) {
    final text = declined
        ? 'Not approved in $name'
        : 'Waiting for approval in $name';
    return PostContextLabel(
      key: key,
      icon: declined ? DzIcons.ban : DzIcons.clock,
      text: text,
      semanticsLabel: text,
      trailing: trailing,
    );
  }

  final DzIconData icon;
  final String text;
  final String? semanticsLabel;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final tappable = onTap != null;
    final labelText = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      // dz.css `.post .note`: 13 sp, w600, muted.
      style: theme.textTheme.bodySmall?.copyWith(
        color: muted,
        fontWeight: AppTypeTokens.weightLabel,
      ),
    );
    final label = Semantics(
      container: true,
      button: tappable,
      label: semanticsLabel ?? text,
      onTap: onTap,
      excludeSemantics: true,
      // A tappable label (the community) is a compact 24 dp target (the
      // WCAG 2.5.8 minimum), so the line stays as slim as the repost one.
      child: tappable
          ? AppInkWell(
              focusOutset: AppFocusEdge.aroundText,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: kPostContextLabelTapHeight,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: 1,
                  child: labelText,
                ),
              ),
            )
          : labelText,
    );
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: homeReferenceStyle ? 41 : AppSpacing.minTapTarget,
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: homeReferenceStyle
                ? DzIcon(
                    DzIcons.repost,
                    size: 15,
                    color: muted,
                    strokeWidth: 2.2,
                  )
                : DzIcon(icon, size: AppIconSize.sm, color: muted),
          ),
        ),
        // The text starts where the post body does (the 12 dp avatar gap).
        SizedBox(width: homeReferenceStyle ? 8 : AppSpacing.smd),
        Flexible(fit: FlexFit.loose, child: label),
      ],
    );
    return Padding(
      padding: EdgeInsets.only(bottom: homeReferenceStyle ? 0 : AppSpacing.xs),
      child: trailing == null
          ? content
          : Row(
              children: [
                Expanded(child: content),
                trailing!,
              ],
            ),
    );
  }
}

/// 'name reposted', or "You reposted" for the viewer's own repost.
String repostedByLabel(common.AuthorSnapshot reposter, bool isOwn) {
  if (isOwn) return 'You reposted';
  final name = reposter.displayName.isEmpty
      ? '@${reposter.handle}'
      : reposter.displayName;
  return '$name reposted';
}
