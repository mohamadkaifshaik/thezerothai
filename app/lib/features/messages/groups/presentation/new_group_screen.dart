import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_facepile.dart';
import '../../../../shared/widgets/primitives/display/app_seats.dart';
import '../../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../beacons/presentation/widgets/cards/plan_line.dart';
import '../../domain/people_source.dart';
import '../domain/group_chats.dart';
import '../groups_feature_flag.dart';
import 'group_copy.dart';
import 'group_member_picker.dart';
import 'group_people_list.dart';
import 'group_picture.dart';

/// Asks which of the viewer's plans the group is about; null when closed.
typedef PickPlan = Future<beacons.BeaconView?> Function(BuildContext context);

/// The seats drawn while a group is small: a group of up to 32 is not a row
/// of 32 rings.
const _kSeats = 8;

/// Makes a group: its name, the people, who take their seats under it as they
/// are chosen, and the plan it is about when there is one.
class NewGroupScreen extends StatefulWidget {
  const NewGroupScreen({
    super.key,
    required this.chats,
    required this.people,
    required this.onCreated,
    required this.onCancel,
    this.own,
    this.pickPlan,
  });

  final GroupChats chats;
  final PeopleSource people;

  /// The viewer, who has the first seat.
  final common.AuthorSnapshot? own;

  /// Null: no plan can be chosen (plans are off).
  final PickPlan? pickPlan;
  final void Function(pb.Group group) onCreated;
  final VoidCallback onCancel;

  @override
  State<NewGroupScreen> createState() => _NewGroupScreenState();
}

class _NewGroupScreenState extends State<NewGroupScreen> {
  final _name = TextEditingController();
  final Map<String, graph.UserListItem> _picked = {};
  beacons.BeaconView? _plan;
  bool _creating = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _ready =>
      _name.text.trim().isNotEmpty &&
      _picked.isNotEmpty &&
      !_creating &&
      !widget.chats.createBlocked;

  Future<void> _choosePlan() async {
    final plan = await widget.pickPlan!(context);
    if (plan != null && mounted) setState(() => _plan = plan);
  }

  Future<void> _create() async {
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      final group = await widget.chats.create(
        name: _name.text.trim(),
        memberIds: _picked.keys.toList(),
        beaconId: _plan?.beacon.beaconId ?? '',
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
    final limit = groupMembersLimit(context);
    return Scaffold(
      appBar: AppPageBar.close(
        title: kNewGroupTitle,
        busy: _creating,
        onBack: widget.onCancel,
        actions: [
          AppPillButton(
            label: 'Create',
            busy: _creating,
            compact: true,
            onPressed: _ready ? _create : null,
          ),
        ],
      ),
      body: AbsorbPointer(
        absorbing: _creating,
        child: GroupPeopleList(
          source: widget.people,
          picked: _picked,
          max: limit - 1,
          onToggle: (p) => setState(() => togglePick(_picked, p)),
          header: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: _group(context, limit),
            ),
            if (_plan case final plan?)
              Row(
                children: [
                  Expanded(
                    child: PlanLine(view: plan, onTap: _choosePlan),
                  ),
                  AppIconButton(
                    icon: Icons.close,
                    tooltip: 'Take the plan off',
                    onPressed: () => setState(() => _plan = null),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
              )
            else if (widget.pickPlan != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: AppPillButton(
                    label: kGroupChoosePlan,
                    icon: Icons.event_outlined,
                    variant: AppButtonVariant.text,
                    compact: true,
                    onPressed: _choosePlan,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The group as it forms: its picture and name, the seats, what is true of
  /// its messages.
  Widget _group(BuildContext context, int limit) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final people = _picked.values.toList();
    final taken = people.length + 1;
    final chats = widget.chats;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            GroupPicture(
              group: pb.Group(
                name: _name.text.trim(),
                faces: [for (final p in people) p.user],
              ),
              ownUserId: '',
              size: 60,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: TextField(
                controller: _name,
                autofocus: true,
                maxLength: kMaxGroupNameLength,
                textCapitalization: TextCapitalization.sentences,
                style: theme.textTheme.titleLarge,
                decoration: InputDecoration(
                  labelText: kGroupNameLabel,
                  border: const UnderlineInputBorder(),
                  enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: colors.outline),
                  ),
                  focusedBorder: UnderlineInputBorder(
                    borderSide: BorderSide(
                      color: context.appColors.accentText,
                      width: 2,
                    ),
                  ),
                  filled: false,
                  counterText: '',
                  contentPadding: const EdgeInsets.symmetric(vertical: 4),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        // The words under them say how many.
        ExcludeSemantics(
          child: AppSeats(
            total: taken < _kSeats ? _kSeats : limit,
            taken: taken,
            size: 32,
            faces: [
              AppFacepileItem(
                url: widget.own?.avatarUrl ?? '',
                name: widget.own?.displayName ?? '',
              ),
              for (final p in people)
                AppFacepileItem(url: p.user.avatarUrl, name: pickName(p)),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Semantics(
          liveRegion: true,
          child: Text('$taken of up to $limit people', style: muted),
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              chats.createsEncrypted
                  ? Icons.lock_outline
                  : Icons.lock_open_outlined,
              size: AppIconSize.sm,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                chats.createsEncrypted
                    ? kGroupCreateEncrypted
                    : chats.createBlocked
                    ? kGroupCreateNeedsEncryption
                    : kGroupPlainNote,
                style: muted,
              ),
            ),
          ],
        ),
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.xs),
      ],
    );
  }
}
