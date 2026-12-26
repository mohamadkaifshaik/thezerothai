import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';

/// One tool of a composer: an accent glyph in 44 dp. [selected] (an open
/// panel, a poll that is in the post) puts it on a mint disc.
class ComposerToolButton extends StatelessWidget {
  const ComposerToolButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
  });

  final DzIconData icon;

  /// What it does; the reason, while a rule has it off.
  final String tooltip;
  final VoidCallback? onPressed;
  final bool selected;

  static const double size = 44;

  @override
  Widget build(BuildContext context) => AppTapArea(
    child: IconButton(
      tooltip: tooltip,
      isSelected: selected,
      icon: DzIcon(icon, size: 23),
      onPressed: onPressed,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(size),
        minimumSize: const Size.square(size),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const CircleBorder(),
        foregroundColor: context.appColors.accentText,
        disabledForegroundColor: context.appColors.disabledPillLabel,
        backgroundColor: selected ? context.appColors.tealTint : null,
      ),
    ),
  );
}
