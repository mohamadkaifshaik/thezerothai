import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../domain/message_controls.dart'
    show kFeatureTimerChoices, kMessageTimerTitle, messageTimerLabel;
import '../../domain/messaging_feature_flag.dart' show kFeatureInboxOrganize;
import '../../presentation/widgets/chat_row_actions.dart';
import '../../presentation/widgets/message_timer_sheet.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../domain/group_chats.dart';
import '../groups_feature_flag.dart';
import '../../presentation/widgets/message_search_panel.dart';
import 'group_copy.dart';
import 'group_cubits.dart';
import 'group_member_picker.dart';
import 'group_sender_colors.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';

/// The member list gets a search field past this many members.
const kGroupMemberSearchFrom = 8;

/// `/messages/groups/<id>/info`: the group's name and description, the
/// caller's mute, the admin-only settings, the encryption view, members and
/// the admin actions. Shares the thread's [GroupThreadCubit].
class GroupInfoScreen extends StatefulWidget {
  const GroupInfoScreen({
    super.key,
    required this.ownUserId,
    required this.onBack,
    required this.onLeft,
    required this.pickPeople,
    this.onFound,
  });

  final String ownUserId;
  final VoidCallback onBack;

  /// After a leave: back to the inbox.
  final VoidCallback onLeft;

  /// Opens the member picker; answers the picked user ids.
  final PickPeople pickPeople;

  /// Goes to a message the search of this group found. Null: no search.
  final ValueChanged<String>? onFound;

  /// Keys for tests.
  static const muteKey = ValueKey('group-info-mute');
  static const adminsOnlyKey = ValueKey('group-info-admins-only');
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
    final found = await showChatSearch<String>(
      context,
      (context) => MessageSearchPanel(
        groupId: groupId,
        onClose: () => Navigator.of(context).pop(),
        onOpenHit: (_) {}, // no one-to-one chat is searched
        onOpenGroup: (_, messageId) => Navigator.of(context).pop(messageId),
      ),
    );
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

  Future<String?> _editText(
    BuildContext context, {
    required String title,
    required String initial,
    required String label,
    required int maxLength,
    bool multiline = false,
    String? helper,
  }) => showAppMaterialDialog<String>(
    context: context,
    maxWidth: AppSize.dialogMax,
    builder: (context) => _TextEditDialog(
      title: title,
      initial: initial,
      label: label,
      maxLength: maxLength,
      multiline: multiline,
      helper: helper,
    ),
  );

  Future<void> _rename(GroupThreadCubit cubit, pb.Group group) async {
    final name = await _editText(
      context,
      title: 'Rename group',
      initial: group.name,
      label: kGroupNameLabel,
      maxLength: kMaxGroupNameLength,
    );
    if (name != null && name.isNotEmpty && name != group.name) {
      await cubit.rename(name);
    }
  }

