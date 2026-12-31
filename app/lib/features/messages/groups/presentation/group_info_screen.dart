import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/primitives/buttons/app_focus_ring.dart';
import 'group_photo_upload.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../../shared/widgets/primitives/buttons/app_more_button.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_badge.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/inputs/app_search_box.dart';
import '../../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../../shared/widgets/primitives/overlays/app_prompt_dialog.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/user/person_row.dart';
import '../../../../shared/widgets/user/user_list_skeleton.dart';
import '../../domain/message_controls.dart'
    show kFeatureTimerChoices, kMessageTimerTitle;
import '../../domain/messaging_feature_flag.dart' show kFeatureInboxOrganize;
import '../../presentation/widgets/chat_row_actions.dart';
import '../../presentation/widgets/message_timer_sheet.dart';
import '../../../beacons/presentation/widgets/cards/plan_line.dart';
import '../../../beacons/presentation/widgets/cards/plan_view_builder.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../domain/group_chats.dart';
import '../domain/groups_feature_flag.dart';
import '../../presentation/widgets/message_search_panel.dart';
import 'group_copy.dart';
import 'group_cubits.dart';
import 'group_member_picker.dart';
import 'group_picture.dart';
import 'group_sender_colors.dart';
import 'new_group_screen.dart' show PickPlan;

/// Searches the messages of the group [groupId]; answers the one chosen.
Future<String?> searchGroupMessages(BuildContext context, String groupId) =>
    showChatSearch<String>(
      context,
      (context) => MessageSearchPanel(
        groupId: groupId,
        onClose: () => Navigator.of(context).pop(),
        onOpenHit: (_) {}, // no one-to-one chat is searched
        onOpenGroup: (_, messageId) => Navigator.of(context).pop(messageId),
      ),
    );

/// The member list gets a search field past this many members.
const kGroupMemberSearchFrom = 8;

/// `/messages/groups/<id>/info`: the group's name and description, the plan it
/// is about, its people with the admin actions, then the settings and the
/// encryption view, and Leave last. Shares the thread's [GroupThreadCubit].
class GroupInfoScreen extends StatefulWidget {
  const GroupInfoScreen({
    super.key,
    required this.ownUserId,
    required this.onBack,
    required this.onLeft,
    required this.pickPeople,
    this.pickPlan,
    this.photo,
    this.onFound,
  });

  final String ownUserId;
  final VoidCallback onBack;

  /// After a leave: back to the inbox.
  final VoidCallback onLeft;

  /// Opens the member picker; answers the picked user ids.
  final PickPeople pickPeople;

  /// Asks which plan the group is about; null while plans are off.
  final PickPlan? pickPlan;

  /// Picks and uploads the group's photo; null while uploads are off.
  final GroupPhotoUpload? photo;

  /// Goes to a message the search of this group found. Null: no search.
  final ValueChanged<String>? onFound;

