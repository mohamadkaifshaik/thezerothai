import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../primitives/display/app_avatar.dart';
import '../../user/verified_badge.dart';

/// A post cut down to who, when and a few words: a 40 dp avatar, one line of
/// name, tick and [metadata], then [body]. For lists that point at posts
/// (Saved, search results) rather than show them; the full post is `PostCard`.
class CompactPostRow extends StatelessWidget {
  const CompactPostRow({
    super.key,
    required this.name,
    required this.avatarUrl,
    required this.onOpen,
    this.verified,
    this.metadata,
    this.body,
    this.trailing,
  });

  final String name;
  final String avatarUrl;
  final VerifiedKind? verified;

  /// "@handle · 2h", muted, on the name's line.
  final TextSpan? metadata;
  final Widget? body;
  final VoidCallback onOpen;

  /// A control at the end, outside the tap area of the post.
  final Widget? trailing;

  static TextStyle bodyStyle(ThemeData theme) => AppTextStyles.dzTab(theme)
      .copyWith(
        color: theme.colorScheme.onSurface,
        fontWeight: FontWeight.w400,
        height: 21 / 15,
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = bodyStyle(theme);
    return InkWell(
      onTap: onOpen,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: context.appColors.hairline)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.smd,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.smd,
            children: [
              AppAvatar(url: avatarUrl, name: name),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.xs,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          if (verified case final kind?)
                            WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  start: AppSpacing.xs,
                                ),
                                child: VerifiedBadge(
                                  kind: kind,
                                  nameStyle: style,
                                  inTextSpan: true,
                                ),
                              ),
                            ),
                          if (metadata case final metadata?)
                            TextSpan(
                              text: ' ',
                              style: TextStyle(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              children: [metadata],
                            ),
                        ],
                      ),
                      style: style.copyWith(height: 19 / 15),
                    ),
                    ?body,
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}
