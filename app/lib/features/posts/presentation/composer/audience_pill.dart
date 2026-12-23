import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../domain/compose_audience.dart';

/// The audience pill of the composer (`composer.md` §2): "Everyone ▾"
/// or the community's name, outlined, with a globe (or a people glyph for a
/// community) before it.
/// A 48dp-high tap target around the pill opens "Choose audience". Spoken
/// as one button: "Choose audience, <label>". A long community name ends in an
/// ellipsis; the pill never grows past its parent.
class AudiencePill extends StatelessWidget {
  const AudiencePill({super.key, required this.audience, required this.onTap});

  final ComposeAudience audience;

  /// Null while the post is being sent (shown disabled).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = onTap != null;
    final fill = AppPostDetail.replyBarFill(context);
    final color = !enabled
        ? theme.colorScheme.onSurfaceVariant
        : theme.colorScheme.onSurface;
    final outline = AppPostDetail.controlBorder(context);
    final radius = BorderRadius.circular(AppRadius.pill);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      // As wide as its label, so the pills stand in one line.
      widthFactor: 1,
      heightFactor: 1,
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
                    constraints: BoxConstraints(minHeight: 36),
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: AppSpacing.smd,
                        end: AppSpacing.smd,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            audience.isCommunity
                                ? Icons.groups_outlined
                                : Icons.language,
                            size: 16,
                            color: color,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              audience.label,
                              // Two lines at large text, so it stays whole.
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: color,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          DzIcon(DzIcons.chevronDown, size: 14, color: color),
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
