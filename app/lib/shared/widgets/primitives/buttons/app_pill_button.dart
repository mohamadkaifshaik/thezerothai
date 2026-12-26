import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

import '../../../../core/theme/app_theme.dart';
import '../feedback/app_spinner.dart';
import 'app_focus_ring.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';

/// How an [AppPillButton] is filled (dz.css `.btn.*`).
enum AppButtonVariant {
  /// The main call to action: flat teal, navy label.
  primary,

  /// The inverse pill: navy on light, pearl on dark.
  navy,

  /// Transparent with a boundary (>= 3:1) and a themed label.
  outline,

  /// No fill and no boundary: an accent-coloured label.
  text,

  /// Destructive: `#B42318` fill with a white label in both themes.
  danger,

  /// Destructive with a red boundary and label (Cancel plan).
  dangerOutline,

  /// Destructive without a fill: a red label (Remove, Block).
  dangerText,

  /// A white pill, for use on photos and dark surfaces.
  white,

  /// The photo and video viewers' near-black pill, on their black stage.
  dark,
}

/// The size of an [AppPillButton]: its height, its label, its icon and the
/// room at its sides. [_small] is what [AppPillButton.compact] draws.
enum AppButtonSize {
  _small(36, AppFontSize.label, 17, 16),

  /// The answers to a request.
  answer(40, AppFontSize.label, 17, 18),
  regular(44, AppFontSize.body, AppIconSize.md, 20),
  large(52, AppFontSize.row, AppIconSize.md, 24);

  const AppButtonSize(this.height, this.font, this.icon, this.side);
  final double height;
  final double font;
  final double icon;
  final double side;
}

/// The button primitive of a screen (Post, Save, Continue, Delete).
///
/// The default [variant] is [AppButtonVariant.primary], the call to action.
///
/// Whether it is [busy] or disabled (`onPressed == null`) is the caller's
/// decision, from its own bloc state. Both ignore taps and show the flat
/// disabled pill (outline and text keep their shape). It announces [label]
/// exactly once, as an enabled or disabled button.
///
/// [compact] draws a 36dp pill (headers, rows and cards); the default is a
/// [size] tall pill (forms). Either sits in a 48dp tap target, and a tap
/// anywhere in that box presses the pill. The label wraps and the button grows
/// at large text scales; it is never ellipsised.
class AppPillButton extends StatelessWidget {
  static const double _borderWidth = AppSize.componentBorder;

