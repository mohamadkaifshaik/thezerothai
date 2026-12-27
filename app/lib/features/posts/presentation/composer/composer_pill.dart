import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';

/// What a post is set to, above its words: who sees it, who can reply, its
/// label. A 36 dp pill that opens the choice; one button to a screen reader.
class ComposerPill extends StatelessWidget {
  const ComposerPill({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.semanticsLabel,
    this.hint,
  });

  final DzIconData icon;
  final String label;

  /// Null while the post is being sent.
  final VoidCallback? onPressed;
  final String? semanticsLabel;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = onPressed != null;
    final ink = enabled
        ? context.appColors.accentText
        : theme.colorScheme.onSurfaceVariant;
    final border = theme.brightness == Brightness.dark
        ? AppPalette.controlBorderDark
        : AppPalette.controlBorderLight;
    return AppTapArea(
      child: Semantics(
        button: true,
        enabled: enabled,
        label: semanticsLabel ?? label,
        hint: hint,
        excludeSemantics: true,
        onTap: onPressed,
        child: Material(
          color: theme.brightness == Brightness.dark
              ? theme.colorScheme.surfaceContainer
              : theme.colorScheme.surfaceContainerLowest,
          shape: StadiumBorder(side: BorderSide(color: border)),
          clipBehavior: Clip.antiAlias,
          child: AppInkWell(
            customBorder: const StadiumBorder(),
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.smd),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    DzIcon(icon, size: 16, color: ink),
                    Flexible(
                      child: Text(
                        label,
                        // Two lines at large text, so it stays whole.
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: ink,
                          fontSize: AppFontSize.label,
                          fontWeight: AppTypeTokens.weightUi,
                        ),
                      ),
                    ),
                    DzIcon(DzIcons.chevronDown, size: 15, color: ink),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
