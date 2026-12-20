import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../domain/compose_audience.dart';

/// The audience pill of the composer (`composer.md` §2): "Everyone ▾"
/// or the community's name. The phone composer uses an outlined pill with a
/// globe, and the other layouts use an accent outline.
/// A 48dp-high tap target around the pill opens "Choose audience". Spoken
/// as one button: "Choose audience, <label>". A long community name ends in an
/// ellipsis; the pill never grows past its parent.
class AudiencePill extends StatelessWidget {
  const AudiencePill({
    super.key,
    required this.audience,
    required this.onTap,
    this.mobilePost = false,
  });

  final ComposeAudience audience;

  /// Null while the post is being sent (shown disabled).
  final VoidCallback? onTap;
  final bool mobilePost;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = onTap != null;
    final light = theme.brightness == Brightness.light;
    // The phone composer: an outlined pill on the page, with a globe (or a
    // people glyph for a community) before the label.
    final fill = mobilePost ? AppComposerTray.sheet(context) : null;
    final color = !enabled
        ? theme.colorScheme.onSurfaceVariant
        : mobilePost
        ? (light ? AppPostDetail.inkLight : theme.colorScheme.onSurface)
        : context.appColors.accentText;
    final outline = mobilePost ? AppPostDetail.rule(context) : color;
    final radius = BorderRadius.circular(AppRadius.pill);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: 'Choose audience, ${audience.label}',
        excludeSemantics: true,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: radius,
                onTap: onTap,
                child: Ink(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    color: fill,
                    border: Border.all(color: outline),
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: mobilePost
                          ? 34
                          : AppSize.pillCompact - AppSpacing.xs,
                    ),
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: AppSpacing.smd,
                        end: mobilePost ? AppSpacing.smd : AppSpacing.xs,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (mobilePost) ...[
                            Icon(
                              audience.isCommunity
                                  ? Icons.groups_outlined
                                  : Icons.language,
                              size: 16,
                              color: color,
                            ),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Text(
                              audience.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: color,
                                fontSize: mobilePost ? 14 : null,
                                fontWeight: mobilePost
                                    ? FontWeight.w600
                                    : FontWeight.w700,
                              ),
                            ),
                          ),
                          if (mobilePost) ...[
                            const SizedBox(width: 4),
                            DzIcon(DzIcons.chevronDown, size: 14, color: color),
                          ] else
                            Icon(
                              Icons.arrow_drop_down,
                              size: AppIconSize.lg,
                              color: color,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
