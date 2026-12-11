import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';

import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../../notifications/presentation/bloc/push_cubit.dart';
import '../../presentation/widgets/inbox_controls.dart' show InboxFilter;
import '../domain/group_chats.dart';
import 'group_copy.dart';
import 'group_cubits.dart';

/// The groups block at the top of the Messages inbox: a "New group" row and
/// one row per group (newest first). Needs a [GroupListCubit] above it.
///
/// The inbox's search and filter narrow it as they narrow the conversations:
/// [query] matches the group name, [InboxFilter.unread] keeps groups with
/// unread messages. While they hide every group the block is gone.
class GroupsSection extends StatelessWidget {
  const GroupsSection({
    super.key,
    required this.ownUserId,
    required this.onOpenGroup,
    required this.onNewGroup,
    this.selectedId,
    this.filter = InboxFilter.all,
    this.query = '',
    this.matches,
    this.showError = true,
  });

  final InboxFilter filter;
  final String query;

  /// False while the inbox already shows a blocking error for the same
  /// failure, so the network error is not shown twice.
  final bool showError;

  /// Told how many group rows show (after the frame), so the inbox knows
  /// whether its own "nothing found" view is true.
  final ValueNotifier<int>? matches;

  /// The groups [filter] and [query] keep, in order.
  List<pb.Group> shown(List<pb.Group> groups) {
    final q = query.trim().toLowerCase();
    return [
      for (final g in groups)
        if ((filter != InboxFilter.unread || g.unreadCount > 0) &&
            (q.isEmpty || g.name.toLowerCase().contains(q)))
          g,
    ];
  }

  final String ownUserId;
  final void Function(String groupId) onOpenGroup;
  final VoidCallback? onNewGroup;

  /// The group open beside the list (band B), highlighted.
  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<GroupListCubit, GroupListState>(
      builder: (context, state) {
        final theme = Theme.of(context);
        final groups = shown(state.groups);
        final matches = this.matches;
        if (matches != null && matches.value != groups.length) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            matches.value = groups.length;
          });
        }
        final filtering = filter != InboxFilter.all || query.trim().isNotEmpty;
        if (filtering && groups.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      kGroupsTitle,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  if (onNewGroup != null)
                    TextButton.icon(
                      onPressed: onNewGroup,
                      icon: const Icon(Icons.group_add_outlined),
                      label: const Text(kNewGroupTitle),
                    ),
                ],
              ),
            ),
            if (showError && state.error != null && state.groups.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(state.error!, style: theme.textTheme.bodySmall),
              ),
            for (final g in groups)
              _GroupRow(
                group: g,
                ownUserId: ownUserId,
                selected: g.id == selectedId,
                onTap: () => onOpenGroup(g.id),
              ),
            const Divider(height: 1),
          ],
        );
      },
    );
  }
}

class _GroupRow extends StatelessWidget {
  const _GroupRow({
    required this.group,
    required this.ownUserId,
    required this.selected,
    required this.onTap,
  });

  final pb.Group group;
  final String ownUserId;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unread = group.unreadCount.toInt();
    return ListTile(
      onTap: onTap,
      selected: selected,
      // The same selected-row background as a conversation row.
      selectedTileColor: context.appColors.selectedRow,
      selectedColor: theme.colorScheme.onSurface,
      leading: CircleAvatar(
        child: Text(group.name.characters.firstOrNull?.toUpperCase() ?? '#'),
      ),
      title: Row(
        children: [
          Flexible(child: Text(group.name, overflow: TextOverflow.ellipsis)),
          if (group.encryption == GroupEncryption.GROUP_ENCRYPTION_MLS)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Icon(
                Icons.lock_outline,
                size: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
      subtitle: Text(
        groupPreview(group, ownUserId: ownUserId),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: unread > 0
          ? Badge(label: Text(unread > 99 ? '99+' : '$unread'))
          : null,
    );
  }
}

/// [GroupsSection] with its own [GroupListCubit]: loads on first build, on a
/// group push or sync nudge, and each time the inbox is shown again (a route
/// above it was popped, such as a group just created or left).
class InboxGroups extends StatefulWidget {
  const InboxGroups({
    super.key,
    required this.chats,
    required this.ownUserId,
    required this.canCreate,
    this.selectedId,
    this.onOpenGroup,
    this.onNewGroup,
    this.filter = InboxFilter.all,
    this.query = '',
    this.matches,
    this.showError = true,
  });

  final GroupChats chats;

  /// See [GroupsSection.showError].
  final bool showError;

  /// The inbox's search and filter ([GroupsSection]).
  final InboxFilter filter;
  final String query;
  final ValueNotifier<int>? matches;
  final String ownUserId;

  /// False in read-only messaging: no New group action.
  final bool canCreate;

  /// The group open beside the list (band B), highlighted.
  final String? selectedId;

  /// Opens a group and New group; default `push` (the list panes replace the
  /// open page instead).
  final void Function(String groupId)? onOpenGroup;
  final VoidCallback? onNewGroup;

  @override
  State<InboxGroups> createState() => _InboxGroupsState();
}

class _InboxGroupsState extends State<InboxGroups> {
  late final GroupListCubit _cubit = GroupListCubit(widget.chats)..load();
  ValueListenable<TickerModeData>? _shown;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown = TickerMode.getValuesNotifier(context);
    if (!identical(shown, _shown)) {
      _shown?.removeListener(_onShown);
      _shown = shown..addListener(_onShown);
    }
  }

  void _onShown() {
    if (_shown?.value.enabled ?? false) unawaited(_cubit.load());
  }

  @override
  void dispose() {
    _shown?.removeListener(_onShown);
    unawaited(_cubit.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _cubit,
      child: BlocListener<PushCubit, PushState>(
        listenWhen: (a, b) => b.groupPushes > a.groupPushes,
        listener: (context, _) => _cubit.load(),
        child: GroupsSection(
          ownUserId: widget.ownUserId,
          selectedId: widget.selectedId,
          filter: widget.filter,
          query: widget.query,
          matches: widget.matches,
          showError: widget.showError,
          onOpenGroup:
              widget.onOpenGroup ??
              (id) => context.push(AppRouter.groupPath(id)),
          onNewGroup: !widget.canCreate
              ? null
              : widget.onNewGroup ?? () => context.push(AppRouter.groupNewPath),
        ),
      ),
    );
  }
}