  Future<void> _describe(GroupThreadCubit cubit, pb.Group group) async {
    final text = await _editText(
      context,
      title: 'Group description',
      initial: group.description,
      label: kGroupDescriptionLabel,
      maxLength: kGroupMaxDescriptionLength,
      multiline: true,
      helper: kGroupDescriptionServerNote,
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
    final ok = await showAppMaterialDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave group?'),
        content: const Text(
          'You will stop getting its messages. Messages you already have stay on this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (ok == true && await cubit.leave(widget.ownUserId)) widget.onLeft();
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
          appBar: AppBar(
            leading: BackButton(onPressed: widget.onBack),
            title: const Text(kGroupInfoTitle),
          ),
          body: thread == null
              ? const Center(child: CircularProgressIndicator())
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
    return Center(
      child: ConstrainedBox(
        // Tablet and desktop: a readable column, as the thread's side box.
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          children: [
            const SizedBox(height: 20),
            Center(
              child: CircleAvatar(
                radius: 40,
                backgroundColor: theme.colorScheme.primaryContainer,
                foregroundColor: theme.colorScheme.onPrimaryContainer,
                child: const Icon(Icons.group_outlined, size: 40),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (canEdit) const SizedBox(width: 48),
                  Flexible(
                    child: Text(
                      group.name,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  if (canEdit)
                    IconButton(
                      icon: const Icon(Icons.edit_outlined),
                      tooltip: 'Rename group',
                      onPressed: busy ? null : () => _rename(cubit, group),
                    ),
                ],
              ),
            ),
            Text(
              groupMembersLine(group.memberCount),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            if (group.description.isNotEmpty || canEdit)
              ListTile(
                key: GroupInfoScreen.descriptionKey,
                title: group.description.isEmpty
                    ? Text(
                        kGroupAddDescription,
                        style: TextStyle(color: theme.colorScheme.primary),
                      )
                    : SelectableText(group.description),
                trailing: canEdit && group.description.isNotEmpty
                    ? const Icon(Icons.edit_outlined, size: 20)
                    : null,
                onTap: canEdit && !busy ? () => _describe(cubit, group) : null,
              ),
            const Divider(),
            if (widget.onFound != null && thread.encrypted && thread.joined)
              ListTile(
                key: GroupInfoScreen.searchMessagesKey,
                leading: const Icon(Icons.search),
                title: const Text(kMessageSearchHint),
                onTap: () => unawaited(_searchMessages(group.id)),
              ),
            SwitchListTile(
              key: GroupInfoScreen.muteKey,
              secondary: Icon(
                group.callerMuted
                    ? Icons.notifications_off_outlined
                    : Icons.notifications_none_outlined,
              ),
              title: const Text(kGroupMuteTitle),
              subtitle: Text(
                chatMutedUntilText(context, group.settings) ??
                    kGroupMuteSubtitle,
              ),
              value: group.callerMuted,
              onChanged: busy ? null : (on) => unawaited(_mute(cubit, on)),
            ),
            if (group.callerIsAdmin)
              SwitchListTile(
                key: GroupInfoScreen.adminsOnlyKey,
                secondary: const Icon(Icons.admin_panel_settings_outlined),
                title: const Text(kGroupInfoAdminsOnlyTitle),
                subtitle: const Text(kGroupInfoAdminsOnlySubtitle),
                value: group.infoAdminsOnly,
                onChanged: busy
                    ? null
                    : (v) => cubit.updateSettings(infoAdminsOnly: v),
              ),
            if (thread.encrypted && thread.joined)
              _TimerTile(
                key: GroupInfoScreen.timerKey,
                cubit: cubit,
                enabled: !busy,
              ),
            ListTile(
              key: GroupInfoScreen.securityKey,
              leading: Icon(
                thread.encrypted
                    ? Icons.lock_outline
                    : Icons.lock_open_outlined,
              ),
              title: Text(
                thread.encrypted ? kGroupEncryptedNote : kGroupPlainNote,
              ),
              trailing: thread.encrypted
                  ? const Icon(Icons.chevron_right)
                  : null,
              onTap: thread.encrypted ? () => _security(thread) : null,
            ),
            if (thread.encrypted &&
                thread.trust != null &&
                thread.trust!.membersWithoutDevice.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(
                  '${thread.trust!.membersWithoutDevice.map((id) => groupNameOf(group, id, ownUserId: widget.ownUserId)).join(', ')} can\'t read new messages yet.',
                ),
              ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                group.members.length <= groupMembersLimit(context)
                    ? '${group.members.length} of '
                          '${groupMembersLimit(context)} members'
                    : '${group.members.length} members',
                style: theme.textTheme.titleSmall,
              ),
            ),
            if (group.members.length > kGroupMemberSearchFrom)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: TextField(
                  key: GroupInfoScreen.searchKey,
                  controller: _search,
                  onChanged: (v) => setState(() => _query = v.trim()),
                  decoration: InputDecoration(
                    hintText: kGroupSearchMembers,
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.card),
                    ),
                  ),
                ),
              ),
            if (group.callerIsAdmin &&
                group.members.length < groupMembersLimit(context) &&
                _query.isEmpty)
              ListTile(
                leading: const Icon(Icons.person_add_alt),
                title: const Text('Add people'),
                onTap: busy ? null : () => _add(cubit, group),
              ),
            if (members.isEmpty)
              const ListTile(title: Text(kGroupNoMemberMatch)),
            for (final m in members)
              ListTile(
                leading: AppAvatar(
                  url: m.user.avatarUrl,
                  name: groupMemberName(m),
                  radius: 20,
                  fallbackTint: groupSenderColor(context, m.user.userId),
                ),
                title: Text(
                  m.user.userId == widget.ownUserId
                      ? 'You'
                      : groupMemberName(m),
                ),
                subtitle: m.user.handle.isEmpty
                    ? null
                    : Text('@${m.user.handle}'),
                trailing: m.admin ? const _AdminPill() : null,
                onTap: () => _memberActions(cubit, group, m),
              ),
            const Divider(),
            ListTile(
              leading: Icon(Icons.logout, color: theme.colorScheme.error),
              title: Text(
                'Leave group',
                style: TextStyle(color: theme.colorScheme.error),
              ),
              onTap: busy ? null : () => _leave(cubit),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

/// A one-field edit dialog that owns its controller, so the field is never
/// disposed while the dialog animates out.
class _TextEditDialog extends StatefulWidget {
  const _TextEditDialog({
    required this.title,
    required this.initial,
    required this.label,
    required this.maxLength,
    required this.multiline,
    this.helper,
  });

  final String title;
  final String initial;
  final String label;
  final int maxLength;
  final bool multiline;
  final String? helper;

  @override
  State<_TextEditDialog> createState() => _TextEditDialogState();
}

class _TextEditDialogState extends State<_TextEditDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: widget.maxLength,
        minLines: widget.multiline ? 3 : 1,
        maxLines: widget.multiline ? 6 : 1,
        keyboardType: widget.multiline ? TextInputType.multiline : null,
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: widget.helper,
          helperMaxLines: 3,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('Save'),
        ),
      ],
    );
  }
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
    return ListTile(
      leading: const Icon(Icons.timer_outlined),
      title: const Text(kMessageTimerTitle),
      subtitle: Text(ttl == null ? '…' : messageTimerLabel(ttl)),
      trailing: const Icon(Icons.chevron_right),
      onTap: widget.enabled && ttl != null ? _choose : null,
    );
  }
}

class _AdminPill extends StatelessWidget {
  const _AdminPill();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Text(
        'Admin',
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: scheme.onPrimaryContainer),
      ),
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
