import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/shell_shortcuts.dart';
import '../../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../search/presentation/widgets/search/app_search_field.dart';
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
    final ink = light ? AppPalette.navy : colors.onSurface;
    final muted = light ? AppPalette.mutedOnLight : colors.onSurfaceVariant;
    // The shared 44 dp search pill (the Explore header's look).
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      borderSide: BorderSide.none,
    );
    final searchMessages = controller.text.trim().isEmpty
        ? null
        : onSearchMessages;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppHeaderTokens.visualInset,
            ),
            // The shell's `/` shortcut focuses the field on screen.
            child: ShellSearchTarget(
              child: TextField(
                controller: controller,
                onChanged: onQueryChanged,
                textInputAction: TextInputAction.search,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontSize: AppHeaderTokens.searchFont,
                  height: 1.2,
                  color: ink,
                ),
                decoration: InputDecoration(
                  hintText: 'Search people and groups',
                  hintStyle: TextStyle(color: muted),
                  isDense: true,
                  filled: true,
                  fillColor: AppSearchField.pillFill(context),
                  constraints: const BoxConstraints(
                    minHeight: AppHeaderTokens.searchHeight,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  prefixIconConstraints: const BoxConstraints.tightFor(
                    width: 40,
                  ),
                  prefixIcon: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: DzIcon(
                        DzIcons.search,
                        size: AppHeaderTokens.searchIcon,
                        color: muted,
                      ),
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
          ),
          // 12 dp from the field to the pills (with their target's slack).
          const SizedBox(height: 4),
          AppFilterPillRow(
            label: 'Filter conversations',
            pills: [
              for (final option in InboxFilter.values)
                if (groups || option != InboxFilter.groups)
                  AppFilterPill(
                    label: option.label,
                    selected: option == filter,
                    onPressed: () => onFilterChanged(option),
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
