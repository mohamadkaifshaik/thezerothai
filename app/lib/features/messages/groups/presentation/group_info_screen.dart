import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_badge.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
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
    show kFeatureTimerChoices, kMessageTimerTitle, messageTimerLabel;
import '../../domain/messaging_feature_flag.dart' show kFeatureInboxOrganize;
import '../../presentation/widgets/chat_row_actions.dart';
import '../../presentation/widgets/message_timer_sheet.dart';
import '../../../beacons/presentation/widgets/cards/plan_line.dart';
import '../../../beacons/presentation/widgets/cards/plan_view_builder.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../domain/group_chats.dart';
import '../groups_feature_flag.dart';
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

  /// Goes to a message the search of this group found. Null: no search.
  final ValueChanged<String>? onFound;

  /// Keys for tests.
  static const muteKey = ValueKey('group-info-mute');
  static const adminsOnlyKey = ValueKey('group-info-admins-only');
  static const planMenuKey = ValueKey('group-info-plan-menu');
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
            ListTile(
              leading: Icon(
                m.admin
                    ? Icons.remove_moderator_outlined
                    : Icons.add_moderator_outlined,
              ),
              title: Text(m.admin ? 'Remove as admin' : 'Make admin'),
              onTap: () => Navigator.pop(context, 'admin'),
            ),
            ListTile(
              leading: const Icon(Icons.person_remove_outlined),
              title: Text('Remove ${groupMemberName(m)}'),
              onTap: () => Navigator.pop(context, 'remove'),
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
    if (ok && await cubit.leave(widget.ownUserId)) widget.onLeft();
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
          appBar: AppPageBar(title: kGroupInfoTitle, onBack: widget.onBack),
          body: thread == null
              ? const UserListSkeleton(semanticsLabel: 'Loading the group')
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
    final muted = theme.textTheme.bodyMedium?.copyWith(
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
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Row(
                children: [
                  GroupPicture(
                    group: group,
                    ownUserId: widget.ownUserId,
                    size: 72,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(group.name, style: theme.textTheme.titleLarge),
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
                      icon: Icons.edit_outlined,
                      tooltip: 'Rename group',
                      onPressed: busy ? null : () => _rename(cubit, group),
                    ),
                ],
              ),
            ),
            if (group.description.isNotEmpty || canEdit)
              _description(context, cubit, group, enabled: canEdit && !busy),
            _plan(cubit, group, enabled: canEdit && !busy),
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
                if (widget.onFound != null && thread.encrypted && thread.joined)
                  SettingsRow(
                    key: GroupInfoScreen.searchMessagesKey,
                    icon: Icons.search,
                    title: kMessageSearchHint,
                    onTap: () => unawaited(_searchMessages(group.id)),
                  ),
                SettingsRow(
                  key: GroupInfoScreen.muteKey,
                  icon: group.callerMuted
                      ? Icons.notifications_off_outlined
                      : Icons.notifications_none_outlined,
                  title: kGroupMuteTitle,
                  // What a switch does is said once it is on.
                  subtitle: group.callerMuted
                      ? chatMutedUntilText(context, group.settings) ??
                            kGroupMuteSubtitle
                      : null,
                  subtitleMaxLines: null,
                  toggled: group.callerMuted,
                  onTap: busy
                      ? null
                      : () => unawaited(_mute(cubit, !group.callerMuted)),
                ),
                if (group.callerIsAdmin)
                  SettingsRow(
                    key: GroupInfoScreen.adminsOnlyKey,
                    icon: Icons.admin_panel_settings_outlined,
                    title: kGroupInfoAdminsOnlyTitle,
                    subtitle: group.infoAdminsOnly
                        ? kGroupInfoAdminsOnlySubtitle
                        : null,
                    subtitleMaxLines: null,
                    toggled: group.infoAdminsOnly,
                    onTap: busy
                        ? null
                        : () => cubit.updateSettings(
                            infoAdminsOnly: !group.infoAdminsOnly,
                          ),
                  ),
                if (thread.encrypted && thread.joined)
                  _TimerTile(
                    key: GroupInfoScreen.timerKey,
                    cubit: cubit,
                    enabled: !busy,
                  ),
                SettingsRow(
                  key: GroupInfoScreen.securityKey,
                  icon: thread.encrypted
                      ? Icons.lock_outline
                      : Icons.lock_open_outlined,
                  title: thread.encrypted
                      ? kGroupSecurityTitle
                      : kGroupPlainNote,
                  subtitle: thread.encrypted ? kGroupEncryptedNote : null,
                  subtitleMaxLines: null,
                  onTap: thread.encrypted ? () => _security(thread) : null,
                ),
              ],
            ),
            SettingsGroup(
              rows: [
                SettingsRow(
                  icon: Icons.logout,
                  title: 'Leave group',
                  destructive: true,
                  showChevron: false,
                  onTap: busy ? null : () => _leave(cubit),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _description(
    BuildContext context,
    GroupThreadCubit cubit,
    pb.Group group, {
    required bool enabled,
  }) => ListTile(
    key: GroupInfoScreen.descriptionKey,
    title: group.description.isEmpty
        ? Text(
            kGroupAddDescription,
            style: TextStyle(
              color: context.appColors.accentText,
              fontWeight: FontWeight.w600,
            ),
          )
        : SelectableText(group.description),
    trailing: group.description.isNotEmpty && groupCanEditInfo(group)
        ? const Icon(Icons.edit_outlined, size: 20)
        : null,
    onTap: enabled ? () => _describe(cubit, group) : null,
  );

  /// The plan the group is about, or the way to add it.
  Widget _plan(
    GroupThreadCubit cubit,
    pb.Group group, {
    required bool enabled,
  }) {
    final choose = widget.pickPlan != null && groupCanEditInfo(group);
    void change() => unawaited(_choosePlan(cubit, group));
    if (group.beaconId.isEmpty) {
      return !choose
          ? const SizedBox.shrink()
          : Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: AppPillButton(
                  label: kGroupChoosePlan,
                  icon: Icons.event_outlined,
                  variant: AppButtonVariant.text,
                  compact: true,
                  onPressed: enabled ? change : null,
                ),
              ),
            );
    }
    return PlanViewBuilder(
      beaconId: group.beaconId,
      // A plan this member may not see says nothing, and can still be changed
      // by who may edit the group.
      builder: (context, plan, {required loading}) =>
          plan == null && (loading || !choose)
          ? const SizedBox.shrink()
          : AppSurface(
              margin: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                0,
              ),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Row(
                children: [
                  Expanded(
                    child: plan == null
                        ? const Padding(
                            padding: EdgeInsets.all(AppSpacing.md),
                            child: Text(kGroupPlanUnseen),
                          )
                        : PlanLine(
                            view: plan,
                            onTap: () => openPlan(context, group.beaconId),
                          ),
                  ),
                  if (choose)
                    PopupMenuButton<String>(
                      key: GroupInfoScreen.planMenuKey,
                      tooltip: 'Plan options',
                      enabled: enabled,
                      icon: const Icon(Icons.more_horiz),
                      onSelected: (choice) => choice == 'change'
                          ? change()
                          : unawaited(cubit.updateSettings(beaconId: '')),
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'change',
                          child: Text('Choose another plan'),
                        ),
                        PopupMenuItem(
                          value: 'remove',
                          child: Text('Take the plan off'),
                        ),
                      ],
                    ),
                ],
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
                    icon: Icons.more_horiz,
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
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (showAdd)
            AppPillButton(
              label: 'Add people',
              icon: Icons.person_add_alt,
              variant: AppButtonVariant.text,
              compact: true,
              onPressed: onAdd,
            ),
        ],
      ),
    ),
  );
}

