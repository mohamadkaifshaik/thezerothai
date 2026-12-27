import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/theme/app_theme.dart';

/// The tone of an [AppTintBadge]: a quiet fill and its ink.
enum AppTintTone {
  /// Teal: what is so ("You're going", "Confirmed").
  accent,

  /// Grey: a neutral status ("Requested").
  neutral,

  /// Red: lost or refused.
  danger,

  /// Amber: something needs a look, not lost.
  warning,

  /// Blue: new.
  info,
}

/// A small tinted label with slightly rounded corners: 12 sp w700.
///
/// It is a minimum-height box ([minHeight]) that grows with the text scale,
/// never a fixed box. By default it carries its [label] as semantics; pass
/// [excludeSemantics] when the parent row speaks the label itself.
class AppTintBadge extends StatelessWidget {
  const AppTintBadge({
    super.key,
    required this.label,
    this.tone = AppTintTone.accent,
    this.excludeSemantics = false,
    this.maxLines = 1,
    this.icon,
  });

  final String label;
  final AppTintTone tone;

  /// A small glyph before the label; decoration, the label says it.
  final DzIconData? icon;

  /// Leave the badge out of the semantics tree (the parent announces it).
  final bool excludeSemantics;

  /// The label wraps up to this many lines, then ellipsises.
  final int maxLines;

  /// Minimum badge height (dp); it grows with the text.
  static const double minHeight = 24;
  static const double _iconSize = 14;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final (fill, labelColor) = switch (tone) {
      AppTintTone.accent => (colors.tealTint, colors.accentText),
      AppTintTone.danger => (colors.dangerTint, theme.colorScheme.error),
      AppTintTone.warning => (colors.warningTint, colors.warning),
      AppTintTone.info => (colors.infoTint, colors.infoText),
      AppTintTone.neutral => (
        theme.colorScheme.surfaceContainerHigh,
        theme.colorScheme.onSurface,
      ),
    };
    final badge = Container(
      constraints: const BoxConstraints(minHeight: minHeight),
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: AppSpacing.xs / 2,
      ),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.tag),
      ),
      // Centred but as large as the label: a plain `alignment` would fill a
      // Wrap's loose width, or the height of a ListTile's trailing slot.
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 5,
          children: [
            if (icon case final icon?)
              DzIcon(icon, size: _iconSize, color: labelColor),
            Flexible(
              child: Text(
                label,
                maxLines: maxLines,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: labelColor,
                  fontWeight: AppTypeTokens.weightUi,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (excludeSemantics) return ExcludeSemantics(child: badge);
    return Semantics(
      label: label,
      container: true,
      child: ExcludeSemantics(child: badge),
    );
  }
}

/// How many wait ("3", "99+"): white on rose. What it stands beside speaks it.
class AppCount extends StatelessWidget {
  const AppCount(this.count, {super.key});

  final String count;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: const ShapeDecoration(
        color: AppPalette.rose,
        shape: StadiumBorder(),
      ),
      child: Text(
        count,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: AppPalette.white,
          fontWeight: AppTypeTokens.weightUi,
          height: 1,
        ),
      ),
    ),
  );
}

/// [child], a navigation icon, with a small rose dot on its corner when
/// [shown]. The item speaks what is new.
class AppNewsDot extends StatelessWidget {
  const AppNewsDot({
    super.key,
    required this.shown,
    required this.ringColor,
    required this.child,
  });

  final bool shown;

  /// The colour behind the icon.
  final Color ringColor;
  final Widget child;

  static const double _size = 9;
  static const double _ring = 2;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      child,
      if (shown)
        Positioned(
          top: -2 - _ring,
          right: -3 - _ring,
          child: Container(
            width: _size + 2 * _ring,
            height: _size + 2 * _ring,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppPalette.newsDot,
              border: Border.all(color: ringColor, width: _ring),
            ),
          ),
        ),
    ],
  );
}

/// The unread dot (dz.css `.dot`): 8 dp teal with a 2 dp ring in the page
/// colour so it separates from the glyph it sits on. [semanticsLabel] is
/// required ("Unread"); the dot is never the only carrier of the state, the
/// row text or a count also says it.
class AppUnreadDot extends StatelessWidget {
  const AppUnreadDot({super.key, required this.semanticsLabel, this.ringColor});

  final String semanticsLabel;

  /// The colour behind the dot; the theme surface when null.
  final Color? ringColor;

  /// Diameter of the teal core (dp).
  static const double size = 8;

  /// Width of the page-colour ring (dp).
  static const double ring = 2;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final core = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: context.appColors.accentText,
        shape: BoxShape.circle,
      ),
    );
    return Semantics(
      label: semanticsLabel,
      container: true,
      child: ExcludeSemantics(
        child: Container(
          width: size + ring * 2,
          height: size + ring * 2,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: ringColor ?? theme.colorScheme.surface,
            shape: BoxShape.circle,
          ),
          child: core,
        ),
      ),
    );
  }
}
