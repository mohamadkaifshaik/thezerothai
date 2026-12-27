import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../buttons/app_ink_well.dart';
import '../display/app_status_pill.dart';
import '../feedback/app_skeleton.dart';
import '../feedback/app_spinner.dart';

/// One Settings section: a [title] over a card whose [rows] are parted by
/// hairlines. The same on every page and at every size; the page needs no side
/// padding of its own. With no [title] the card stands alone. [icons] is false
/// for rows that have none.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({
    super.key,
    this.title,
    required this.rows,
    this.icons = true,
  }) : assert(rows.length > 0, 'an empty group must not be built');

  final String? title;
  final List<Widget> rows;
  final bool icons;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title case final title?) SettingsGroupTitle(title),
        SettingsCard(rows: rows, icons: icons),
      ],
    ),
  );
}

/// The title above a card, for a card that is not a list of rows.
class SettingsGroupTitle extends StatelessWidget {
  const SettingsGroupTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: AppSpacing.xs,
        bottom: AppSpacing.sm,
      ),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: AppTypeTokens.weightUi,
          ),
        ),
      ),
    );
  }
}

/// The card of a [SettingsGroup] alone, for a place that has margins.
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.rows, this.icons = true});

  final List<Widget> rows;
  final bool icons;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainer,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.card),
      side: BorderSide(color: context.appColors.hairline),
    ),
    child: Column(
      children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0) _RowDivider(icons: icons),
          row,
        ],
      ],
    ),
  );
}

/// Starts under the title of the row, not under its icon.
class _RowDivider extends StatelessWidget {
  const _RowDivider({required this.icons});

  final bool icons;

  @override
  Widget build(BuildContext context) => Divider(
    height: 1,
    indent: icons ? SettingsRow.textInset : SettingsRow.inset,
    color: context.appColors.hairline,
  );
}

/// One row of a [SettingsGroup]: a muted [icon], a [title] with an
/// optional [subtitle] under it, what is set now ([value]) at the end, then
/// the [trailing] widget (a chevron by default). With no [onTap] the row is
/// static text (the Email row), not a button. A [destructive] row is red.
///
/// From text scale [stackValueScale] up, or in a row narrower than
/// [stackValueWidth], the value moves under the title, so neither is cut.
/// Spoken, a row is one node: `title, value`, then the subtitle on its own
/// line. The value's text is [valueLabel], or derived from a [Text] /
/// [AppStatusPill]; any other widget must pass [valueLabel].
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.showChevron = true,
    this.destructive = false,
    this.toggled,
    this.chosen,
    this.value,
    this.valueLabel,
    this.busy = false,
    this.padding,
  });

  final DzIconData? icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  /// Replaces the default chevron (shown only when [onTap] is set).
  final Widget? trailing;

  /// Whether the default chevron is shown when there is no [trailing]; false
  /// for an action that does not open another page.
  final bool showChevron;
  final bool destructive;

  /// Makes the row a switch: non-null shows a switch in place of the chevron
  /// and announces on / off. [onTap] flips it (null = disabled, e.g. while
  /// saving; announced as disabled).
  final bool? toggled;

  /// Makes the row one choice of several: a ring at the end, filled when it is
  /// the one chosen. [onTap] chooses it (null = disabled).
  final bool? chosen;

  /// A switch or a choice being saved: a progress indicator takes the
  /// switch's place, announced as "Saving" (and disabled).
  final bool busy;

  /// The space around the content; the group's own when null. A row in a form
  /// that already has side margins passes its own.
  final EdgeInsetsGeometry? padding;

  /// What is set now: a [Text] in the row's own style, or a pill.
  final Widget? value;

  /// The spoken text of [value]. Derived when [value] is a [Text] or an
  /// [AppStatusPill].
  final String? valueLabel;

  static const double inset = 16;
  static const double _iconBox = 26;
  static const double _gap = 14;

  /// Where the [title] starts after an [icon].
  static const double textInset = inset + _iconBox + _gap;
  static const double _verticalPadding = 11;
  static const double _minHeight = 58;

  /// Of a row that only says something.
  static const double _minPlainHeight = 52;

  /// The style of [title].
  static TextStyle? titleStyle(BuildContext context) => Theme.of(context)
      .textTheme
      .bodyLarge
      ?.copyWith(
        fontSize: AppFontSize.row,
        height: 22 / 16,
        fontWeight: AppTypeTokens.weightLabel,
      );

  /// Text scale from which [value] is stacked under the title.
  static const double stackValueScale = 1.3;

  /// Row content width (dp) under which [value] is stacked under the title.
  static const double stackValueWidth = 200;

  /// The style of a value in plain words ("@ira", "2 linked").
  static TextStyle? valueStyle(BuildContext context) =>
      Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

  String? get _valueText {
    if (value == null) return null;
    if (valueLabel != null) return valueLabel;
    final v = value;
    if (v is Text) return v.data ?? v.textSpan?.toPlainText();
    if (v is AppStatusPill) return v.label;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final value = switch (this.value) {
      final Text text when text.style == null => DefaultTextStyle.merge(
        style: valueStyle(context),
        child: text,
      ),
      final value => value,
    };
    final large = MediaQuery.textScalerOf(context).scale(1) >= stackValueScale;
    Widget words(Widget? below) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: titleStyle(context)
              ?.copyWith(color: destructive ? colors.error : colors.onSurface),
        ),
        if (subtitle case final subtitle?)
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: AppTypeTokens.weightBody,
            ),
          ),
        if (below != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: below,
          ),
      ],
    );
    final end = switch (toggled) {
      _ when busy => const AppSpinner(),
      final on? => SettingsSwitch(value: on, enabled: onTap != null),
      null when chosen != null => SettingsRing(chosen: chosen!),
      null when onTap != null && (trailing != null || showChevron) =>
        trailing ??
            DzIcon(
              Directionality.of(context) == TextDirection.rtl
                  ? DzIcons.back
                  : DzIcons.chevronRight,
              size: 18,
              strokeWidth: 2,
              color: colors.onSurfaceVariant,
            ),
      null => null,
    };
    final content = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight:
            onTap == null && value == null && toggled == null && chosen == null
            ? _minPlainHeight
            : _minHeight,
      ),
      child: Padding(
        padding:
            padding ??
            const EdgeInsets.symmetric(
              horizontal: inset,
              vertical: _verticalPadding,
            ),
        child: LayoutBuilder(
          builder: (context, box) {
            final below =
                value != null && (large || box.maxWidth < stackValueWidth);
            return Row(
              children: [
                if (icon case final icon?)
                  SettingsRowIcon(icon, destructive: destructive),
                Expanded(child: words(below ? value : null)),
                if (value != null && !below) ...[
                  const SizedBox(width: AppSpacing.sm),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth * .5),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerEnd,
                      child: value,
                    ),
                  ),
                ],
                if (end != null) ...[const SizedBox(width: _gap), end],
              ],
            );
          },
        ),
      ),
    );

    final spoken = _valueText == null ? title : '$title, $_valueText';
    final label = subtitle == null ? spoken : '$spoken\n$subtitle';
    // `container` keeps each row its own node: without it a static row would
    // merge into the group header's node above it.
    if (onTap == null) {
      return Semantics(
        container: true,
        toggled: toggled,
        checked: chosen,
        inMutuallyExclusiveGroup: chosen == null ? null : true,
        // A switch or a choice with no tap is disabled (saving), and says so.
        enabled: toggled == null && chosen == null ? null : false,
        value: busy ? 'Saving' : null,
        label: label,
        excludeSemantics: true,
        child: content,
      );
    }
    // One node per row: the label once, as a button.
    return Semantics(
      container: true,
      button: toggled == null && chosen == null,
      toggled: toggled,
      checked: chosen,
      inMutuallyExclusiveGroup: chosen == null ? null : true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: AppInkWell(onTap: onTap, child: content),
      ),
    );
  }
}

