import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:material_ui/material_ui.dart';

/// Gives a badge the baseline that centres it on a line of [style] text, for
/// a row aligned on the text baseline (`CrossAxisAlignment.baseline`). An
/// icon's own baseline is the bottom of its glyph, which sat a tick above
/// the name it follows.
class CentredOnTextLine extends StatelessWidget {
  const CentredOnTextLine({
    super.key,
    required this.style,
    required this.child,
  });

  final TextStyle? style;
  final Widget child;

  @override
  Widget build(BuildContext context) => _CentredOnTextLineBox(
    style: DefaultTextStyle.of(context).style.merge(style),
    textScaler: MediaQuery.textScalerOf(context),
    child: child,
  );
}

class _CentredOnTextLineBox extends SingleChildRenderObjectWidget {
  const _CentredOnTextLineBox({
    required this.style,
    required this.textScaler,
    required super.child,
  });

  final TextStyle style;
  final TextScaler textScaler;

  @override
  _RenderCentredOnTextLine createRenderObject(BuildContext context) =>
      _RenderCentredOnTextLine(style, textScaler);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderCentredOnTextLine renderObject,
  ) {
    renderObject
      ..style = style
      ..textScaler = textScaler;
  }
}

class _RenderCentredOnTextLine extends RenderProxyBox {
  _RenderCentredOnTextLine(this._style, this._textScaler);

  TextStyle _style;
  set style(TextStyle value) {
    if (value == _style) return;
    _style = value;
    _line = null;
    markNeedsLayout();
  }

  TextScaler _textScaler;
  set textScaler(TextScaler value) {
    if (value == _textScaler) return;
    _textScaler = value;
    _line = null;
    markNeedsLayout();
  }

  /// The line's height and its baseline from the top.
  ({double height, double baseline})? _line;

  ({double height, double baseline}) get _metrics => _line ??= () {
    final painter = TextPainter(
      text: TextSpan(text: ' ', style: _style),
      textDirection: TextDirection.ltr,
      textScaler: _textScaler,
    )..layout();
    final line = (
      height: painter.height,
      baseline: painter.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      ),
    );
    painter.dispose();
    return line;
  }();

  double _baselineFor(double height) =>
      _metrics.baseline - _metrics.height / 2 + height / 2;

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      _baselineFor(size.height);

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) => _baselineFor(getDryLayout(constraints).height);
}
