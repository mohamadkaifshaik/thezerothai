part of 'profile_header.dart';

/// Opens the report sheet for [profile]'s account.
Future<ReportOutcome> _reportAccount(
  BuildContext context,
  identity.Profile profile, {
  required bool offerBlock,
}) {
  return showReportSheet(
    context,
    targetType: ReportTargetType.REPORT_TARGET_TYPE_ACCOUNT,
    targetId: profile.userId,
    subject: '@${profile.handle}',
    blockLabel: offerBlock ? 'Block @${profile.handle}' : null,
  );
}

const _repostsValue = 'reposts';

const _repostsItem = PopupMenuItem(
  value: _repostsValue,
  child: AppMenuItemRow.dz(icon: DzIcons.repost, label: 'Reposts'),
);

/// The Lists rows of the overflow menu: Add/remove and View.
const _addToListsValue = 'lists_add';
const _viewListsValue = 'lists_view';

/// "View Lists" is hidden on a protected profile the viewer does not
/// follow (the server answers PROTECTED_ACCOUNT / NOT_FOUND for its Lists).
/// [following] is null when the relationship is unknown (graph off): hidden
/// then too.
bool _canViewLists(identity.Profile profile, {required bool? following}) =>
    !profile.isPrivate || (following ?? false);

List<PopupMenuEntry<String>> _listsMenuItems({
  required bool canAdd,
  required bool canView,
}) => [
  if (canAdd)
    PopupMenuItem(
      value: _addToListsValue,
      child: AppMenuItemRow(
        icon: Icons.playlist_add,
        label: 'Add or remove from lists',
      ),
    ),
  if (canView)
    PopupMenuItem(
      value: _viewListsValue,
      child: AppMenuItemRow(icon: Icons.list_alt, label: 'View lists'),
    ),
];

/// Runs a Lists menu row; false when [value] is not one of them.
bool _handleListsValue(
  BuildContext context,
  String value,
  identity.Profile profile,
) {
  switch (value) {
    case _addToListsValue:
      unawaited(_addToLists(context, profile));
      return true;
    case _viewListsValue:
      unawaited(
        context.push(
          AppRouter.userListsPath(profile.userId),
          extra: profile.handle,
        ),
      );
      return true;
  }
  return false;
}

Future<void> _addToLists(BuildContext context, identity.Profile profile) async {
  final router = GoRouter.of(context);
  final result = await showAddToListsSheet(
    context,
    repository: context.read<ListsRepository>(),
    userId: profile.userId,
    handle: profile.handle,
  );
  if (result == AddToListsResult.createList) {
    unawaited(router.push(AppRouter.listsPath));
  }
}

/// "Report" and the Lists rows, for a profile with the graph flag off (no
/// Block/Mute).
class _ReportOnlyMenu extends StatelessWidget {
  const _ReportOnlyMenu({
    required this.profile,
    required this.canReport,
    required this.listsEnabled,
    required this.onReposts,
  });

  final identity.Profile profile;
  final bool canReport;
  final bool listsEnabled;
  final VoidCallback? onReposts;

  @override
  Widget build(BuildContext context) {
    return AppMoreButton(
      onCover: true,
      tooltip: 'More options',
      onSelected: (value) {
        if (value == _repostsValue) return onReposts?.call();
        if (listsEnabled && _handleListsValue(context, value, profile)) {
          return;
        }
        unawaited(_reportAccount(context, profile, offerBlock: false));
      },
      itemBuilder: (context) => [
        if (onReposts != null) _repostsItem,
        if (listsEnabled)
          ..._listsMenuItems(
            canAdd: true,
            canView: _canViewLists(profile, following: null),
          ),
        if (canReport)
          PopupMenuItem(
            value: 'report',
            child: AppMenuItemRow(
              icon: Icons.flag_outlined,
              label: 'Report @${profile.handle}',
            ),
          ),
      ],
    );
  }
}

class _OverflowMenu extends StatelessWidget {
  const _OverflowMenu({
    required this.profile,
    required this.canReport,
    required this.listsEnabled,
    required this.onReposts,
  });

  final identity.Profile profile;
  final bool canReport;
  final bool listsEnabled;
  final VoidCallback? onReposts;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<RelationshipCubit, RelationshipState>(
      builder: (context, state) {
        final cubit = context.read<RelationshipCubit>();
        final relationship = state.relationship;
        return AppMoreButton(
          onCover: true,
          tooltip: 'More options',
          onSelected: (value) async {
            if (value == _repostsValue) return onReposts?.call();
            if (listsEnabled && _handleListsValue(context, value, profile)) {
              return;
            }
            switch (value) {
              case 'mute':
                await cubit.mute();
              case 'unmute':
                await cubit.unmute();
              case 'block':
                final confirmed = await showBlockConfirmationDialog(context);
                if (confirmed) await cubit.block();
              case 'unblock':
                await cubit.unblock();
              case 'report':
                final outcome = await _reportAccount(
                  context,
                  profile,
                  offerBlock: !relationship.blocking,
                );
                if (outcome == ReportOutcome.blockRequested &&
                    context.mounted) {
                  final confirmed = await showBlockConfirmationDialog(context);
                  if (confirmed) await cubit.block();
                }
            }
          },
          itemBuilder: (context) => [
            if (onReposts != null) _repostsItem,
            PopupMenuItem(
              value: relationship.muting ? 'unmute' : 'mute',
              child: AppMenuItemRow(
                icon: relationship.muting
                    ? Icons.volume_up_outlined
                    : Icons.volume_off_outlined,
                label: relationship.muting ? 'Unmute' : 'Mute',
              ),
            ),
            PopupMenuItem(
              value: relationship.blocking ? 'unblock' : 'block',
              child: AppMenuItemRow(
                icon: relationship.blocking
                    ? Icons.lock_open_outlined
                    : Icons.block,
                label: relationship.blocking ? 'Unblock' : 'Block',
                destructive: !relationship.blocking,
              ),
            ),
            if (listsEnabled)
              ..._listsMenuItems(
                canAdd: !relationship.blocking,
                canView: _canViewLists(
                  profile,
                  following:
                      relationship.followState ==
                      graph.FollowState.FOLLOW_STATE_FOLLOWING,
                ),
              ),
            if (canReport)
              PopupMenuItem(
                value: 'report',
                child: AppMenuItemRow(
                  icon: Icons.flag_outlined,
                  label: 'Report @${profile.handle}',
                ),
              ),
          ],
        );
      },
    );
  }
}