/// The Disappearing messages row of an encrypted group: the timer this
/// device holds, and the chooser.
class _TimerTile extends StatefulWidget {
  const _TimerTile({super.key, required this.cubit, required this.enabled});

  final GroupThreadCubit cubit;
  final bool enabled;

  @override
  State<_TimerTile> createState() => _TimerTileState();
}

class _TimerTileState extends State<_TimerTile> {
  int? _ttl;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final ttl = await widget.cubit.disappearingTimer();
    if (mounted) setState(() => _ttl = ttl);
  }

  Future<void> _choose() async {
    final current = _ttl ?? 0;
    final more =
        context.read<OnboardingBloc?>()?.state.enabledFeatures.contains(
          kFeatureTimerChoices,
        ) ??
        false;
    final chosen = await showAppSheet<int>(
      context: context,
      builder: (context) => MessageTimerSheet(
        current: current,
        note: kGroupTimerNote,
        more: more,
      ),
    );
    if (chosen == null || chosen == current || !mounted) return;
    if (await widget.cubit.setDisappearingTimer(chosen)) await _read();
  }

  @override
  Widget build(BuildContext context) {
    final ttl = _ttl;
    return SettingsRow(
      icon: Icons.timer_outlined,
      title: kMessageTimerTitle,
      subtitle: ttl == null ? '…' : messageTimerLabel(ttl),
      onTap: widget.enabled && ttl != null ? _choose : null,
    );
  }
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
              leading: Icon(
                trust == null || trust.trusted
                    ? Icons.verified_user_outlined
                    : Icons.gpp_maybe_outlined,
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
              const ListTile(
                leading: Icon(Icons.hourglass_empty),
                title: Text(kGroupWaitingForWelcome),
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
