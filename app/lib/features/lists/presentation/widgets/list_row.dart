import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/display/app_scene.dart';

/// "1 member" / "N members" (plain digits, no compact form: a list holds at
/// most 150).
String listMemberCountLabel(int count) =>
    count == 1 ? '1 member' : '$count members';

/// Whose lists stand around a [ListRow]: what its last line leaves unsaid.
enum ListRowAmong {
  /// Your own: "12 people, public".
  yours,

  /// One person's: "18 people, 240 followers".
  theirs,

  /// Everyone's: "By Ananya Rao, 1.1K followers".
  everyones,
}

/// The last line of a [ListRow]. Followers are named only with [followers]
/// (the `list_follows` flag); a private List says so with its lock.
String listRowLine(
  pb.ListInfo list,
  ListRowAmong among, {
  bool followers = false,
}) {
  final people = list.memberCount == 1
      ? '1 person'
      : '${list.memberCount} people';
  final count = list.followerCount;
  final following = count == 1
      ? '1 follower'
      : '${formatCompactCount(count)} followers';
  final name = list.owner.displayName.trim();
  final owner = name.isNotEmpty
      ? 'By $name'
      : list.owner.handle.isEmpty
      ? null
      : 'By @${list.owner.handle}';
  return switch (among) {
    ListRowAmong.yours => [people, if (!list.isPrivate) 'public'],
    ListRowAmong.theirs => [people, if (followers) following],
    ListRowAmong.everyones => [?owner, followers ? following : people],
  }.join(', ');
}

/// One List as a row, the same on every page: a drawing that belongs to the
/// List, its name (with a lock when private), what it is about and one line on
/// who is in it. The whole row is the tap target.
///
/// [action] stands beside it (Follow), or under it once large text leaves no
/// room. [onEdit] is the owner's Edit button. With [checked] and
/// [checkTrailing] the row is a checkbox (the Add-to-Lists sheet).
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.list,
    required this.among,
    this.followers = false,
    this.onTap,
    this.action,
    this.onEdit,
    this.checked,
    this.checkTrailing,
    this.enabled = true,
  });

  final pb.ListInfo list;
  final ListRowAmong among;

  /// Names the followers; only with the `list_follows` flag.
  final bool followers;
  final VoidCallback? onTap;
  final Widget? action;
  final VoidCallback? onEdit;

  /// Non-null makes the row a checkbox (spoken as checked or not) instead of a
  /// button; [checkTrailing] is the box (or a spinner) at the end of the row.
  final bool? checked;
  final Widget? checkTrailing;

  /// False while the row's action is in flight (spoken as disabled).
  final bool enabled;

  /// The text size from which [action] moves under the text.
  static const double _stackFrom = 1.3;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final about = list.description.trim();
    final line = listRowLine(list, among, followers: followers);
    final stacked = MediaQuery.textScalerOf(context).scale(1) > _stackFrom;
    final row = Semantics(
      button: checked == null && onTap != null,
      checked: checked,
      enabled: enabled,
      label: [
        list.name,
        if (list.isPrivate) 'private',
        if (about.isNotEmpty) about,
        line,
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppListsLayout.rowPaddingV,
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppListsLayout.tileRadius),
                child: SizedBox.square(
                  dimension: AppListsLayout.tileSize,
                  child: AppScene(sceneOf(list.listId)),
                ),
              ),
              const SizedBox(width: AppSpacing.smd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: list.name,
                        children: [
                          if (list.isPrivate)
                            WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  start: AppSpacing.xs,
                                ),
                                child: Icon(
                                  Icons.lock_outline,
                                  size: AppIconSize.sm,
                                  color: muted,
                                ),
                              ),
                            ),
                        ],
                      ),
                      style: AppTextStyles.dzRowTitle(theme),
                    ),
                    if (about.isNotEmpty)
                      Text(
                        about,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                    Text(
                      line,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
              if (checkTrailing case final box?) ...[
                const SizedBox(width: AppSpacing.sm),
                box,
              ],
            ],
          ),
        ),
      ),
    );
    final action = this.action;
    if (action != null && stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          row,
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: AppSpacing.md + AppListsLayout.tileSize + AppSpacing.smd,
              bottom: AppSpacing.sm,
            ),
            child: action,
          ),
        ],
      );
    }
    if (action == null && onEdit == null) return row;
    return Row(
      children: [
        Expanded(child: row),
        if (action != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: AppSpacing.md),
            child: action,
          )
        else
          AppIconButton(
            icon: Icons.edit_outlined,
            tooltip: 'Edit ${list.name}',
            onPressed: onEdit,
          ),
      ],
    );
  }
}
