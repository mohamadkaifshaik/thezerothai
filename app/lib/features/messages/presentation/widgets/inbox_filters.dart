import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/primitives/display/app_chip.dart';
import '../inbox_items.dart';

/// Which chats the inbox shows: All, Unread, Groups (flag `groups`) and
/// Archived (flag `inbox_organize`), the same at every width.
class InboxFilters extends StatelessWidget {
  const InboxFilters({
    super.key,
    required this.selected,
    required this.onSelected,
    this.groups = true,
    this.archived = true,
  });

  final InboxFilter selected;
  final ValueChanged<InboxFilter> onSelected;
  final bool groups;
  final bool archived;

  @override
  // The pills stand close under the header; their tap area reaches into it.
  Widget build(BuildContext context) => Transform.translate(
    offset: const Offset(0, -4),
    child: AppFilterPillRow(
      label: 'Filter conversations',
      pills: [
        for (final option in InboxFilter.values)
          if (switch (option) {
            InboxFilter.groups => groups,
            InboxFilter.archived => archived,
            _ => true,
          })
            AppFilterPill(
              label: option.label,
              selected: option == selected,
              onPressed: () => onSelected(option),
            ),
      ],
    ),
  );
}
