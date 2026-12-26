import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';

/// "This List is unavailable": the one calm state for a List the
/// server answers NOT_FOUND for. The server uses the same answer for private,
/// deleted, hidden and blocked, so the text never says which. [onUnpin] adds
/// an "Unpin from Home" button (a pinned List the user can no longer open);
/// [busy] disables it while the unpin is saved. Shared by the List detail and
/// the Home tab.
class ListUnavailableView extends StatelessWidget {
  const ListUnavailableView({super.key, this.onUnpin, this.busy = false});

  final VoidCallback? onUnpin;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return AppEmptyView(
      icon: DzIcons.list,
      title: 'This list is unavailable',
      subtitle: "You can't view this list right now.",
      action: onUnpin == null
          ? null
          : ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.minTapTarget,
              ),
              child: AppPillButton(
                label: 'Unpin from Home',
                variant: AppButtonVariant.outline,
                onPressed: busy ? null : onUnpin,
              ),
            ),
    );
  }
}
