import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/theme/app_theme.dart';

/// The small lock after the name of a protected account: the profile
/// header, and the author line of a post only approved followers can see. A
/// 16dp glyph in the secondary text colour, announced as "Protected account".
/// It is a plain inline glyph, not a button, so it adds no tap target; put it
/// in a `Wrap` or a `Text.rich` `WidgetSpan` so it moves under the name at a
/// large text scale instead of overlapping it.
class ProtectedBadge extends StatelessWidget {
  const ProtectedBadge({super.key, this.color});

  /// The glyph's colour; null is the secondary text colour. A header on a
  /// dark band passes its own.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Protected account',
      child: ExcludeSemantics(
        child: DzIcon(
          DzIcons.lock,
          size: AppIconSize.sm,
          color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