/// The muted icon at the start of a [SettingsRow], with the space after it.
/// Decorative: the title beside it names the row.
class SettingsRowIcon extends StatelessWidget {
  const SettingsRowIcon(this.icon, {super.key, this.destructive = false});

  final DzIconData icon;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: SettingsRow._gap),
      child: SizedBox(
        width: SettingsRow._iconBox,
        child: Center(
          child: DzIcon(
            icon,
            size: 22,
            color: destructive ? colors.error : colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// The switch a [SettingsRow] draws. Only a picture: the row carries the tap,
/// the focus and what a screen reader says.
class SettingsSwitch extends StatelessWidget {
  const SettingsSwitch({super.key, required this.value, required this.enabled});

  final bool value;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Opacity(
      opacity: enabled ? 1 : .5,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 160),
        width: 50,
        height: 30,
        padding: const EdgeInsets.all(3),
        alignment: value
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        decoration: ShapeDecoration(
          color: value ? context.appColors.accentText : colors.outline,
          shape: const StadiumBorder(),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: colors.surfaceContainer,
          ),
          child: const SizedBox.square(dimension: 24),
        ),
      ),
    );
  }
}

/// The ring of a [SettingsRow] that is one choice of several. Only a picture,
/// as [SettingsSwitch].
class SettingsRing extends StatelessWidget {
  const SettingsRing({super.key, required this.chosen});

  final bool chosen;

  @override
  Widget build(BuildContext context) => Container(
    width: 24,
    height: 24,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: chosen
          ? Border.all(color: context.appColors.accentText, width: 7)
          : Border.all(color: context.appColors.uiBorder, width: 2),
    ),
  );
}

/// A [SettingsGroup] while its values load: the [title] and [rows] rows of the
/// same height, so nothing jumps when the rows arrive. Announced once as
/// [semanticsLabel].
class SettingsGroupPlaceholder extends StatelessWidget {
  const SettingsGroupPlaceholder({
    super.key,
    this.title,
    required this.rows,
    required this.semanticsLabel,
  });

  final String? title;
  final int rows;
  final String semanticsLabel;

  static const _row = SizedBox(
    height: SettingsRow._minHeight,
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: SettingsRow.inset),
      child: Row(
        children: [
          AppSkeletonBlock(
            width: SettingsRow._iconBox,
            height: SettingsRow._iconBox,
            radius: AppRadius.thumb,
          ),
          SizedBox(width: SettingsRow._gap),
          Expanded(
            child: FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: 0.6,
              child: AppSkeletonBlock(height: AppSpacing.md),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => AppSkeletonScope(
    semanticsLabel: semanticsLabel,
    child: SettingsGroup(
      title: title,
      rows: [for (var i = 0; i < rows; i++) _row],
    ),
  );
}
