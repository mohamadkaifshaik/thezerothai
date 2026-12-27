import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/states/app_tap_area.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_focus_edge.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/display/app_scene.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../communities/data/communities_repository.dart';
import '../../../communities/presentation/communities_error_messages.dart';
import '../../data/home_tabs_repository.dart';
import '../../data/lists_repository.dart';
import '../../domain/home_tab_entry.dart';
import '../../domain/list_look.dart';
import '../bloc/home_tabs_cubit.dart';
import '../bloc/home_tabs_state.dart';
import '../lists_error_messages.dart';
import 'pin_to_home_sheet.dart';

/// Runs a change of the Home tabs and says why when it did not stick (the
/// repository has already put the old order back).
Future<void> reportHomeTabsChange(
  BuildContext context,
  Future<AppException?> change, {
  HomeTabKind kind = HomeTabKind.list,
}) async {
  final error = await change;
  if (error == null || !context.mounted) return;
  showAppSnack(
    context,
    kind == HomeTabKind.community && error is! LimitReachedException
        ? communitiesErrorMessage(error)
        : listsErrorMessage(error),
  );
}

/// "Tabs on your Home": the tabs in their order, Following first. A tab moves
/// by dragging its handle or, without dragging, from the menu the handle opens;
/// the cross unpins it and the plus pins another List or community.
class HomeTabsCard extends StatefulWidget {
  const HomeTabsCard({
    super.key,
    this.margin = const EdgeInsets.only(bottom: AppSize.sideGap),
  });

  final EdgeInsetsGeometry margin;

  @override
  State<HomeTabsCard> createState() => _HomeTabsCardState();
}

class _HomeTabsCardState extends State<HomeTabsCard> {
  late final HomeTabsCubit _cubit = HomeTabsCubit(
    tabs: context.read<HomeTabsRepository>(),
    lists: context.read<ListsRepository>(),
    communities: context.read<CommunitiesRepository?>(),
  );

  @override
  void dispose() {
    unawaited(_cubit.close());
    super.dispose();
  }

