import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../shared/format/calendar_day.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../data/graph_repository.dart';
import '../../settings/presentation/settings_up.dart';
import 'bloc/user_list_cubit.dart';
import 'graph_error_messages.dart';
import 'widgets/paged_user_list.dart';
import 'widgets/user_list_row.dart';

enum _ManagedAccountsKind { blocked, muted }

/// Settings → Blocked accounts (only shown when the graph flag is on, see
/// `SettingsScreen`), the first tab of "Blocked and muted". Unblocking is
/// optimistic with an "Undo" snackbar (undo = Block again, with a fresh
/// idempotency key).
class BlockedAccountsScreen extends StatelessWidget {
  const BlockedAccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _ManagedAccountsScreen(kind: _ManagedAccountsKind.blocked);
  }
}

/// The Muted tab of the same page.
class MutedAccountsScreen extends StatelessWidget {
  const MutedAccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _ManagedAccountsScreen(kind: _ManagedAccountsKind.muted);
  }
}

class _ManagedAccountsScreen extends StatefulWidget {
  const _ManagedAccountsScreen({required this.kind});

  final _ManagedAccountsKind kind;

  @override
  State<_ManagedAccountsScreen> createState() => _ManagedAccountsScreenState();
}

class _ManagedAccountsScreenState extends State<_ManagedAccountsScreen> {
  static const _uuid = Uuid();

  late final GraphRepository _graphRepository = context.read<GraphRepository>();
  late final UserListCubit _cubit = UserListCubit(
    fetchPage: widget.kind == _ManagedAccountsKind.blocked
        ? _graphRepository.listBlockedUsers
        : _graphRepository.listMutedUsers,
  )..loadFirstPage();

  bool get _isBlocked => widget.kind == _ManagedAccountsKind.blocked;

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  Future<void> _removeAction(graph.UserListItem item) async {
    final userId = item.user.userId;
    final removed = _cubit.removeUser(userId);
    if (removed == null) return;
    final (removedItem, index) = removed;
    try {
      if (_isBlocked) {
        await _graphRepository.unblock(
          userId: userId,
          idempotencyKey: _uuid.v4(),
        );
      } else {
        await _graphRepository.unmute(
          userId: userId,
          idempotencyKey: _uuid.v4(),
        );
      }
      if (!mounted) return;
      showAppSnack(
        context,
        _doneMessage(removedItem),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => _undo(removedItem, index),
        ),
      );
    } on AppException catch (e) {
      // The unblock/unmute call itself failed: put the row back.
      _cubit.restoreItem(removedItem, index);
      if (!mounted) return;
      showAppSnack(context, relationshipErrorMessage(e));
    }
  }

  /// "Unblocked @handle"; an unavailable row has no handle to name.
  String _doneMessage(graph.UserListItem item) {
    final verb = _isBlocked ? 'Unblocked' : 'Unmuted';
    final handle = item.user.handle;
    if (item.unavailable || handle.isEmpty) return '$verb the account';
    return '$verb @$handle';
  }

  Future<void> _undo(graph.UserListItem item, int index) async {
    try {
      if (_isBlocked) {
        await _graphRepository.block(
          userId: item.user.userId,
          idempotencyKey: _uuid.v4(),
        );
      } else {
        await _graphRepository.mute(
          userId: item.user.userId,
          idempotencyKey: _uuid.v4(),
        );
      }
      _cubit.restoreItem(item, index);
    } on AppException catch (e) {
      if (!mounted) return;
      showAppSnack(context, relationshipErrorMessage(e));
    }
  }

  /// "blocked Dec 12"; null for one from before the server kept the date.
  String? _since(graph.UserListItem item) => item.hasSince()
      ? '${_isBlocked ? 'blocked' : 'muted'} '
            '${formatDay(item.since.toDateTime().toLocal())}'
      : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppPageBar(
        title: 'Blocked and muted',
        onBack: () => leaveSettingsLeaf(
          context,
          _isBlocked
              ? AppRouter.blockedAccountsPath
              : AppRouter.mutedAccountsPath,
        ),
      ),
      body: SafeArea(
        // The floating bar overlays the page: the scroll view runs behind
        // it and ends with the bar's inset.
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: ShellGeometry.readableMaxWidth(context),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The two lists are two routes: a tab replaces this page with
                // the other, so Back still leaves for where this one was opened.
                AppTabBar(
                  style: AppTabBarStyle.zNotifications,
                  semanticLabel: 'Managed accounts',
                  selectedIndex: _isBlocked ? 0 : 1,
                  onChanged: (index) => context.replace(
                    index == 0
                        ? AppRouter.blockedAccountsPath
                        : AppRouter.mutedAccountsPath,
                  ),
                  tabs: const [
                    AppTab(label: 'Blocked'),
                    AppTab(label: 'Muted'),
                  ],
                ),
                _Intro(blocked: _isBlocked),
                Expanded(
                  child: PagedUserList(
                    cubit: _cubit,
                    emptyMessage: _isBlocked
                        ? "You haven't blocked anyone."
                        : "You haven't muted anyone.",
                    rowBuilder: (context, item) => UserListRow(
                      item: item,
                      handleNote: _since(item),
                      line: '',
                      showDivider: false,
                      trailing: AppPillButton(
                        label: _isBlocked ? 'Unblock' : 'Unmute',
                        variant: AppButtonVariant.outline,
                        compact: true,
                        onPressed: () => _removeAction(item),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What blocking or muting does, above the list.
class _Intro extends StatelessWidget {
  const _Intro({required this.blocked});

  final bool blocked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Text(
        blocked
            ? "They can't see your plans or message you. They aren't told "
                  'you blocked them.'
            : "You won't see their posts in your timelines. They aren't told "
                  'you muted them.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
