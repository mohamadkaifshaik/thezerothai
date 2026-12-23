import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../domain/edit_layer.dart';

/// The editor's own colours ([AppPhotoEditor]): X's dark chrome over the
/// photo.
abstract final class EditorColors {
  static const background = AppPhotoEditor.black;
  static const button = AppPhotoEditor.button;
  static const onButton = AppPhotoEditor.white;
  static const label = AppPhotoEditor.label;
  static const disabledPill = AppPhotoEditor.disabledPill;
  static const danger = AppPhotoEditor.danger;

  /// The panels over the photo (Enhance's card, the filter strip).
  static const card = AppPhotoEditor.card;

  /// The editors' sheets (More, Content settings): the viewers' black, as
  /// every sheet in the photo and video viewers.
  static const sheet = AppPhotoPanel.menu;

  /// X's blue: the selected font chip and a dragged item's outline.
  static const accent = AppPhotoEditor.accent;
}

/// X's top bar: [leading] buttons, the centred [title] and the action pill
/// (white; greyed when [onAction] is null).
class EditorTopBar extends StatelessWidget {
  const EditorTopBar({
    super.key,
    this.leading = const [],
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final List<Widget> leading;
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final label = actionLabel;
    return ColoredBox(
      color: EditorColors.background,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        // The title stays centred on the bar whatever sits either side.
        child: SizedBox(
          height: 60,
          child: NavigationToolbar(
            centerMiddle: true,
            middleSpacing: 12,
            leading: leading.isEmpty
                ? null
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final (i, widget) in leading.indexed) ...[
                        if (i > 0) const SizedBox(width: 8),
                        widget,
                      ],
                    ],
                  ),
            middle: Semantics(
              header: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: EditorColors.onButton,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            trailing: label == null
                ? null
                : _Pill(label: label, onPressed: onAction),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: enabled ? EditorColors.onButton : EditorColors.disabledPill,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 72),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    color: EditorColors.background,
                    fontSize: AppFontSize.row,
                    fontWeight: FontWeight.w700,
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

/// A 56 dp round button (the ✕, Undo, Eraser…): dark grey, or white with a
/// black icon when [selected].
class EditorRoundButton extends StatelessWidget {
  const EditorRoundButton({
    super.key,
    required this.icon,
    required this.label,
    this.onPressed,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        enabled: onPressed != null,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: SizedBox.square(
          dimension: 56,
          child: Material(
            color: selected ? EditorColors.onButton : EditorColors.button,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: Icon(
                icon,
                color: selected
                    ? EditorColors.background
                    : EditorColors.onButton.withValues(
                        alpha: onPressed == null ? 0.4 : 1,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One of the main screen's tools: a 52 dp rounded square with [label]
/// below; white with a black icon when [selected] (the open tool). Disabled
/// while [onPressed] is null.
class EditorToolButton extends StatelessWidget {
  const EditorToolButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final alpha = onPressed == null ? 0.4 : 1.0;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.field),
          onTap: onPressed,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: selected ? EditorColors.onButton : EditorColors.button,
                  borderRadius: BorderRadius.circular(AppRadius.field),
                ),
                child: Icon(
                  icon,
                  color:
                      (selected
                              ? EditorColors.background
                              : EditorColors.onButton)
                          .withValues(alpha: alpha),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.fade,
                style: TextStyle(
                  color: EditorColors.label.withValues(alpha: alpha),
                  fontSize: AppFontSize.small,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// X's colour rail down the left of the photo: the ✕ first, then the 11
/// swatches of [kEditorPalette]; the [selected] one ringed white.
class PaletteRail extends StatelessWidget {
  const PaletteRail({
    super.key,
    required this.selected,
    required this.onSelected,
    required this.onClose,
  });

  final int? selected;
  final ValueChanged<int> onSelected;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Dot(
            label: 'Close',
            color: EditorColors.button,
            ringed: false,
            onTap: onClose,
            child: const Icon(
              Icons.close,
              size: 18,
              color: EditorColors.onButton,
            ),
          ),
          for (final (i, colour) in kEditorPalette.indexed)
            _Dot(
              label: colour.name,
              color: Color(colour.argb),
              ringed: i == selected,
              onTap: () => onSelected(i),
            ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({
    required this.label,
    required this.color,
    required this.ringed,
    required this.onTap,
    this.child,
  });

  final String label;
  final Color color;
  final bool ringed;
  final VoidCallback onTap;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final dot = Semantics(
      button: true,
      selected: ringed,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: ringed
                      ? EditorColors.onButton
                      : EditorColors.onButton.withValues(alpha: 0.3),
                  width: ringed ? 3 : 1,
                ),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
    return child == null
        ? dot
        : Tooltip(message: label, excludeFromSemantics: true, child: dot);
  }
}

/// A vertical slider, [max] at the top. When [tapered] the track widens
/// towards the top and the thumb grows with the value (X's brush and text
/// size).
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

  static const double _width = 36;

  /// Space above and below the track (the thumb's room).
  static const double _inset = 14;

  /// The height used when the parent leaves it unbounded.
  static const double _fallbackHeight = 240;

  double get _t => max <= min ? 0 : ((value - min) / (max - min)).clamp(0, 1);

  @override
  Widget build(BuildContext context) {
    final step = (max - min) / 10;
    String percent(double v) => max <= min
        ? '0%'
        : '${((v - min) / (max - min) * 100).clamp(0, 100).round()}%';
    final up = (value + step).clamp(min, max);
    final down = (value - step).clamp(min, max);
    return Semantics(
      slider: true,
      label: label,
      value: percent(value),
      increasedValue: percent(up),
      decreasedValue: percent(down),
      onIncrease: () => onChanged(up),
      onDecrease: () => onChanged(down),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final height = constraints.maxHeight.isFinite
              ? constraints.maxHeight
              : _fallbackHeight;
          final track = height - 2 * _inset;
          void at(double dy) {
            final t = track <= 0
                ? 0.0
                : (1 - (dy - _inset) / track).clamp(0.0, 1.0);
            onChanged(min + t * (max - min));
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: (d) => at(d.localPosition.dy),
            onVerticalDragUpdate: (d) => at(d.localPosition.dy),
            onTapDown: (d) => at(d.localPosition.dy),
            child: SizedBox(
              width: _width,
              height: height,
              child: CustomPaint(
                painter: _SliderPainter(t: _t, tapered: tapered),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SliderPainter extends CustomPainter {
  const _SliderPainter({required this.t, required this.tapered});

  final double t;
  final bool tapered;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    const top = EditorSizeSlider._inset;
    final bottom = size.height - EditorSizeSlider._inset;
    final track = Paint()..color = EditorColors.onButton.withValues(alpha: 0.5);
    if (tapered) {
      canvas.drawPath(
        Path()
          ..moveTo(cx - 6, top)
          ..lineTo(cx + 6, top)
          ..lineTo(cx + 1, bottom)
          ..lineTo(cx - 1, bottom)
          ..close(),
        track,
      );
    } else {
      canvas.drawRRect(
        RRect.fromLTRBR(cx - 2, top, cx + 2, bottom, const Radius.circular(2)),
        track,
      );
    }
    final y = bottom - t * (bottom - top);
    final radius = tapered ? 7 + 7 * t : 10.0;
    canvas.drawCircle(
      Offset(cx, y),
      radius,
      Paint()..color = EditorColors.onButton,
    );
  }

  @override
  bool shouldRepaint(_SliderPainter old) =>
      old.t != t || old.tapered != tapered;
}

/// The round bin at the bottom centre while an item is dragged; red when
/// the item is over it.
class TrashTarget extends StatelessWidget {
  const TrashTarget({super.key, required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Drag here to delete',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: active ? 64 : 56,
        height: active ? 64 : 56,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active ? EditorColors.danger : EditorColors.button,
          border: Border.all(color: EditorColors.onButton, width: 2),
        ),
        child: const Icon(Icons.delete_outline, color: EditorColors.onButton),
      ),
    );
  }
}
