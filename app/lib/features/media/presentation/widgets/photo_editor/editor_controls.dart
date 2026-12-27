import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../domain/edit_layer.dart';
import '../../../domain/media_feature_flag.dart';
import 'editor_chrome.dart';

/// A group of an editor's settings: its [label] (only beside the picture; a
/// phone has the room for the controls alone) with [value] at the end, and
/// the control.
class EditorSection extends StatelessWidget {
  const EditorSection({
    super.key,
    required this.wide,
    this.label,
    this.value,
    this.labelOnPhone = false,
    this.labelSpoken = true,
    this.inset = true,
    required this.child,
  });

  final bool wide;
  final String? label;
  final String? value;

  /// The control does not say by itself what it is for.
  final bool labelOnPhone;

  /// False when the control says the same to a screen reader by itself.
  final bool labelSpoken;

  /// False for a control that runs to the screen's edges on a phone.
  final bool inset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      color: EditorColors.onButton,
      fontSize: AppFontSize.label,
      height: 20 / AppFontSize.label,
      fontWeight: AppTypeTokens.weightLabel,
    );
    final side = wide ? 0.0 : AppSpacing.md;
    final label = this.label;
    return Padding(
      padding: EdgeInsets.only(bottom: wide ? 22 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (label != null && (wide || labelOnPhone))
            Padding(
              padding: EdgeInsets.fromLTRB(side, 0, side, AppSpacing.sm),
              child: Row(
                children: [
                  Expanded(
                    child: ExcludeSemantics(
                      excluding: !labelSpoken,
                      child: Text(label, style: style),
                    ),
                  ),
                  if (value case final value?)
                    ExcludeSemantics(
                      child: Text(
                        value,
                        style: style.copyWith(
                          color: EditorColors.hint,
                          fontWeight: AppTypeTokens.weightMedium,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: inset ? side : 0),
            child: child,
          ),
        ],
      ),
    );
  }
}

/// One line on how a tool works.
class EditorHint extends StatelessWidget {
  const EditorHint(this.text, {super.key, required this.wide});

  final String text;
  final bool wide;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: wide ? 0 : AppSpacing.md),
    child: Text(
      text,
      textAlign: wide ? TextAlign.start : TextAlign.center,
      style: const TextStyle(
        color: EditorColors.hint,
        fontSize: AppFontSize.label,
        height: 20 / AppFontSize.label,
      ),
    ),
  );
}

/// A framed note beside the picture: what it is about, and the facts.
class EditorNote extends StatelessWidget {
  const EditorNote({super.key, required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      border: Border.all(color: EditorColors.line),
      borderRadius: BorderRadius.circular(AppRadius.field),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: _style.copyWith(
            color: EditorColors.onButton,
            fontWeight: AppTypeTokens.weightUi,
          ),
        ),
        Text(text, style: _style),
      ],
    ),
  );

  static const _style = TextStyle(
    color: EditorColors.hint,
    fontSize: AppFontSize.label,
    height: 20 / AppFontSize.label,
  );
}