  /// Keys for tests.
  static const muteKey = ValueKey('group-info-mute');
  static const adminsOnlyKey = ValueKey('group-info-admins-only');
  static const menuKey = ValueKey('group-info-menu');
  static const photoKey = ValueKey('group-info-photo');
  static const photoOffKey = ValueKey('group-info-photo-off');
  static const planKey = ValueKey('group-info-plan');
  static const planOffKey = ValueKey('group-info-plan-off');
  static const descriptionKey = ValueKey('group-info-description');
  static const securityKey = ValueKey('group-info-security');
  static const searchKey = ValueKey('group-info-search');
  static const timerKey = ValueKey('group-info-timer');
  static const searchMessagesKey = ValueKey('group-info-search-messages');

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> {
  Future<void> _searchMessages(String groupId) async {
    final found = await searchGroupMessages(context, groupId);
    if (found != null && mounted) widget.onFound?.call(found);
  }

  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// With `inbox_organize` a mute can end by itself.
  Future<void> _mute(GroupThreadCubit cubit, bool on) async {
    final organized =
        context.read<OnboardingBloc?>()?.state.enabledFeatures.contains(
          kFeatureInboxOrganize,
        ) ??
        false;
    if (!organized) {
      await cubit.updateSettings(muted: on);
      return;
    }
    final change = await chatChangeOf(
      context,
      on ? ChatAction.mute : ChatAction.unmute,
    );
    if (change != null) await cubit.updateChatSettings(change);
  }

  Future<void> _rename(GroupThreadCubit cubit, pb.Group group) async {
    final name = await showAppPrompt(
      context,
      confirmLabel: 'Save',
      title: 'Rename group',
      initialText: group.name,
      label: kGroupNameLabel,
      maxLength: kMaxGroupNameLength,
    );
    if (name != null && name.isNotEmpty && name != group.name) {
      await cubit.rename(name);
    }
  }

  /// The photo is on its way.
  bool _sendingPhoto = false;

  Future<void> _setPhoto(GroupThreadCubit cubit) async {
    final photo = widget.photo!;
    try {
      if (!await photo.pick() || !mounted) return;
    } on Object {
      if (mounted) showAppSnack(context, kGroupPhotoUnusable);
      return;
    }
    setState(() => _sendingPhoto = true);
    try {
      final id = await photo.upload();
      if (id != null) await cubit.updateSettings(avatarMediaId: id);
    } on Object catch (e) {
      if (mounted) showAppSnack(context, groupErrorMessage(e));
    } finally {
      photo.discard();
      if (mounted) setState(() => _sendingPhoto = false);
    }
  }

  Future<void> _choosePlan(GroupThreadCubit cubit, pb.Group group) async {
    final plan = await widget.pickPlan!(context);
    if (plan == null || plan.beacon.beaconId == group.beaconId) return;
    await cubit.updateSettings(beaconId: plan.beacon.beaconId);
  }

  Future<void> _describe(GroupThreadCubit cubit, pb.Group group) async {
    final text = await showAppPrompt(
      context,
      confirmLabel: 'Save',
      title: 'Group description',
      initialText: group.description,
      label: kGroupDescriptionLabel,
      maxLength: kGroupMaxDescriptionLength,
      multiline: true,
      helperText: kGroupDescriptionServerNote,
    );
    if (text != null && text != group.description) {
      await cubit.updateSettings(description: text);
    }
  }

  Future<void> _memberActions(
    GroupThreadCubit cubit,
    pb.Group group,
    pb.GroupMember m,
  ) async {
    if (!group.callerIsAdmin ||
        m.user.userId == widget.ownUserId ||
        m.user.userId.isEmpty) {
      return;
    }
    // A bottom sheet on a phone, a dialog on the tablet and desktop layouts.
    final choice = await showAppSheet<String>(
      context: context,
      semanticLabel: 'Member actions',
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppFocusRing(
              onPicture: true,
              radius: 0,
              child: ListTile(
                leading: DzIcon(m.admin ? DzIcons.shield : DzIcons.shield),
                title: Text(m.admin ? 'Remove as admin' : 'Make admin'),
                onTap: () => Navigator.pop(context, 'admin'),
              ),
            ),
            AppFocusRing(
              onPicture: true,
              radius: 0,
              child: ListTile(
                leading: const DzIcon(DzIcons.personRemove),
                title: Text('Remove ${groupMemberName(m)}'),
                onTap: () => Navigator.pop(context, 'remove'),
              ),
            ),
          ],
        ),
      ),
    );
    switch (choice) {
      case 'admin':
        await cubit.setAdmin(m.user.userId, admin: !m.admin);
      case 'remove':
        await cubit.removeMember(m.user.userId);
    }
  }

  Future<void> _leave(GroupThreadCubit cubit) async {
    final ok = await showAppAlertConfirm(
      context,
      title: 'Leave group?',
      message: 'You will stop getting its messages. Messages you already have stay on this device.',
      confirmLabel: 'Leave',
      destructive: true,
    );
    if (ok && await cubit.leave(widget.ownUserId) && mounted) widget.onLeft();
  }

  Future<void> _add(GroupThreadCubit cubit, pb.Group group) async {
    final present = {for (final m in group.members) m.user.userId};
    final room = groupMembersLimit(context) - group.members.length;
    if (room <= 0) return;
    final picked = await widget.pickPeople(
      context,
      exclude: present,
      max: room,
    );
    if (picked != null && picked.isNotEmpty) await cubit.addMembers(picked);
  }

  Future<void> _timer(GroupThreadCubit cubit) async {
    final more =
        context.read<OnboardingBloc?>()?.state.enabledFeatures.contains(
          kFeatureTimerChoices,
        ) ??
        false;
    final current = await cubit.disappearingTimer();
    if (!mounted) return;
    final chosen = await showAppSheet<int>(
      context: context,
      builder: (context) => MessageTimerSheet(
        current: current,
        note: kGroupTimerNote,
        more: more,
      ),
    );
    if (chosen == null || chosen == current || !mounted) return;
    await cubit.setDisappearingTimer(chosen);
  }

  void _security(GroupThread thread) {
    showAppSheet<void>(
      context: context,
      semanticLabel: 'Group security',
      builder: (context) =>
          _SecuritySheet(thread: thread, ownUserId: widget.ownUserId),
    );
  }

  bool _matches(pb.GroupMember m) {
    if (_query.isEmpty) return true;
    final q = _query.toLowerCase();
    return groupMemberName(m).toLowerCase().contains(q) ||
        m.user.handle.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<GroupThreadCubit, GroupThreadState>(
      listenWhen: (a, b) => b.notice != null && a.notice != b.notice,
      listener: (context, state) {
        showAppSnack(context, state.notice!);
        context.read<GroupThreadCubit>().clearNotice();
      },
      builder: (context, state) {
        final cubit = context.read<GroupThreadCubit>();
        final thread = state.thread;
        return Scaffold(
          appBar: AppPageBar(
            title: kGroupInfoTitle,
            onBack: widget.onBack,
            actions: [if (thread != null) ?_menu(cubit, state, thread)],
          ),
          body: thread == null
              ? state.loading
                    ? const UserListSkeleton(
                        semanticsLabel: 'Loading the group',
                      )
                    : Center(
                        child: AppEmptyView(
                          icon: DzIcons.people,
                          title: state.error ?? 'This group isn\'t available.',
                          action: AppPillButton(
                            label: 'Retry',
                            variant: AppButtonVariant.outline,
                            onPressed: cubit.load,
                          ),
                        ),
                      )
              : _body(context, cubit, state, thread),
        );
      },
    );
  }

  Widget _body(
    BuildContext context,
    GroupThreadCubit cubit,
    GroupThreadState state,
    GroupThread thread,
  ) {
    final theme = Theme.of(context);
    final group = thread.group;
    final canEdit = groupCanEditInfo(group);
    final busy = state.sending;
    final members = [
      for (final m in group.members)
        if (_matches(m)) m,
    ];
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final without = thread.encrypted
        ? thread.trust?.membersWithoutDevice ?? const []
        : const <String>[];
    final canAdd =
        group.callerIsAdmin &&
        group.members.length < groupMembersLimit(context) &&
        _query.isEmpty;
    return Center(
      child: ConstrainedBox(
        // Tablet and desktop: a readable column, as the thread's side box.
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Row(
                children: [
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      GroupPicture(
                        group: group,
                        ownUserId: widget.ownUserId,
                        size: 72,
                      ),
                      if (_sendingPhoto)
                        const AppSpinner(
                          size: AppIconSize.lg,
                          semanticsLabel: 'Sending the photo',
                        ),
                    ],
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(group.name, style: AppTextStyles.dzTitle(theme)),
                        Text(
                          '${groupPeople(group.memberCount)}'
                          '${thread.encrypted ? ', end-to-end encrypted' : ''}',
                          style: muted,
                        ),
                      ],
                    ),
                  ),
                  if (canEdit)
                    AppIconButton(
                      icon: DzIcons.compose,
                      tooltip: 'Rename group',
                      onPressed: busy ? null : () => _rename(cubit, group),
                    ),
                ],
              ),
            ),
            if (group.description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.md,
                  0,
                ),
                child: SelectableText(
                  group.description,
                  style: AppTextStyles.dzBody(theme),
                ),
              ),
            if (!thread.encrypted)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  0,
                ),
                child: Text(kGroupPlainNote, style: muted),
              ),
            _plan(group),
            _PeopleHeader(
              count: group.members.length,
              onAdd: !canAdd || busy ? null : () => _add(cubit, group),
              showAdd: canAdd,
            ),
            if (group.members.length > kGroupMemberSearchFrom)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                child: AppSearchBox(
                  key: GroupInfoScreen.searchKey,
                  controller: _search,
                  hint: kGroupSearchMembers,
                  onChanged: (v) => setState(() => _query = v.trim()),
                ),
              ),
            AppSurface(
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Column(
                children: [
                  if (members.isEmpty)
                    const ListTile(title: Text(kGroupNoMemberMatch)),
                  for (final m in members)
                    _member(context, cubit, group, m, busy: busy),
                ],
              ),
            ),
            if (without.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  0,
                ),
                child: Text(
                  '${without.map((id) => groupNameOf(group, id, ownUserId: widget.ownUserId)).join(', ')} can\'t read new messages yet.',
                  style: muted,
                ),
              ),
            const SizedBox(height: AppSpacing.md),
            SettingsGroup(
              rows: [
                SettingsRow(
                  key: GroupInfoScreen.muteKey,
                  icon: group.callerMuted ? DzIcons.bellOff : DzIcons.bell,
                  title: kGroupMuteTitle,
                  // What a switch does is said once it is on.
                  subtitle: group.callerMuted
                      ? chatMutedUntilText(context, group.settings) ??
                            kGroupMuteSubtitle
                      : null,
                  toggled: group.callerMuted,
                  onTap: busy
                      ? null
                      : () => unawaited(_mute(cubit, !group.callerMuted)),
                ),
                if (group.callerIsAdmin)
                  SettingsRow(
                    key: GroupInfoScreen.adminsOnlyKey,
                    icon: DzIcons.lock,
                    title: kGroupInfoAdminsOnlyTitle,
                    subtitle: group.infoAdminsOnly
                        ? kGroupInfoAdminsOnlySubtitle
                        : null,
                    toggled: group.infoAdminsOnly,
                    onTap: busy
                        ? null
                        : () => cubit.updateSettings(
                            infoAdminsOnly: !group.infoAdminsOnly,
                          ),
                  ),
              ],
            ),
            SettingsGroup(
              rows: [
                SettingsRow(
                  icon: DzIcons.out,
                  title: 'Leave group',
                  destructive: true,
                  onTap: busy ? null : () => _leave(cubit),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// What the page has no row for: finding a message, the words and the plan
  /// of the group, and how its messages are kept.
  Widget? _menu(
    GroupThreadCubit cubit,
    GroupThreadState state,
    GroupThread thread,
  ) {
    final group = thread.group;
    final canEdit = groupCanEditInfo(group);
    final mine = thread.encrypted && thread.joined;
    final hasPlan = group.beaconId.isNotEmpty;
    final rows = [
      if (widget.onFound != null && mine)
        (
          key: GroupInfoScreen.searchMessagesKey,
          icon: DzIcons.search,
          label: kMessageSearchHint,
          run: () => unawaited(_searchMessages(group.id)),
        ),
      if (canEdit && widget.photo != null)
        (
          key: GroupInfoScreen.photoKey,
          icon: DzIcons.camera,
          label: group.avatarUrl.isEmpty ? kGroupAddPhoto : kGroupChangePhoto,
          run: () => unawaited(_setPhoto(cubit)),
        ),
      if (canEdit && group.avatarUrl.isNotEmpty)
        (
          key: GroupInfoScreen.photoOffKey,
          icon: DzIcons.trash,
          label: kGroupRemovePhoto,
          run: () => unawaited(cubit.updateSettings(avatarMediaId: '')),
        ),
      if (canEdit)
        (
          key: GroupInfoScreen.descriptionKey,
          icon: DzIcons.document,
          label: group.description.isEmpty
              ? kGroupAddDescription
              : kGroupEditDescription,
          run: () => unawaited(_describe(cubit, group)),
        ),
      if (canEdit && widget.pickPlan != null) ...[
        (
          key: GroupInfoScreen.planKey,
          icon: DzIcons.calendar,
          label: hasPlan ? kGroupChangePlan : kGroupChoosePlan,
          run: () => unawaited(_choosePlan(cubit, group)),
        ),
        if (hasPlan)
          (
            key: GroupInfoScreen.planOffKey,
            icon: DzIcons.close,
            label: kGroupPlanOff,
            run: () => unawaited(cubit.updateSettings(beaconId: '')),
          ),
      ],
      if (mine)
        (
          key: GroupInfoScreen.timerKey,
          icon: DzIcons.clock,
          label: kMessageTimerTitle,
          run: () => unawaited(_timer(cubit)),
        ),
      if (thread.encrypted)
        (
          key: GroupInfoScreen.securityKey,
          icon: DzIcons.lock,
          label: kGroupSecurityTitle,
          run: () => _security(thread),
        ),
    ];
    if (rows.isEmpty) return null;
    return AppMoreButton<VoidCallback>(
      key: GroupInfoScreen.menuKey,
      tooltip: 'Group options',
      enabled: !state.sending && !_sendingPhoto,
      onSelected: (run) => run(),
      itemBuilder: (_) => [
        for (final row in rows)
          PopupMenuItem(
            key: row.key,
            value: row.run,
            child: AppMenuItemRow(icon: row.icon, label: row.label),
          ),
      ],
    );
  }

  /// The plan the group is about.
  Widget _plan(pb.Group group) {
    if (group.beaconId.isEmpty) return const SizedBox.shrink();
    return PlanViewBuilder(
      beaconId: group.beaconId,
      // A plan this member may not see says nothing, and can still be changed
      // by who may edit the group.
      builder: (context, plan, {required loading}) =>
          plan == null && (loading || !groupCanEditInfo(group))
          ? const SizedBox.shrink()
          : AppSurface(
              margin: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                0,
              ),
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: plan == null
                  ? const Padding(
                      padding: EdgeInsets.all(AppSpacing.md),
                      child: Text(kGroupPlanUnseen),
                    )
                  : PlanLine(
                      view: plan,
                      trailing: DzIcon(
                        DzIcons.chevronRight,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      onTap: () => openPlan(context, group.beaconId),
                    ),
            ),
    );
  }

  Widget _member(
    BuildContext context,
    GroupThreadCubit cubit,
    pb.Group group,
    pb.GroupMember m, {
    required bool busy,
  }) {
    final own = m.user.userId == widget.ownUserId;
    final name = groupMemberName(m);
    final handle = m.user.handle;
    final canAct = group.callerIsAdmin && !own && m.user.userId.isNotEmpty;
    return PersonRow(
      name: name,
      nameMaxLines: 2,
      avatarUrl: m.user.avatarUrl,
      avatarTint: groupSenderColor(context, m.user.userId),
      detail: [if (handle.isNotEmpty) '@$handle', if (own) 'you'].join(', '),
      avatarSize: 40,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      trailing: !m.admin && !canAct
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (m.admin) const AppTintBadge(label: 'Admin'),
                if (canAct)
                  AppIconButton(
                    icon: DzIcons.more,
                    dimension: 40,
                    glyphSize: 20,
                    tooltip: 'Actions for $name',
                    onPressed: busy
                        ? null
                        : () => unawaited(_memberActions(cubit, group, m)),
                  ),
              ],
            ),
    );
  }
}

