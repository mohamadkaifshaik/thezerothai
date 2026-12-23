import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// A small outlined chip (dz.css `.chip`): 1.5 dp `selectedIndicator` outline,
/// 12 sp w700 label, an optional 6 dp dot. The visual is at least 26 dp tall
/// and grows with the text scale, never a fixed box.
///
/// A chip that only labels (a post meta tag) has no hit area; give it
/// [onPressed] and it becomes a button with a 48 dp target around the visual.
/// Set [onDark] on a navy or photo surface (teal electric in both themes).
class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.label,
    this.showDot = false,
    this.onDark = false,
    this.danger = false,
    this.onPressed,
    this.semanticsLabel,
  });

  final String label;

  /// A leading 6 dp status dot.
  final bool showDot;

  /// Use the teal-electric colours (a navy surface in a light theme).
  final bool onDark;

  /// The error colour (danger text on dark, the theme's error on light).
  final bool danger;
  final VoidCallback? onPressed;

  /// Spoken label when it differs from [label].
  final String? semanticsLabel;

  /// Minimum visual height (dp).
  static const double minHeight = 26;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = danger
        ? (onDark ? AppPalette.dangerOnDark : theme.colorScheme.error)
        : onDark
        ? AppPalette.tealElectric
        : context.appColors.selectedIndicator;
    final visual = Container(
      constraints: const BoxConstraints(minHeight: minHeight),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: color, width: AppSize.componentBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            DecoratedBox(
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: const SizedBox.square(dimension: 6),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: AppTypeTokens.weightUi,
              ),
            ),
          ),
        ],
      ),
    );
    final pressed = onPressed;
    if (pressed == null) {
      return Semantics(
        container: true,
        label: semanticsLabel ?? label,
        child: ExcludeSemantics(child: visual),
      );
    }
    return Semantics(
      container: true,
      button: true,
      onTap: pressed,
      label: semanticsLabel ?? label,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: pressed,
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.minTapTarget,
              minWidth: AppSpacing.minTapTarget,
            ),
            child: Center(widthFactor: 1, child: visual),
          ),
        ),
      ),
    );
  }
}

/// The one filter pill of the app (Plans, Rankings, Messages, Search,
/// Settings), sized only by [AppPillTokens]: a 36 dp stadium (it grows with
/// the text scale) inside a 48 dp hit area, 16 dp side padding, an Inter
/// 15/600 label ([AppTextStyles.dzChip]) in both states so the pill never
/// changes width, and a 1.5 dp outline (#9AA3B2 on light, 3:1). The selected
/// pill is text-only: navy fill and white label (pearl and navy on dark),
/// announced as a selected button.
class AppFilterPill extends StatelessWidget {
  const AppFilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
    this.maxLines = 1,
    this.semanticsLabel,
    this.icon,
    this.opens = false,
  });

  final String label;
  final bool selected;

  /// Before the label (the place of the Plans list); null: text only.
  final IconData? icon;

  /// The pill opens a choice: a chevron after the label says so.
  final bool opens;

  /// Spoken label when it differs from [label] (default: [label]).
  final String? semanticsLabel;

  /// Lines of the label before it ellipsizes; null wraps it whole (a
  /// Settings choice at large text, R4). One by default (the filter rows).
  final int? maxLines;

  /// Null disables the pill.
  final VoidCallback? onPressed;

  /// Minimum visual height (dp); it grows with the text scale.
  static const double minHeight = AppPillTokens.height;

  /// The unselected fill for [theme].
  static Color unselectedFill(ThemeData theme) =>
      theme.brightness == Brightness.dark
      ? theme.colorScheme.surfaceContainer
      : AppPalette.white;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final enabled = onPressed != null;
    final fill = selected ? colors.strongPillFill : unselectedFill(theme);
    final labelColor = selected
        ? colors.strongPillLabel
        : theme.colorScheme.onSurface;
    final border = selected
        ? colors.strongPillFill
        : theme.brightness == Brightness.light
        ? AppPalette.mutedOnDark
        : colors.uiBorder;
    final visual = Container(
      constraints: const BoxConstraints(minHeight: AppPillTokens.height),
      padding: const EdgeInsets.symmetric(horizontal: AppPillTokens.paddingH),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: border, width: AppPillTokens.border),
      ),
      // The row takes the 36 dp minimum height and centres the label in it.
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon case final icon?) ...[
            Icon(icon, size: AppIconSize.sm, color: labelColor),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: maxLines,
              overflow: maxLines == null ? null : TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTextStyles.dzChip(theme).copyWith(color: labelColor),
            ),
          ),
          if (opens) ...[
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down,
              size: AppIconSize.sm,
              color: labelColor,
            ),
          ],
        ],
      ),
    );
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      enabled: enabled,
      onTap: onPressed,
      label: semanticsLabel ?? label,
      child: ExcludeSemantics(
        child: Opacity(
          opacity: enabled ? 1 : 0.5,
          child: InkWell(
            onTap: onPressed,
            customBorder: const StadiumBorder(),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.minTapTarget,
                minWidth: AppSpacing.minTapTarget,
              ),
              child: Center(widthFactor: 1, child: visual),
            ),
          ),
        ),
      ),
    );
  }
}

/// One row of [AppFilterPill]s (Plans, Rankings, Messages): the pills
/// [AppPillTokens.gap] apart, the row padded by the content gutter. It
/// scrolls sideways when it does not fit (a phone, large text) and never
/// wraps, so a label is never cut; the selected pill is brought into view. It
/// is a named group and mirrors in RTL.
class AppFilterPillRow extends StatefulWidget {
  const AppFilterPillRow({
    super.key,
    required this.label,
    required this.pills,
    this.groupKey,
  });

  /// The spoken name of the group.
  final String label;
  final List<Widget> pills;
  final Key? groupKey;

  @override
  State<AppFilterPillRow> createState() => _AppFilterPillRowState();
}

class _AppFilterPillRowState extends State<AppFilterPillRow> {
  /// Around the selected pill.
  final GlobalKey _shown = GlobalKey();
  late int _selected = _find();

  int _find() =>
      widget.pills.indexWhere((pill) => pill is AppFilterPill && pill.selected);

  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void didUpdateWidget(AppFilterPillRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final selected = _find();
    if (selected == _selected) return;
    _selected = selected;
    _show();
  }

  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final pill = _shown.currentContext;
    if (!mounted || pill == null) return;
    // The row alone, never a page around it; and as little as it takes: a
    // pill in view stays where it is.
    final row = Scrollable.of(pill).position;
    final box = pill.findRenderObject()!;
    for (final edge in const [
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      row.ensureVisible(box, alignmentPolicy: edge).ignore();
    }
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: widget.groupKey,
      container: true,
      explicitChildNodes: true,
      label: widget.label,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: AppPillTokens.rowPaddingH,
          vertical: AppPillTokens.rowPaddingV,
        ),
        child: Row(
          children: [
            for (final (i, pill) in widget.pills.indexed) ...[
              if (i > 0) const SizedBox(width: AppPillTokens.gap),
              if (i == _selected)
                KeyedSubtree(key: _shown, child: pill)
              else
                pill,
            ],
          ],
        ),
      ),
    );
  }
}
