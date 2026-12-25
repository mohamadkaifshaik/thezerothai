import '../../../../core/icons/dz_icon_data.dart';

import 'package:material_ui/material_ui.dart';

import 'app_chip.dart';

/// A filter pill that opens a menu under itself and answers with what was
/// chosen (Rankings, the moderators' queue).
class AppMenuPill<T> extends StatelessWidget {
  const AppMenuPill({
    super.key,
    required this.label,
    required this.spoken,
    required this.items,
    required this.onSelected,
    this.icon,
    this.selected = false,
  });

  final String label;
  final String spoken;
  final DzIconData? icon;

  /// It narrows the list now.
  final bool selected;
  final PopupMenuItemBuilder<T> items;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => AppFilterPill(
    label: label,
    semanticsLabel: spoken,
    icon: icon,
    opens: true,
    selected: selected,
    onPressed: () async {
      final pill = context.findRenderObject()! as RenderBox;
      final overlay =
          Overlay.of(context).context.findRenderObject()! as RenderBox;
      final chosen = await showMenu<T>(
        context: context,
        position: RelativeRect.fromRect(
          pill.localToGlobal(Offset(0, pill.size.height), ancestor: overlay) &
              Size(pill.size.width, 0),
          Offset.zero & overlay.size,
        ),
        items: items(context),
      );
      if (chosen != null && context.mounted) onSelected(chosen);
    },
  );
}