/// One of a few choices, drawn as itself ([child]): a crop shape, a font, a
/// collage layout. The chosen one has the teal edge.
class EditorChoice extends StatelessWidget {
  const EditorChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.height,
    required this.child,
  });

  final String label;
  final bool selected;

  /// Null while it cannot be chosen.
  final VoidCallback? onTap;
  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.field);
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Material(
          color: selected ? EditorColors.chosen : Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: AppInkWell(
            borderRadius: radius,
            focusOutset: AppFocusEdge.insideBorder,
            onTap: onTap,
            child: Container(
              constraints: BoxConstraints(minHeight: height),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: selected ? EditorColors.accent : EditorColors.edge,
                  width: selected ? 2 : 1,
                ),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// The 11 colours of [kEditorPalette], all in view: one row on a phone, six
/// across beside the picture. The [selected] one has a white ring.
class EditorSwatches extends StatelessWidget {
  const EditorSwatches({
    super.key,
    required this.label,
    required this.wide,
    required this.selected,
    required this.onSelected,
  });

  /// What the colour is for: "Brush colour".
  final String label;
  final bool wide;

  /// The chosen colour's ARGB value.
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: label,
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: wide ? 0 : 10),
      child: LayoutBuilder(
        builder: (context, box) {
          final across = wide ? 6 : kEditorPalette.length;
          final cell = box.maxWidth / across;
          return Wrap(
            children: [
              for (final colour in kEditorPalette)
                _swatch(colour.name, colour.argb, cell),
            ],
          );
        },
      ),
    ),
  );

  Widget _swatch(String name, int argb, double cell) {
    final chosen = argb == selected;
    final dot = wide ? 30.0 : 24.0;
    return Semantics(
      button: true,
      selected: chosen,
      label: name,
      excludeSemantics: true,
      onTap: () => onSelected(argb),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onSelected(argb),
        child: SizedBox(
          // A hair less than a share, so rounding never wraps the row.
          width: cell - 0.01,
          height: 44,
          child: Center(
            child: Container(
              width: dot + 10,
              height: dot + 10,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: chosen ? EditorColors.onButton : Colors.transparent,
                  width: 2,
                ),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(argb),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: EditorColors.onButton.withValues(alpha: 0.4),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A slider, [max] at the end. When [tapered] the track widens towards it
/// (brush and text size).
class EditorSizeSlider extends StatelessWidget {
  const EditorSizeSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.label,
    this.tapered = false,
  });

  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final String label;
  final bool tapered;

  /// The knob's room at either end of the track.
  static const double inset = 14;

  double get _t => max <= min ? 0 : ((value - min) / (max - min)).clamp(0, 1);

  @override
  Widget build(BuildContext context) {
    final step = (max - min) / 10;
    String percent(double v) => max <= min
        ? '0%'
        : '${((v - min) / (max - min) * 100).clamp(0, 100).round()}%';
    final up = (value + step).clamp(min, max);
    final down = (value - step).clamp(min, max);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Semantics(
      slider: true,
      label: label,
      value: percent(value),
      increasedValue: percent(up),
      decreasedValue: percent(down),
      onIncrease: () => onChanged(up),
      onDecrease: () => onChanged(down),
      child: LayoutBuilder(
        builder: (context, box) {
          final track = box.maxWidth - 2 * inset;
          void at(double dx) {
            final from = track <= 0 ? 0.0 : (dx - inset) / track;
            final t = (rtl ? 1 - from : from).clamp(0.0, 1.0);
            onChanged(min + t * (max - min));
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (d) => at(d.localPosition.dx),
            onHorizontalDragUpdate: (d) => at(d.localPosition.dx),
            onTapDown: (d) => at(d.localPosition.dx),
            child: CustomPaint(
              size: Size(box.maxWidth, 44),
              painter: _SliderPainter(t: _t, tapered: tapered, rtl: rtl),
            ),
          );
        },
      ),
    );
  }
}

class _SliderPainter extends CustomPainter {
  const _SliderPainter({
    required this.t,
    required this.tapered,
    required this.rtl,
  });

  final double t;
  final bool tapered;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    if (rtl) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    final cy = size.height / 2;
    const start = EditorSizeSlider.inset;
    final end = size.width - EditorSizeSlider.inset;
    final at = start + t * (end - start);
    final track = Paint()..color = EditorColors.edge;
    if (tapered) {
      canvas.drawPath(
        Path()
          ..moveTo(start, cy - 1)
          ..lineTo(end, cy - 7)
          ..lineTo(end, cy + 7)
          ..lineTo(start, cy + 1)
          ..close(),
        track,
      );
    } else {
      RRect bar(double to) =>
          RRect.fromLTRBR(start, cy - 2, to, cy + 2, const Radius.circular(2));
      canvas
        ..drawRRect(bar(end), track)
        ..drawRRect(bar(at), Paint()..color = EditorColors.accent);
    }
    canvas.drawCircle(
      Offset(at, cy),
      12,
      Paint()..color = EditorColors.onButton,
    );
  }

  @override
  bool shouldRepaint(_SliderPainter old) =>
      old.t != t || old.tapered != tapered || old.rtl != rtl;
}

/// The description of a photo: a boxed field, how it helps, and how much of
/// [kMaxAltTextLength] is used (in runes, as the server counts).
class EditorAltField extends StatelessWidget {
  const EditorAltField({
    super.key,
    required this.controller,
    required this.label,
    this.onChanged,
    this.autofocus = false,
    this.minLines = 3,
  });

  final TextEditingController controller;
  final String label;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final int minLines;

  static bool fits(String text) => text.runes.length <= kMaxAltTextLength;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.field),
      borderSide: BorderSide(color: color, width: width),
    );
    const small = TextStyle(
      color: EditorColors.hint,
      fontSize: AppFontSize.caption,
      height: 18 / AppFontSize.caption,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: label,
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            autofocus: autofocus,
            minLines: minLines,
            maxLines: minLines + 4,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(
              color: EditorColors.onButton,
              fontSize: AppFontSize.row,
            ),
            cursorColor: EditorColors.accent,
            decoration: InputDecoration(
              hintText: 'Add a description…',
              hintStyle: const TextStyle(color: EditorColors.hint),
              filled: true,
              fillColor: EditorColors.card,
              contentPadding: const EdgeInsets.all(AppSpacing.smd),
              border: border(EditorColors.fieldEdge, 1),
              enabledBorder: border(EditorColors.fieldEdge, 1),
              focusedBorder: border(EditorColors.accent, 2),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final over = !fits(value.text);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.smd,
              children: [
                const Expanded(
                  child: Text(
                    'Describe this photo for people who are blind or have low '
                    'vision.',
                    style: small,
                  ),
                ),
                Semantics(
                  liveRegion: over,
                  child: Text(
                    '${value.text.runes.length} / $kMaxAltTextLength',
                    style: over
                        ? small.copyWith(color: EditorColors.danger)
                        : small,
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}
