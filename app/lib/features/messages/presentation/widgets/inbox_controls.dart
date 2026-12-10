import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/shell_shortcuts.dart';
import 'message_search_panel.dart' show kMessageSearchHint;

enum InboxFilter {
  all('All'),
  unread('Unread'),
  groups('Groups');

  const InboxFilter(this.label);

  final String label;
}

/// The inbox's search field (people and groups by name; with a query, a
/// button searches message text) and its All / Unread / Groups filter, the
/// same at every width.
class InboxControls extends StatelessWidget {
  const InboxControls({
    super.key,
    required this.controller,
    required this.filter,
    required this.onQueryChanged,
    required this.onFilterChanged,
    this.onSearchMessages,
    this.groups = true,
  });

  final TextEditingController controller;

  /// Offers the Groups filter (flag `groups`).
  final bool groups;
  final InboxFilter filter;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<InboxFilter> onFilterChanged;
  final VoidCallback? onSearchMessages;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final colors = theme.colorScheme;
    final surface = light ? AppPalette.white : colors.surfaceContainerHigh;
    final ink = light ? AppPalette.navy : colors.onSurface;
    final muted = light ? AppPalette.mutedOnLight : colors.onSurfaceVariant;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(22),
      borderSide: BorderSide(
        color: light ? AppPalette.lightContainerHighest : colors.outline,
      ),
    );
    final searchMessages = controller.text.trim().isEmpty
        ? null
        : onSearchMessages;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The shell's `/` shortcut focuses the field on screen.
          ShellSearchTarget(
            child: TextField(
              controller: controller,
              onChanged: onQueryChanged,
              textInputAction: TextInputAction.search,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontSize: 15,
                color: ink,
              ),
              decoration: InputDecoration(
                hintText: 'Search people and groups',
                hintStyle: TextStyle(color: muted),
                isDense: true,
                filled: true,
                fillColor: surface,
                constraints: const BoxConstraints(minHeight: 46),
                contentPadding: const EdgeInsets.symmetric(vertical: 12.5),
                prefixIconConstraints: const BoxConstraints.tightFor(width: 40),
                prefixIcon: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: DzIcon(DzIcons.search, size: 18, color: muted),
                  ),
                ),
                suffixIcon: searchMessages == null
                    ? null
                    : IconButton(
                        tooltip: kMessageSearchHint,
                        onPressed: searchMessages,
                        icon: const Icon(Icons.manage_search),
                      ),
                border: border,
                enabledBorder: border,
                focusedBorder: border.copyWith(
                  borderSide: BorderSide(color: colors.primary),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final option in InboxFilter.values)
                if (groups || option != InboxFilter.groups)
                  Semantics(
                    selected: option == filter,
                    child: TextButton(
                      onPressed: () => onFilterChanged(option),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 15),
                        tapTargetSize: MaterialTapTargetSize.padded,
                        visualDensity: VisualDensity.standard,
                        foregroundColor: option == filter
                            ? (light ? AppPalette.white : colors.onPrimary)
                            : ink,
                        backgroundColor: option == filter
                            ? (light ? AppPalette.navy : colors.primary)
                            : surface,
                        side: BorderSide(
                          width: 1.5,
                          color: option == filter
                              ? (light ? AppPalette.navy : colors.primary)
                              : (light
                                    ? AppPalette.mutedOnDark
                                    : colors.outline),
                        ),
                        shape: const StadiumBorder(),
                        textStyle: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: Text(option.label),
                    ),
                  ),
            ],
          ),
        ],
      ),
    );
  }
}

class PhoneInboxRequests extends StatelessWidget {
  const PhoneInboxRequests({
    super.key,
    required this.count,
    required this.onTap,
  });

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    return Semantics(
      label: 'Message requests ($count)',
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: light
                    ? AppPalette.drawerTileTeal
                    : theme.colorScheme.surfaceContainerHigh,
                child: DzIcon(
                  DzIcons.personAdd,
                  size: 22,
                  color: context.appColors.accentText,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Message requests',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: light
                        ? AppPalette.navy
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InboxCountBadge(
                count: count,
                size: 24,
                fill: light
                    ? AppPalette.navy
                    : theme.colorScheme.primaryContainer,
                ink: light
                    ? AppPalette.white
                    : theme.colorScheme.onPrimaryContainer,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class InboxCountBadge extends StatelessWidget {
  const InboxCountBadge({
    super.key,
    required this.count,
    required this.size,
    required this.fill,
    required this.ink,
  });

  final int count;
  final double size;
  final Color fill;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minWidth: size, minHeight: size),
      padding: EdgeInsets.symmetric(horizontal: size == 24 ? 7 : 6),
      alignment: Alignment.center,
      decoration: ShapeDecoration(color: fill, shape: const StadiumBorder()),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontSize: size == 24 ? 12 : 11,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
      ),
    );
  }
}
