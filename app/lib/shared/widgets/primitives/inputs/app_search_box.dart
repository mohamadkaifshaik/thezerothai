import 'dart:math' as math;
import 'dart:ui' as ui show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';

/// The one search box: a grey 44 dp pill in a 48 dp touch target, a search
/// glyph, and a Clear button once there is text.
///
/// It narrows what a page shows. The app-wide search with its suggestions is
/// `AppSearchField`, which draws the same pill ([decoration]).
///
/// Give it the page's [controller] when something else reads or clears the
/// text; without one it keeps its own. Autocorrect and suggestions are off:
/// names and handles are not dictionary words, and messages are private.
class AppSearchBox extends StatefulWidget {
  const AppSearchBox({
    super.key,
    required this.hint,
    this.onChanged,
    this.controller,
    this.focusNode,
    this.label,
    this.helperFor,
    this.autofocus = false,
    this.trailing,
    this.beside,
  });

  final String hint;
  final ValueChanged<String>? onChanged;
  final TextEditingController? controller;
  final FocusNode? focusNode;

  /// The spoken name; [hint] when null.
  final String? label;

  /// A helper line under the box for its current text (null: none).
  final String? Function(String text)? helperFor;
  final bool autofocus;

  /// Takes the place of Clear while there is text (the inbox offers a search
  /// in the messages themselves).
  final Widget? trailing;

  /// At the end of the box, with text and without, before [trailing] or Clear.
  final Widget? beside;

  /// Clear space above and below the drawn pill that is still the box's: its
  /// touch target and its semantic bounds.
  static double touchPadding(BuildContext context) =>
      (math.max(AppSpacing.minTapTarget, height(context)) - height(context)) /
      2;

  /// The drawn height: 44 dp, or the text plus 16 dp once it is taller.
  static double height(BuildContext context) => math.max(
    AppHeaderTokens.searchHeight,
    MediaQuery.textScalerOf(context).scale(AppHeaderTokens.searchFont) * 1.2 +
        16,
  );

  /// The text of the box and of its hint.
  static TextStyle? textStyle(BuildContext context) =>
      Theme.of(context).textTheme.bodyLarge
          ?.copyWith(fontSize: AppHeaderTokens.searchFont, height: 1.2);

  static InputDecoration decoration(
    BuildContext context, {
    required String hint,
    String? helper,
    Widget? suffix,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    OutlineInputBorder border(Color color) => _InsetPillBorder(
      inset: touchPadding(context),
      borderRadius: BorderRadius.circular(AppRadius.pill),
      borderSide: BorderSide(color: color),
    );
    final rest = border(Colors.transparent);
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: muted, fontWeight: AppTypeTokens.weightBody),
      helperText: helper,
      helperMaxLines: 2,
      isDense: true,
      filled: true,
      fillColor: theme.brightness == Brightness.dark
          ? scheme.surfaceContainerHigh
          : AppPalette.lightContainerHigh,
      constraints: BoxConstraints(
        minHeight: height(context) + 2 * touchPadding(context),
      ),
      contentPadding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      prefixIcon: Padding(
        padding: const EdgeInsetsDirectional.only(start: AppSpacing.md, end: 6),
        child: Align(
          widthFactor: 1,
          heightFactor: 1,
          child: DzIcon(
            DzIcons.search,
            size: AppHeaderTokens.searchIcon,
            strokeWidth: 2,
            color: muted,
          ),
        ),
      ),
      prefixIconConstraints: const BoxConstraints(
        minWidth: 42,
        minHeight: AppSpacing.minTapTarget,
      ),
      suffixIcon: suffix,
      suffixIconConstraints: const BoxConstraints(
        minHeight: AppSpacing.minTapTarget,
      ),
      border: rest,
      enabledBorder: rest,
      disabledBorder: rest,
      focusedBorder: border(scheme.primary),
    );
  }

  @override
  State<AppSearchBox> createState() => _AppSearchBoxState();
}

class _AppSearchBoxState extends State<AppSearchBox> {
  TextEditingController? _own;
  TextEditingController get _text =>
      widget.controller ?? (_own ??= TextEditingController());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  void _clear() {
    _text.clear();
    widget.onChanged?.call('');
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.label ?? widget.hint,
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: _text,
        builder: (context, value, _) => TextField(
          controller: _text,
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.search,
          onChanged: widget.onChanged,
          style: AppSearchBox.textStyle(context),
          decoration: AppSearchBox.decoration(
            context,
            hint: widget.hint,
            helper: widget.helperFor?.call(value.text),
            suffix: value.text.isEmpty && widget.beside == null
                ? null
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ?widget.beside,
                      if (value.text.isNotEmpty)
                        widget.trailing ?? AppSearchClear(onPressed: _clear),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// The Clear button of a search box.
class AppSearchClear extends StatelessWidget {
  const AppSearchClear({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Clear search',
    onPressed: onPressed,
    icon: const DzIcon(DzIcons.close, size: 16, strokeWidth: 2.4),
  );
}

/// An [OutlineInputBorder] drawn (outline and fill) [inset] dp inside the
/// top and bottom of the field's box, so the box is a taller touch target
/// than the pill it shows.
class _InsetPillBorder extends OutlineInputBorder {
  const _InsetPillBorder({
    required this.inset,
    super.borderSide,
    super.borderRadius,
  });

  final double inset;

  Rect _drawn(Rect rect) => Rect.fromLTRB(
    rect.left,
    rect.top + inset,
    rect.right,
    rect.bottom - inset,
  );

  @override
  _InsetPillBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
  }) => _InsetPillBorder(
    inset: inset,
    borderSide: borderSide ?? this.borderSide,
    borderRadius: borderRadius ?? this.borderRadius,
  );

  @override
  _InsetPillBorder scale(double t) => _InsetPillBorder(
    inset: inset * t,
    borderSide: borderSide.scale(t),
    borderRadius: borderRadius * t,
  );

  // Between the enabled and the focused border the inset stays.
  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) {
    if (a is _InsetPillBorder) {
      return _InsetPillBorder(
        inset: ui.lerpDouble(a.inset, inset, t)!,
        borderSide: BorderSide.lerp(a.borderSide, borderSide, t),
        borderRadius: BorderRadius.lerp(a.borderRadius, borderRadius, t)!,
      );
    }
    return super.lerpFrom(a, t);
  }

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) {
    if (b is _InsetPillBorder) {
      return _InsetPillBorder(
        inset: ui.lerpDouble(inset, b.inset, t)!,
        borderSide: BorderSide.lerp(borderSide, b.borderSide, t),
        borderRadius: BorderRadius.lerp(borderRadius, b.borderRadius, t)!,
      );
    }
    return super.lerpTo(b, t);
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      super.getInnerPath(_drawn(rect), textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      super.getOuterPath(_drawn(rect), textDirection: textDirection);

  @override
  void paintInterior(
    Canvas canvas,
    Rect rect,
    Paint paint, {
    TextDirection? textDirection,
  }) => super.paintInterior(
    canvas,
    _drawn(rect),
    paint,
    textDirection: textDirection,
  );

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) => super.paint(
    canvas,
    _drawn(rect),
    gapStart: gapStart,
    gapExtent: gapExtent,
    gapPercentage: gapPercentage,
    textDirection: textDirection,
  );

  @override
  bool operator ==(Object other) =>
      other is _InsetPillBorder && other.inset == inset && super == other;

  @override
  int get hashCode => Object.hash(super.hashCode, inset);
}
