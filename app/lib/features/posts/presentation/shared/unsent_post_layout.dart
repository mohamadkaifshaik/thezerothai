import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';

// The parts of the Unsent posts page: one row for a draft, a post that could
// not be sent and a scheduled post, so the two lists read the same.

/// "Drafts are kept for 30 days": a muted line at the end of a list.
class UnsentNote extends StatelessWidget {
  const UnsentNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.md),
    child: Text(text, style: AppTextStyles.dzSubtitle(Theme.of(context))),
  );
}

/// The day (or "Not sent") above its scheduled posts.
class UnsentHeading extends StatelessWidget {
  const UnsentHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, 14, AppSpacing.md, 2),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: AppTextStyles.dzSubtitle(theme)
              .copyWith(fontWeight: AppTypeTokens.weightUi),
        ),
      ),
    );
  }
}

/// One unsent post: up to two lines of its words, a line that says when (or,
/// in red, why not), a picture, and what can be done with it.
///
/// The words and the line are one node for a screen reader ([onTap] acts on
/// it); [action] (a pill) and [menu] are apart, and with large text the pill
/// goes under the words instead of squeezing them. With [selected] set the
/// whole row is a checkbox and both are left out.
class UnsentRow extends StatelessWidget {
  const UnsentRow({
    super.key,
    required this.text,
    required this.icon,
    required this.when,
    this.spokenWhen,
    this.failed = false,
    this.thumbnail,
    this.action,
    this.menu,
    this.selected,
    this.onTap,
  });

  final String text;
  final DzIconData icon;

  /// "Edited 5 min ago", "9:00 AM", or why it was not sent ([failed]).
  final String when;

  /// [when] in full words for a screen reader.
  final String? spokenWhen;
  final bool failed;
  final Widget? thumbnail;
  final Widget? action;
  final Widget? menu;
  final bool? selected;
  final VoidCallback? onTap;

  static const double _thumb = 56;

  /// The [thumbnail]'s width in device pixels, to decode it no larger.
  static int pictureWidth(BuildContext context) =>
      (_thumb * MediaQuery.devicePixelRatioOf(context)).round();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final checked = selected;
    final tone = failed
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;
    final meta = AppTextStyles.dzMeta(theme).copyWith(color: tone);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (text.isNotEmpty) ...[
          Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.dzBody(theme)
                .copyWith(fontSize: AppFontSize.row, height: 23 / 16),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 2, end: 6),
              child: DzIcon(
                icon,
                size: MediaQuery.textScalerOf(context).scale(15),
                color: tone,
              ),
            ),
            Expanded(child: Text(when, style: meta)),
          ],
        ),
      ],
    );
    final row = Row(
      children: [
        if (checked != null) ...[
          _Check(checked: checked),
          const SizedBox(width: AppSpacing.smd),
        ],
        Expanded(child: words),
        if (thumbnail case final picture?) ...[
          const SizedBox(width: AppSpacing.smd),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.thumb),
            child: SizedBox.square(dimension: _thumb, child: picture),
          ),
        ],
      ],
    );
    final pill = checked == null ? action : null;
    final dots = checked == null ? menu : null;
    final largeText = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    final label = [
      text,
      spokenWhen ?? when,
    ].where((t) => t.isNotEmpty).join('. ');
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.appColors.rule)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  container: true,
                  button: checked == null && onTap != null,
                  checked: checked,
                  label: label,
                  onTap: onTap,
                  excludeSemantics: true,
                  child: AppInkWell(
                    onTap: onTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: 14,
                      ),
                      child: row,
                    ),
                  ),
                ),
                if (pill != null && largeText)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppSpacing.md,
                      bottom: AppSpacing.sm,
                    ),
                    child: pill,
                  ),
              ],
            ),
          ),
          if (pill != null && !largeText)
            Padding(
              padding: EdgeInsetsDirectional.only(
                end: dots == null ? AppSpacing.md : 0,
              ),
              child: pill,
            ),
          if (dots != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
              child: dots,
            ),
        ],
      ),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({required this.checked});

  final bool checked;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: checked ? colors.accentText : null,
        borderRadius: BorderRadius.circular(AppRadius.tag),
        border: Border.all(
          width: 2,
          color: checked ? colors.accentText : colors.controlBorder,
        ),
      ),
      child: checked
          ? DzIcon(
              DzIcons.check,
              size: 18,
              color: Theme.of(context).colorScheme.surface,
            )
          : null,
    );
  }
}

/// The three dots of an [UnsentRow] and what they offer. No modal barrier:
/// the list still scrolls while it is open, and scrolling closes it.
class UnsentMenu extends StatelessWidget {
  const UnsentMenu({super.key, required this.items});

  final List<(String, VoidCallback)> items;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: [
      for (final (label, onPressed) in items)
        MenuItemButton(onPressed: onPressed, child: Text(label)),
    ],
    builder: (context, controller, _) => AppIconButton(
      icon: DzIcons.more,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      tooltip: 'More options',
      onPressed: () =>
          controller.isOpen ? controller.close() : controller.open(),
    ),
  );
}

class UnsentSelectionBar extends StatelessWidget {
  const UnsentSelectionBar({
    super.key,
    required this.allSelected,
    required this.count,
    required this.onSelectAll,
    required this.onDelete,
  });

  final bool allSelected;
  final int count;
  final VoidCallback? onSelectAll;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Divider(height: 1, thickness: 1, color: context.appColors.rule),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.smd,
            AppSpacing.md,
            18,
          ),
          child: Row(
            children: [
              Expanded(
                child: AppPillButton(
                  label: allSelected ? 'Deselect all' : 'Select all',
                  variant: AppButtonVariant.outline,
                  stretch: true,
                  onPressed: onSelectAll,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppPillButton(
                  label: count == 0 ? 'Delete' : 'Delete ($count)',
                  variant: AppButtonVariant.danger,
                  stretch: true,
                  onPressed: count == 0 ? null : onDelete,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
