import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/display/app_scene.dart';
import '../../domain/list_look.dart';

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
/// room; [menu] keeps its place at the end of the row ("List options"). With [checked] and
/// [checkTrailing] the row is a checkbox (the Add-to-Lists sheet).
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.list,
    required this.among,
    this.followers = false,
    this.describe = true,
    this.onTap,
    this.action,
    this.menu,
    this.checked,
    this.checkTrailing,
    this.enabled = true,
  });

  final pb.ListInfo list;
  final ListRowAmong among;

  /// Names the followers; only with the `list_follows` flag.
  final bool followers;

  /// Says what the list is about; a side box has room for its people only.
  final bool describe;
  final VoidCallback? onTap;
  final Widget? action;
  final Widget? menu;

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
    final about = describe ? list.description.trim() : '';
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
      child: AppInkWell(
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
                  child: AppScene(listScene(list)),
                ),
              ),
              const SizedBox(width: AppListsLayout.rowGap),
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
                                  start: 6,
                                ),
                                child: DzIcon(
                                  DzIcons.lock,
                                  size: 14,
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.dzBody(theme)
                            .copyWith(color: context.appColors.text2),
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
              start:
                  AppSpacing.md +
                  AppListsLayout.tileSize +
                  AppListsLayout.rowGap,
              bottom: AppSpacing.sm,
            ),
            child: action,
          ),
        ],
      );
    }
    final menu = this.menu;
    if (action == null && menu == null) return row;
    return Row(
      children: [
        Expanded(child: row),
        if (action != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: AppSpacing.md),
            child: action,
          )
        else if (menu != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: AppSpacing.md),
            child: menu,
          ),
      ],
    );
  }
}
