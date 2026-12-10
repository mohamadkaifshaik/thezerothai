import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../groups_feature_flag.dart';
import 'group_copy.dart';
import 'group_cubits.dart';
import 'group_member_picker.dart';

/// `/messages/groups/<id>/info`: name, encryption, members and the admin
/// actions. Shares the thread's [GroupThreadCubit].
class GroupInfoScreen extends StatelessWidget {
  const GroupInfoScreen({
    super.key,
    required this.ownUserId,
    required this.onBack,
    required this.onLeft,
    required this.pickPeople,
  });

  final String ownUserId;
  final VoidCallback onBack;

  /// After a leave: back to the inbox.
  final VoidCallback onLeft;

  /// Opens the member picker; answers the picked user ids.
  final PickPeople pickPeople;

  Future<void> _rename(
    BuildContext context,
    GroupThreadCubit cubit,
    pb.Group group,
  ) async {
    final controller = TextEditingController(text: group.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename group'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: kMaxGroupNameLength,
          decoration: const InputDecoration(labelText: kGroupNameLabel),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name != null && name.isNotEmpty && name != group.name) {
      await cubit.rename(name);
    }
  }

  Future<void> _memberActions(
    BuildContext context,
    GroupThreadCubit cubit,
    pb.Group group,
    pb.GroupMember m,
  ) async {
    if (!group.callerIsAdmin ||
        m.user.userId == ownUserId ||
        m.user.userId.isEmpty) {
      return;
    }
    final choice = await showModalBottomSheet<String>(
      context: context,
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

  Future<void> _leave(BuildContext context, GroupThreadCubit cubit) async {
    final ok = await showDialog<bool>(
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
    if (ok == true && await cubit.leave(ownUserId)) onLeft();
  }

  Future<void> _add(
    BuildContext context,
    GroupThreadCubit cubit,
    pb.Group group,
  ) async {
    final present = {for (final m in group.members) m.user.userId};
    final room = kMaxGroupMembers - group.members.length;
    if (room <= 0) return;
    final picked = await pickPeople(context, exclude: present, max: room);
    if (picked != null && picked.isNotEmpty) await cubit.addMembers(picked);
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<GroupThreadCubit, GroupThreadState>(
      listenWhen: (a, b) => b.notice != null && a.notice != b.notice,
      listener: (context, state) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(state.notice!)));
        context.read<GroupThreadCubit>().clearNotice();
      },
      builder: (context, state) {
        final cubit = context.read<GroupThreadCubit>();
        final thread = state.thread;
        final theme = Theme.of(context);
        return Scaffold(
          appBar: AppBar(
            leading: BackButton(onPressed: onBack),
            title: const Text(kGroupInfoTitle),
          ),
          body: thread == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  children: [
                    ListTile(
                      title: Text(
                        thread.group.name,
                        style: theme.textTheme.titleLarge,
                      ),
                      subtitle: Text(
                        '${thread.group.memberCount} of $kMaxGroupMembers members',
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        tooltip: 'Rename group',
                        onPressed: state.sending
                            ? null
                            : () => _rename(context, cubit, thread.group),
                      ),
                    ),
                    ListTile(
                      leading: Icon(
                        thread.encrypted
                            ? Icons.lock_outline
                            : Icons.lock_open_outlined,
                      ),
                      title: Text(
                        thread.encrypted
                            ? kGroupEncryptedNote
                            : kGroupPlainNote,
                      ),
                    ),
                    if (thread.encrypted &&
                        thread.trust != null &&
                        thread.trust!.membersWithoutDevice.isNotEmpty)
                      ListTile(
                        leading: const Icon(Icons.info_outline),
                        title: Text(
                          '${thread.trust!.membersWithoutDevice.map((id) => groupNameOf(thread.group, id, ownUserId: ownUserId)).join(', ')} can\'t read new messages yet.',
                        ),
                      ),
                    const Divider(),
                    if (thread.group.callerIsAdmin &&
                        thread.group.members.length < kMaxGroupMembers)
                      ListTile(
                        leading: const Icon(Icons.person_add_alt),
                        title: const Text('Add people'),
                        onTap: state.sending
                            ? null
                            : () => _add(context, cubit, thread.group),
                      ),
                    for (final m in thread.group.members)
                      ListTile(
                        leading: CircleAvatar(
                          backgroundImage: m.user.avatarUrl.isEmpty
                              ? null
                              : NetworkImage(m.user.avatarUrl),
                          child: m.user.avatarUrl.isEmpty
                              ? Text(groupMemberName(m).characters.first)
                              : null,
                        ),
                        title: Text(
                          m.user.userId == ownUserId
                              ? 'You'
                              : groupMemberName(m),
                        ),
                        subtitle: m.user.handle.isEmpty
                            ? null
                            : Text('@${m.user.handle}'),
                        trailing: m.admin ? const Text('Admin') : null,
                        onTap: () =>
                            _memberActions(context, cubit, thread.group, m),
                      ),
                    const Divider(),
                    ListTile(
                      leading: Icon(
                        Icons.logout,
                        color: theme.colorScheme.error,
                      ),
                      title: Text(
                        'Leave group',
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                      onTap: state.sending
                          ? null
                          : () => _leave(context, cubit),
                    ),
                  ],
                ),
        );
      },
    );
  }
}