/// "4 people", with the way to add some.
class _PeopleHeader extends StatelessWidget {
  const _PeopleHeader({
    required this.count,
    required this.showAdd,
    required this.onAdd,
  });

  final int count;
  final bool showAdd;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      AppSpacing.md,
      AppSpacing.sm,
      AppSpacing.xs,
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(
            header: true,
            child: Text(
              groupPeople(count),
              style: AppTextStyles.dzHeadingS(Theme.of(context)),
            ),
          ),
          if (showAdd)
            AppPillButton(
              label: 'Add people',
              icon: DzIcons.personAdd,
              variant: AppButtonVariant.text,
              compact: true,
              onPressed: onAdd,
            ),
        ],
      ),
    ),
  );
}

/// The encryption view of an encrypted group: each member's devices in the
/// group, the ones waiting to be re-added, the current epoch and whether the
/// tree matches the member list. Built from what the thread already holds:
/// no extra read.
class _SecuritySheet extends StatelessWidget {
  const _SecuritySheet({required this.thread, required this.ownUserId});

  final GroupThread thread;
  final String ownUserId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final group = thread.group;
    final trust = thread.trust;
    final without = {...?trust?.membersWithoutDevice};
    String devices(pb.GroupMember m) {
      final id = m.user.userId;
      if (without.contains(id) || m.deviceIds.isEmpty) {
        return 'No device in the group yet';
      }
      final n = m.deviceIds.length;
      final line = '$n ${n == 1 ? 'device' : 'devices'}';
      final waiting = m.rejoinDeviceIds.length;
      return waiting == 0 ? line : '$line · $waiting waiting to be added again';
    }

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: DzIcon(
                trust == null || trust.trusted
                    ? DzIcons.shield
                    : DzIcons.shield,
                color: trust == null || trust.trusted
                    ? theme.colorScheme.primary
                    : theme.colorScheme.error,
              ),
              title: const Text(kGroupSecurityTitle),
              subtitle: Text(
                trust == null || trust.trusted
                    ? '$kGroupEncryptedNote Epoch ${group.mlsEpoch}.'
                    : kGroupUntrusted,
              ),
            ),
            if (!thread.joined)
              ListTile(
                leading: const DzIcon(DzIcons.clock),
                title: Text(groupNotJoinedText(group)),
              ),
            const Divider(),
            for (final m in group.members)
              ListTile(
                dense: true,
                title: Text(
                  m.user.userId == ownUserId ? 'You' : groupMemberName(m),
                ),
                subtitle: Text(devices(m)),
              ),
          ],
        ),
      ),
    );
  }
}
