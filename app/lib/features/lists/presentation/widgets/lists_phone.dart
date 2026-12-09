import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart'
    as community_pb;
import '../../../../gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import '../../../../shared/format/view_count.dart';
import '../../../communities/data/communities_repository.dart';
import '../../../communities/presentation/communities_error_messages.dart';
import '../../data/home_tabs_repository.dart';
import '../../data/lists_repository.dart';
import '../../domain/home_tab_entry.dart';
import '../bloc/home_tabs_cubit.dart';
import '../bloc/home_tabs_state.dart';
import '../lists_error_messages.dart';

class ListsPhoneHeader extends StatelessWidget {
  const ListsPhoneHeader({super.key, required this.onBack, this.onDiscover});

  final VoidCallback onBack;
  final VoidCallback? onDiscover;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: _rule(context))),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 77),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(6, 8, 10, 8),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Back',
                onPressed: onBack,
                icon: DzIcon(DzIcons.back, size: 22, color: colors.onSurface),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Semantics(
                  header: true,
                  child: const Text(
                    'Lists',
                    style: TextStyle(
                      fontFamily: AppFonts.body,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
              ),
              if (onDiscover != null)
                SizedBox.square(
                  dimension: 48,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLowest,
                          shape: BoxShape.circle,
                          boxShadow: const [
                            BoxShadow(
                              color: AppShadows.navy10,
                              offset: Offset(0, 1),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Discover lists',
                        onPressed: onDiscover,
                        icon: DzIcon(
                          DzIcons.search,
                          size: 20,
                          color: colors.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class ListsPhoneDirectory extends StatefulWidget {
  const ListsPhoneDirectory({
    super.key,
    required this.lists,
    required this.onRefresh,
    required this.onOpenList,
    required this.onEditList,
    required this.createTooltip,
    required this.footer,
    this.communities,
    this.onCreate,
  });

  final List<pb.ListInfo> lists;
  final CommunitiesRepository? communities;
  final Future<void> Function() onRefresh;
  final Future<void> Function(String) onOpenList;
  final ValueChanged<pb.ListInfo> onEditList;
  final VoidCallback? onCreate;
  final String createTooltip;
  final List<Widget> footer;

  @override
  State<ListsPhoneDirectory> createState() => _ListsPhoneDirectoryState();
}

class _ListsPhoneDirectoryState extends State<ListsPhoneDirectory> {
  late final HomeTabsCubit _tabs = HomeTabsCubit(
    tabs: context.read<HomeTabsRepository>(),
    lists: context.read<ListsRepository>(),
    communities: context.read<CommunitiesRepository?>(),
  );
  Future<MyCommunities>? _joined;

  @override
  void initState() {
    super.initState();
    _joined = widget.communities?.myCommunities();
  }

  @override
  void didUpdateWidget(ListsPhoneDirectory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.communities != widget.communities) {
      _joined = widget.communities?.myCommunities();
    }
  }

  @override
  void dispose() {
    _tabs.close();
    super.dispose();
  }

  Future<void> _report(
    Future<AppException?> action, {
    bool community = false,
  }) async {
    final error = await action;
    if (error == null || !mounted) return;
    final message = community && error is! LimitReachedException
        ? communitiesErrorMessage(error)
        : listsErrorMessage(error);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _reloadCommunities() async {
    final request = widget.communities?.myCommunities(refresh: true);
    if (request == null) return;
    setState(() => _joined = request);
    try {
      await request;
    } on AppException {
      // The directory shows its own retry without blocking the list controls.
    }
  }

  Future<void> _openCommunity(String id) async {
    await context.push(AppRouter.communityPath(id));
    if (!mounted) return;
    setState(() => _joined = widget.communities?.myCommunities());
  }

  void _toggle(HomeTabsState state, HomeTabKind kind, String id, String name) {
    final existing = state.tabs
        .where((tab) => tab.kind == kind && tab.id == id)
        .firstOrNull;
    _report(
      existing == null ? _tabs.pin(kind, id, name) : _tabs.unpin(existing),
      community: kind == HomeTabKind.community,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return BlocBuilder<HomeTabsCubit, HomeTabsState>(
      bloc: _tabs,
      builder: (context, state) => FutureBuilder<MyCommunities>(
        future: _joined,
        builder: (context, joined) {
          final communities = widget.communities == null
              ? const <community_pb.Community>[]
              : joined.data?.communities ?? const <community_pb.Community>[];
          final pinnedKeys = {for (final tab in state.tabs) tab.key};
          final knownKeys = {
            for (final c in communities) (HomeTabKind.community, c.communityId),
            for (final l in widget.lists) (HomeTabKind.list, l.listId),
          };
          Widget directoryRow({
            required HomeTabKind kind,
            required String id,
            required String name,
            required String subtitle,
            required (Color, Color) palette,
            required VoidCallback onTap,
            VoidCallback? onEdit,
          }) {
            final pinned = pinnedKeys.contains(
              HomeTabEntry(kind: kind, id: id).key,
            );
            return _DirectoryRow(
              name: name,
              subtitle: subtitle,
              palette: palette,
              pinned: pinned,
              pinDisabledReason: state.writeUnavailable
                  ? "Pinning isn't available yet"
                  : state.isFull && !pinned
                  ? 'Home is full'
                  : null,
              onTap: onTap,
              onEdit: onEdit,
              onPin: () => _toggle(state, kind, id, name),
            );
          }

          return RefreshIndicator(
            onRefresh: () =>
                Future.wait([_reloadCommunities(), widget.onRefresh()]),
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                  sliver: DecoratedSliver(
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.fromBorderSide(_rule(context)),
                    ),
                    sliver: SliverPadding(
                      padding: const EdgeInsets.all(15),
                      sliver: SliverMainAxisGroup(
                        slivers: [
                          const SliverToBoxAdapter(child: _PinnedIntro()),
                          const SliverToBoxAdapter(
                            child: _PinnedRow(label: 'Following', fixed: true),
                          ),
                          SliverReorderableList(
                            itemCount: state.tabs.length,
                            onReorderItem: (from, to) => _report(
                              _tabs.reorder(from, to > from ? to + 1 : to),
                            ),
                            itemBuilder: (context, index) {
                              final tab = state.tabs[index];
                              final label = state.labelOf(tab);
                              final canReorder =
                                  !state.writeUnavailable &&
                                  state.tabs.length > 1;
                              return _PinnedRow(
                                key: ValueKey(tab.key),
                                label: label,
                                dragIndex: canReorder ? index : null,
                                onMoveUp: canReorder && index > 0
                                    ? () => _report(
                                        _tabs.reorder(index, index - 1),
                                      )
                                    : null,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 22, 16, 24),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      SliverToBoxAdapter(
                        child: _DirectoryHeading(
                          onCreate: widget.onCreate,
                          tooltip: widget.createTooltip,
                        ),
                      ),
                      SliverList.list(
                        children: [
                          for (final (index, community) in communities.indexed)
                            directoryRow(
                              kind: HomeTabKind.community,
                              id: community.communityId,
                              name: community.name,
                              subtitle:
                                  'Community · ${formatCompactCount(community.memberCount.toInt())} '
                                  '${community.memberCount.toInt() == 1 ? 'member' : 'members'}',
                              palette: index.isEven
                                  ? (
                                      AppPalette.drawerTileTeal,
                                      AppPalette.tealText,
                                    )
                                  : (AppPalette.navy, AppPalette.tealElectric),
                              onTap: () =>
                                  _openCommunity(community.communityId),
                            ),
                          for (final list in widget.lists)
                            directoryRow(
                              kind: HomeTabKind.list,
                              id: list.listId,
                              name: list.name,
                              subtitle:
                                  'Your List · ${list.memberCount} '
                                  '${list.memberCount == 1 ? 'person' : 'people'} · '
                                  '${list.isPrivate ? 'Private' : 'Public'}',
                              palette: list.isPrivate
                                  ? (
                                      AppPalette.welcomePlanGreen,
                                      AppPalette.avatarGreen,
                                    )
                                  : (
                                      AppPalette.drawerTileBlue,
                                      AppPalette.notificationFollowInk,
                                    ),
                              onTap: () => widget.onOpenList(list.listId),
                              onEdit: () => widget.onEditList(list),
                            ),
                          // A pinned timeline can be owned by someone else or
                          // absent from the joined directory. Keep it actionable.
                          for (final tab in state.tabs)
                            if (!knownKeys.contains((tab.kind, tab.id)))
                              directoryRow(
                                kind: tab.kind,
                                id: tab.id,
                                name: state.labelOf(tab),
                                subtitle: tab.kind == HomeTabKind.community
                                    ? 'Community'
                                    : 'List',
                                palette: (
                                  AppPalette.navy,
                                  AppPalette.tealElectric,
                                ),
                                onTap: () => tab.kind == HomeTabKind.community
                                    ? _openCommunity(tab.id)
                                    : widget.onOpenList(tab.id),
                              ),
                          if (widget.lists.isEmpty &&
                              communities.isEmpty &&
                              state.tabs.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: Text("You haven't created any Lists yet."),
                            ),
                          if (widget.communities != null && joined.hasError)
                            TextButton(
                              onPressed: _reloadCommunities,
                              child: const Text(
                                "Couldn't load communities. Retry",
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                ...widget.footer,
                const ShellBottomInsetSliver(),
              ],
            ),
          );
        },
      ),
    );
  }
}

BorderSide _rule(BuildContext context) => BorderSide(
  color: Theme.of(context).brightness == Brightness.light
      ? AppPalette.lightContainerHighest
      : AppPalette.hairlineDark,
);

TextStyle _type(
  double size,
  FontWeight weight, {
  Color? color,
  double? height,
}) => TextStyle(
  fontFamily: AppFonts.body,
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
  letterSpacing: 0,
);

class _PinnedIntro extends StatelessWidget {
  const _PinnedIntro();

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Pinned to Home',
                    style: _type(16, FontWeight.w800, height: 20 / 16),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Drag to reorder',
                  textAlign: TextAlign.end,
                  style: _type(
                    13,
                    FontWeight.w400,
                    color: muted,
                    height: 17 / 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Pinned Lists become tabs on your Home timeline. Following is always first.',
            style: _type(13, FontWeight.w400, color: muted, height: 17 / 13),
          ),
        ],
      ),
    );
  }
}

const _grip = DzIconData([
  DzCircleShape(9, 6, 1.6, filled: true, stroked: false),
  DzCircleShape(15, 6, 1.6, filled: true, stroked: false),
  DzCircleShape(9, 12, 1.6, filled: true, stroked: false),
  DzCircleShape(15, 12, 1.6, filled: true, stroked: false),
  DzCircleShape(9, 18, 1.6, filled: true, stroked: false),
  DzCircleShape(15, 18, 1.6, filled: true, stroked: false),
]);

class _PinnedRow extends StatelessWidget {
  const _PinnedRow({
    super.key,
    required this.label,
    this.fixed = false,
    this.dragIndex,
    this.onMoveUp,
  });

  final String label;
  final bool fixed;
  final int? dragIndex;
  final VoidCallback? onMoveUp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final grip = SizedBox(
      width: 28,
      height: 52,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: DzIcon(
          _grip,
          size: 18,
          color: theme.brightness == Brightness.light
              ? AppPalette.uiBorderOnLight
              : AppPalette.uiBorderOnDark,
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(top: _rule(context))),
      child: Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Row(
          children: [
            if (dragIndex case final index?)
              ReorderableDragStartListener(
                index: index,
                child: ColoredBox(color: Colors.transparent, child: grip),
              )
            else
              grip,
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  label,
                  style: _type(15, FontWeight.w600, height: 19 / 15),
                ),
              ),
            ),
            if (fixed)
              Expanded(
                child: Text(
                  'Always first',
                  textAlign: TextAlign.end,
                  style: _type(
                    12,
                    FontWeight.w700,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (onMoveUp != null)
              SizedBox(
                width: 40,
                child: IconButton(
                  tooltip: 'Move $label up',
                  onPressed: onMoveUp,
                  icon: const DzIcon(
                    DzIcons.chevronUp,
                    size: 16,
                    strokeWidth: 2.4,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DirectoryHeading extends StatelessWidget {
  const _DirectoryHeading({required this.onCreate, required this.tooltip});

  final VoidCallback? onCreate;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                'YOUR LISTS',
                style: _type(
                  13,
                  FontWeight.w700,
                  color: theme.colorScheme.onSurfaceVariant,
                ).copyWith(letterSpacing: 1),
              ),
            ),
          ),
          Tooltip(
            message: tooltip,
            child: FilledButton(
              onPressed: onCreate,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12.5),
                backgroundColor: AppPalette.navy,
                foregroundColor: AppPalette.white,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.standard,
                side: theme.brightness == Brightness.dark
                    ? const BorderSide(color: AppPalette.uiBorderOnDark)
                    : BorderSide.none,
                textStyle: _type(13, FontWeight.w700),
              ),
              child: const Text('New List'),
            ),
          ),
        ],
      ),
    );
  }
}

class _DirectoryRow extends StatelessWidget {
  const _DirectoryRow({
    required this.name,
    required this.subtitle,
    required this.palette,
    required this.pinned,
    required this.pinDisabledReason,
    required this.onTap,
    this.onEdit,
    required this.onPin,
  });

  final String name;
  final String subtitle;
  final (Color, Color) palette;
  final bool pinned;
  final String? pinDisabledReason;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback onPin;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (background, foreground) = palette;
    final pinColor = pinned
        ? context.appColors.accentText
        : colors.onSurfaceVariant;
    final tooltip =
        pinDisabledReason ?? (pinned ? 'Unpin $name' : 'Pin $name to Home');
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: _rule(context))),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 1),
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: onTap,
                onLongPress: onEdit,
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(0, 12, 12, 12),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: background,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Center(
                          child: DzIcon(
                            DzIcons.list,
                            size: 22,
                            color: foreground,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: _type(
                                15,
                                FontWeight.w700,
                                height: 19 / 15,
                              ),
                            ),
                            Text(
                              subtitle,
                              style: _type(
                                13,
                                FontWeight.w400,
                                color: colors.onSurfaceVariant,
                                height: 17 / 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 44,
              child: IconButton(
                tooltip: tooltip,
                isSelected: pinned,
                onPressed: pinDisabledReason == null ? onPin : null,
                icon: DzIcon(
                  DzIcons.pin,
                  size: 20,
                  color: pinDisabledReason == null ? pinColor : null,
                  fill: pinned ? 1 : 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
