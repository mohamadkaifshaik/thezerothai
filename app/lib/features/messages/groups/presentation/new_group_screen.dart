import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../domain/group_chats.dart';
import '../groups_feature_flag.dart';
import 'group_copy.dart';
import 'group_member_picker.dart';

/// `/messages/groups/new`: name the group, pick people, create. The group is
/// end-to-end encrypted whenever this device can encrypt.
class NewGroupScreen extends StatefulWidget {
  const NewGroupScreen({
    super.key,
    required this.chats,
    required this.pickPeople,
    required this.onCreated,
    required this.onCancel,
  });

  final GroupChats chats;
  final PickPeople pickPeople;
  final void Function(pb.Group group) onCreated;
  final VoidCallback onCancel;

  @override
  State<NewGroupScreen> createState() => _NewGroupScreenState();
}

class _NewGroupScreenState extends State<NewGroupScreen> {
  final _name = TextEditingController();
  List<String> _members = const [];
  bool _creating = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _ready =>
      _name.text.trim().isNotEmpty &&
      _members.isNotEmpty &&
      !_creating &&
      !widget.chats.createBlocked;

  Future<void> _pick() async {
    final picked = await widget.pickPeople(
      context,
      exclude: _members.toSet(),
      max: groupMembersLimit(context) - 1 - _members.length,
    );
    if (picked != null && mounted) {
      setState(() => _members = [..._members, ...picked]);
    }
  }

  Future<void> _create() async {
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      final group = await widget.chats.create(
        name: _name.text.trim(),
        memberIds: _members,
      );
      if (mounted) widget.onCreated(group);
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _creating = false;
          _error = groupErrorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: CloseButton(onPressed: _creating ? null : widget.onCancel),
        title: const Text(kNewGroupTitle),
        actions: [
          TextButton(
            onPressed: _ready ? _create : null,
            child: _creating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Create'),
          ),
        ],
      ),
      body: // A readable column on tablet and desktop (the form does not stretch
      // across a wide window).
      Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSize.readableMax),
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.md),
            children: [
              TextField(
                controller: _name,
                autofocus: true,
                maxLength: kMaxGroupNameLength,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: kGroupNameLabel),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpacing.sm),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  widget.chats.createsEncrypted
                      ? Icons.lock_outline
                      : Icons.lock_open_outlined,
                ),
                title: Text(
                  widget.chats.createsEncrypted
                      ? 'End-to-end encrypted. Everyone you add needs the app with encryption turned on.'
                      : widget.chats.createBlocked
                      ? kGroupCreateNeedsEncryption
                      : kGroupPlainNote,
                  style: theme.textTheme.bodySmall,
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.person_add_alt),
                title: Text(
                  _members.isEmpty
                      ? 'Add people'
                      : '${_members.length} people added',
                ),
                subtitle: Text(
                  'Up to ${groupMembersLimit(context) - 1} people besides you',
                ),
                onTap: _creating ? null : _pick,
                trailing: _members.isEmpty
                    ? null
                    : TextButton(
                        onPressed: _creating
                            ? null
                            : () => setState(() => _members = const []),
                        child: const Text('Clear'),
                      ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