  const AppPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
    this.compact = false,
    this.busySemanticsLabel,
    this.fill,
    this.disabledFill,
    this.variant = AppButtonVariant.primary,
    this.size = AppButtonSize.regular,
    this.singleLine = false,
    this.autofocus = false,
    this.stretch = false,
    this.onDark = false,
    this.trailingIcon,
    this.semanticsLabel,
    this.onLongPress,
  });

  final String label;
  final VoidCallback? onPressed;
  final DzIconData? icon;

  final bool busy;
  final bool compact;

  /// While [busy], announced instead of [label] as a live region ("Sending
  /// reply"); the visible text stays [label].
  final String? busySemanticsLabel;

  /// In place of the variant's fill, on a surface with its own greys (the
  /// photo and video editors).
  final Color? fill;
  final Color? disabledFill;

  final AppButtonVariant variant;
  final AppButtonSize size;

  /// Keeps the label on one line and ellipsizes it. For callers that cap the
  /// button width themselves (the form header); everywhere else the label
  /// wraps and the button grows.
  final bool singleLine;

  /// Takes focus when its route opens (the safe action of a dialog).
  final bool autofocus;

  /// Fills the width of its parent (which must be bounded). A regular pill
  /// already does in a stretched column; a [compact] one hugs its label.
  final bool stretch;

  /// Drawn on a surface that is dark in both themes (a navy hero, a photo):
  /// the dark theme's colours, whatever the app's theme is.
  final bool onDark;

  /// A glyph after the label (the chevron of a menu button).
  final DzIconData? trailingIcon;

  /// Announced instead of [label] when the label alone does not say what it
  /// acts on ("Remove @alice").
  final String? semanticsLabel;

  /// A second action, for a row whose menu opens on a long press.
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = onDark ? appDarkTheme : Theme.of(context);
    final colors = onDark ? AppColors.dark : context.appColors;
    final enabled = !busy && onPressed != null;
    final announceBusy = busy && busySemanticsLabel != null;
    final radius = BorderRadius.circular(AppRadius.pill);
    final look = _resolve(theme, colors, enabled);
    final labelColor = look.label;
    final size = compact ? AppButtonSize._small : this.size;
    // A text button has no edge to keep in proportion: only the tap target.
    final bare =
        variant == AppButtonVariant.text ||
        variant == AppButtonVariant.dangerText;
    const minWidth = AppSpacing.minTapTarget;
    final borderInset = look.border == null ? 0.0 : 2 * _borderWidth;
    final textStyle = theme.textTheme.labelLarge?.copyWith(
      color: labelColor,
      fontSize: size.font,
    );
    // The pill stands in the middle of its 48dp tap box, and a tap anywhere in
    // the box is the pill's (only while it is enabled). A compact pill hugs its
    // label there; the others fill the width their parent gives them (forms).
    final room = math.max(0.0, AppSpacing.minTapTarget - size.height) / 2;
    Widget wrap({required Widget child}) => _BoxTapsToPill(
      enabled: enabled,
      child: compact
          ? Center(
              widthFactor: stretch ? null : 1,
              heightFactor: 1,
              child: stretch
                  ? SizedBox(width: double.infinity, child: child)
                  : child,
            )
          : Padding(
              padding: EdgeInsets.symmetric(vertical: room),
              child: stretch
                  ? SizedBox(width: double.infinity, child: child)
                  : child,
            ),
    );
    // The visual subtree is excluded from semantics and replaced by this one
    // node, so the label is spoken once (not once here and once from the Text).
    return Semantics(
      button: true,
      enabled: enabled,
      liveRegion: announceBusy,
      label: announceBusy ? busySemanticsLabel : semanticsLabel ?? label,
      onTap: enabled ? onPressed : null,
      onLongPress: enabled ? onLongPress : null,
      excludeSemantics: true,
      child: ConstrainedBox(
        // The tap target is 48dp even when the pill is 36dp.
        constraints: BoxConstraints(
          minHeight: AppSpacing.minTapTarget,
          minWidth: minWidth,
        ),
        child: wrap(
          child: AppFocusRing(
            color: theme.colorScheme.primary,
            child: Material(
              type: MaterialType.transparency,
              borderRadius: radius,
              child: Ink(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  color: enabled
                      ? fill ?? look.fill
                      : disabledFill ?? look.fill,
                  border: look.border == null
                      ? null
                      : Border.all(color: look.border!, width: _borderWidth),
                ),
                child: InkWell(
                  borderRadius: radius,
                  autofocus: autofocus,
                  onTap: enabled ? onPressed : null,
                  onLongPress: enabled ? onLongPress : null,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      // The Ink pads its child by the border, so a bordered
                      // pill is as tall as a filled one.
                      minHeight: size.height - borderInset,
                      minWidth: minWidth - borderInset,
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: bare ? 6 : size.side,
                        vertical: AppSpacing.xs,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (busy) ...[
                            AppSpinner(color: labelColor),
                            const SizedBox(width: AppSpacing.sm),
                          ] else if (icon case final icon?) ...[
                            DzIcon(icon, size: size.icon, color: labelColor),
                            const SizedBox(width: AppSpacing.sm),
                          ],
                          Flexible(
                            child: Text(
                              label,
                              textAlign: TextAlign.center,
                              maxLines: singleLine ? 1 : null,
                              overflow: singleLine
                                  ? TextOverflow.ellipsis
                                  : null,
                              style: textStyle,
                            ),
                          ),
                          if (trailingIcon case final icon?) ...[
                            const SizedBox(width: AppSpacing.xs),
                            DzIcon(
                              icon,
                              size: AppIconSize.sm,
                              color: labelColor,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  _ButtonLook _resolve(ThemeData theme, AppColors colors, bool enabled) {
    final disabled = _ButtonLook(
      fill: colors.disabledPillFill,
      label: colors.disabledPillLabel,
    );
    switch (variant) {
      case AppButtonVariant.primary:
        if (!enabled) return disabled;
        return _ButtonLook(
          fill: colors.primaryFill,
          label: colors.primaryFillLabel,
        );
      case AppButtonVariant.navy:
        if (!enabled) return disabled;
        return _ButtonLook(
          fill: colors.strongPillFill,
          label: colors.strongPillLabel,
        );
      case AppButtonVariant.outline:
        return _ButtonLook(
          label: enabled
              ? theme.colorScheme.onSurface
              : colors.disabledPillLabel,
          border: enabled ? colors.uiBorder : colors.hairline,
        );
      case AppButtonVariant.text:
        return _ButtonLook(
          label: enabled ? colors.accentText : colors.disabledPillLabel,
        );
      case AppButtonVariant.dangerOutline:
        final line = enabled
            ? theme.colorScheme.error
            : colors.disabledPillLabel;
        return _ButtonLook(label: line, border: line);
      case AppButtonVariant.dangerText:
        return _ButtonLook(
          label: enabled ? theme.colorScheme.error : colors.disabledPillLabel,
        );
      case AppButtonVariant.danger:
        if (!enabled) return disabled;
        return _ButtonLook(fill: colors.dangerFill, label: colors.onDangerFill);
      case AppButtonVariant.white:
        if (!enabled) return disabled;
        return const _ButtonLook(
          fill: AppPalette.white,
          label: AppPalette.navy,
        );
      case AppButtonVariant.dark:
        if (!enabled) return disabled;
        return const _ButtonLook(
          fill: AppPhotoPanel.pill,
          label: AppPalette.white,
        );
    }
  }
}

/// Gives a tap anywhere in the pill's 48dp box to the pill, so the pointer
/// target matches the tap target (and the semantics rect).
///
/// A hit inside the box that misses the pill is moved to the pill's centre,
/// as Material's padded buttons do (`_RenderInputPadding`): the pill's own
/// [InkWell] takes the press, so its highlight, ripple, hover and focus stay
/// clipped to the pill. It paints nothing, adds no semantics and claims
/// nothing outside its own box, so siblings in a Row, Column or Wrap keep
/// their taps. A disabled pill keeps its own size.
class _BoxTapsToPill extends SingleChildRenderObjectWidget {
  const _BoxTapsToPill({required this.enabled, required super.child});

  final bool enabled;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBoxTapsToPill(enabled: enabled);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderBoxTapsToPill renderObject,
  ) {
    renderObject.enabled = enabled;
  }
}

class _RenderBoxTapsToPill extends RenderProxyBox {
  _RenderBoxTapsToPill({required bool enabled}) : _enabled = enabled;

  bool _enabled;
  set enabled(bool value) => _enabled = value;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (super.hitTest(result, position: position)) return true;
    final child = this.child;
    if (!_enabled || child == null || !size.contains(position)) return false;
    // The child is the 48dp box with the pill centred in it.
    final centre = child.size.center(Offset.zero);
    return result.addWithRawTransform(
      transform: MatrixUtils.forceToPoint(centre),
      position: centre,
      hitTest: (result, position) => child.hitTest(result, position: centre),
    );
  }
}

class _ButtonLook {
  const _ButtonLook({required this.label, this.fill, this.border});

  final Color label;
  final Color? fill;
  final Color? border;
}