  void _move(int from, int to) => unawaited(
    // The repository counts the place before the tab is taken out.
    reportHomeTabsChange(
      context,
      _cubit.reorder(from, to > from ? to + 1 : to),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocBuilder<HomeTabsCubit, HomeTabsState>(
      bloc: _cubit,
      builder: (context, state) {
        final tabs = state.tabs;
        final movable = tabs.length > 1 && !state.writeUnavailable;
        final pinTooltip = state.writeUnavailable
            ? "Pinning isn't available yet"
            : state.isFull
            ? 'Home is full. Unpin something first.'
            : 'Pin to Home';
        return AppSurface(
          key: const ValueKey('home-tabs'),
          margin: widget.margin,
          radius: AppRadius.box,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            'Tabs on your Home',
                            style: AppTextStyles.dzRowTitle(theme)
                                .copyWith(height: 22 / 16),
                          ),
                        ),
                        Text(
                          movable
                              ? 'Drag to change the order'
                              : 'Pin a list or a community',
                          style: AppTextStyles.dzMeta(theme),
                        ),
                      ],
                    ),
                  ),
                  AppIconButton(
                    icon: DzIcons.plus,
                    dimension: 40,
                    tooltip: pinTooltip,
                    color: context.appColors.accentText,
                    onPressed: state.isFull || state.writeUnavailable
                        ? null
                        : () => unawaited(showPinToHomeSheet(context)),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              _TabRow(
                handle: DzIcon(
                  DzIcons.lock,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                picture: DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.appColors.tealTint,
                    borderRadius: BorderRadius.circular(
                      AppListsLayout.tabTileRadius,
                    ),
                  ),
                  child: SizedBox.square(
                    dimension: AppListsLayout.tabTileSize,
                    child: Center(
                      child: DzIcon(
                        DzIcons.home,
                        size: AppIconSize.md,
                        color: context.appColors.accentText,
                      ),
                    ),
                  ),
                ),
                label: 'Following',
                line: 'Always first',
                first: true,
              ),
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: tabs.length,
                onReorderItem: _move,
                itemBuilder: (context, i) {
                  final tab = tabs[i];
                  final label = state.labelOf(tab);
                  return _TabRow(
                    key: ValueKey(tab.key),
                    handle: movable
                        ? _MoveHandle(
                            index: i,
                            label: label,
                            onUp: i == 0 ? null : () => _move(i, i - 1),
                            onDown: i == tabs.length - 1
                                ? null
                                : () => _move(i, i + 1),
                          )
                        : const SizedBox.shrink(),
                    picture: _TabPicture(tab: tab),
                    label: label,
                    line: tab.kind == HomeTabKind.community
                        ? 'Community'
                        : 'List',
                    onUnpin: state.writeUnavailable
                        ? null
                        : () => unawaited(
                            reportHomeTabsChange(
                              context,
                              _cubit.unpin(tab),
                              kind: tab.kind,
                            ),
                          ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TabRow extends StatelessWidget {
  const _TabRow({
    super.key,
    required this.handle,
    required this.picture,
    required this.label,
    required this.line,
    this.onUnpin,
    this.first = false,
  });

  final Widget handle;
  final Widget picture;
  final String label;
  final String line;
  final VoidCallback? onUnpin;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: first
              ? null
              : Border(top: BorderSide(color: context.appColors.hairline)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Row(
            spacing: AppSpacing.smd,
            children: [
              SizedBox(
                width: 22,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: handle,
                ),
              ),
              picture,
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: AppTextStyles.dzRowTitleS(theme)
                            .copyWith(fontWeight: AppTypeTokens.weightLabel),
                      ),
                      Text(line, style: AppTextStyles.dzMeta(theme)),
                    ],
                  ),
                ),
              ),
              if (onUnpin != null)
                AppIconButton(
                  icon: DzIcons.close,
                  glyphSize: 17,
                  dimension: AppListsLayout.tabTileSize,
                  tooltip: 'Unpin $label',
                  color: theme.colorScheme.onSurfaceVariant,
                  onPressed: onUnpin,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The handle of a tab: drag it, or press it for "Move up" and "Move down"
/// (a keyboard, a switch, a hand that cannot drag).
class _MoveHandle extends StatelessWidget {
  const _MoveHandle({
    required this.index,
    required this.label,
    required this.onUp,
    required this.onDown,
  });

  final int index;
  final String label;
  final VoidCallback? onUp;
  final VoidCallback? onDown;

  @override
  Widget build(BuildContext context) => ReorderableDragStartListener(
    index: index,
    child: AppTapArea(
      child: PopupMenuButton<VoidCallback>(
        tooltip: 'Move $label',
        onSelected: (move) => move(),
        itemBuilder: (_) => [
          if (onUp case final up?)
            PopupMenuItem(
              value: up,
              child: const AppMenuItemRow(
                icon: DzIcons.chevronUp,
                label: 'Move up',
              ),
            ),
          if (onDown case final down?)
            PopupMenuItem(
              value: down,
              child: const AppMenuItemRow(
                icon: DzIcons.chevronDown,
                label: 'Move down',
              ),
            ),
        ],
        child: AppFocusEdge(
          shape: const CircleBorder(),
          outset: const EdgeInsets.all(AppSpacing.sm),
          child: DzIcon(
            DzIcons.grip,
            size: AppIconSize.md,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    ),
  );
}

/// A list's drawing once its header is known, else the one its id gives it, as
/// for a community.
class _TabPicture extends StatelessWidget {
  const _TabPicture({required this.tab});

  final HomeTabEntry tab;

  @override
  Widget build(BuildContext context) {
    final list = tab.kind == HomeTabKind.community
        ? null
        : context.read<ListsRepository>().header(tab.id);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppListsLayout.tabTileRadius),
      child: SizedBox.square(
        dimension: AppListsLayout.tabTileSize,
        child: AppScene(list == null ? sceneOf(tab.id) : listScene(list)),
      ),
    );
  }
}
