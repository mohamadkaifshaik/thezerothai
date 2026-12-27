import 'dart:math' as math;

import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/format/view_count.dart';

/// The views of each day as one line, its best day named. [dates] and [values]
/// are oldest first, today last. One stop for a screen reader: the total, the
/// busiest day and today.
class InsightsChart extends StatelessWidget {
  const InsightsChart({
    super.key,
    required this.dates,
    required this.values,
    required this.height,
  });

  final List<DateTime?> dates;
  final List<int> values;
  final double height;

  /// "Views per day over 28 days: 1.2K views. Most on Tuesday 10, 140 views.
  /// Today, 35 views."
  static String semanticsLabel(
    List<DateTime?> dates,
    List<int> values,
    DateFormat weekday,
  ) {
    if (values.isEmpty) return 'Views per day: no days';
    final total = values.fold(0, (sum, value) => sum + value);
    final peak = _peakOf(values);
    final parts = [
      'Views per day over ${values.length} '
          '${values.length == 1 ? 'day' : 'days'}: ${viewsSemanticsLabel(total)}.',
    ];
    final peakDate = dates[peak];
    if (values[peak] > 0 && peakDate != null) {
      parts.add(
        'Most on ${weekday.format(peakDate)} ${peakDate.day}, '
        '${viewsSemanticsLabel(values[peak])}.',
      );
    }
    parts.add('Today, ${viewsSemanticsLabel(values.last)}.');
    return parts.join(' ');
  }

  static int _peakOf(List<int> values) {
    var peak = 0;
    for (final (i, value) in values.indexed) {
      if (value > values[peak]) peak = i;
    }
    return peak;
  }

  /// The top of the scale: three equal steps of a round number that hold
  /// [peak] (840 -> 900, 35 -> 60).
  static int scaleTop(int peak) {
    if (peak <= 3) return 3;
    final step = peak / 3;
    final unit = math.pow(10, (math.log(step) / math.ln10).floor()).toInt();
    for (final m in const [1, 2, 3, 5, 10]) {
      if (m * unit >= step) return 3 * m * unit;
    }
    return 30 * unit;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final locale = Localizations.localeOf(context).toString();
    // The labels grow with the text, up to where they still fit the plot.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6);
    return Semantics(
      container: true,
      label: semanticsLabel(dates, values, DateFormat.EEEE(locale)),
      excludeSemantics: true,
      child: SizedBox(
        height: height * math.max(1, scaler.scale(1) * .85),
        width: double.infinity,
        child: CustomPaint(
          painter: _ChartPainter(
            dates: dates,
            values: values,
            peak: values.isEmpty ? 0 : _peakOf(values),
            line: colors.accentText,
            grid: colors.hairline,
            guide: colors.uiBorder,
            card: theme.colorScheme.surfaceContainer,
            tag: colors.strongPillFill,
            onTag: colors.strongPillLabel,
            label: theme.textTheme.labelSmall!.copyWith(
              fontSize: AppFontSize.caption,
              fontWeight: AppTypeTokens.weightMedium,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            scaler: scaler,
            day: DateFormat.MMMd(locale),
            peakDay: DateFormat.MMMEd(locale),
            direction: Directionality.of(context),
          ),
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.dates,
    required this.values,
    required this.peak,
    required this.line,
    required this.grid,
    required this.guide,
    required this.card,
    required this.tag,
    required this.onTag,
    required this.label,
    required this.scaler,
    required this.day,
    required this.peakDay,
    required this.direction,
  });

  final List<DateTime?> dates;
  final List<int> values;
  final int peak;
  final Color line;
  final Color grid;
  final Color guide;
  final Color card;
  final Color tag;
  final Color onTag;
  final TextStyle label;
  final TextScaler scaler;
  final DateFormat day;
  final DateFormat peakDay;
  final TextDirection direction;

  TextPainter _text(String text, [TextStyle? style]) => TextPainter(
    text: TextSpan(text: text, style: style ?? label),
    textDirection: direction,
    textScaler: scaler,
    maxLines: 1,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final top = InsightsChart.scaleTop(values[peak]);
    final marks = [
      for (var i = 0; i <= 3; i++) _text(formatCompactCount(top * i ~/ 3)),
    ];
    final axis = marks.map((m) => m.width).reduce(math.max) + 10;
    final foot = marks.first.height + 8;
    const head = 10.0;
    final plot = Rect.fromLTRB(axis, head, size.width - 6, size.height - foot);

    double y(num value) => plot.bottom - value / top * plot.height;
    double x(int i) => values.length == 1
        ? plot.center.dx
        : plot.left + 8 + i * (plot.width - 8) / (values.length - 1);

    final hair = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final (i, mark) in marks.indexed) {
      final at = y(top * i / 3);
      canvas.drawLine(Offset(plot.left, at), Offset(size.width, at), hair);
      mark.paint(canvas, Offset(0, at - mark.height / 2));
    }

    // The first day, today and two between, as many as fit.
    final last = values.length - 1;
    var from = double.negativeInfinity;
    final ends = dates[last] == null ? null : _text(day.format(dates[last]!));
    for (final i in {0, (last / 3).round(), (last * 2 / 3).round(), last}) {
      final date = dates[i];
      if (date == null) continue;
      final text = i == last ? ends! : _text(day.format(date));
      final left = i == last && last > 0
          ? size.width - text.width
          : (x(i) - (i == 0 ? 0 : text.width / 2));
      final clear =
          i == last || left + text.width + 8 < size.width - (ends?.width ?? 0);
      if (left < from || !clear) continue;
      text.paint(canvas, Offset(left, size.height - text.height));
      from = left + text.width + 8;
    }

    final points = [
      for (final (i, value) in values.indexed) Offset(x(i), y(value)),
    ];
    final best = points[peak];
    final named = values[peak] > 0;
    if (named) {
      final dash = Paint()
        ..color = guide
        ..strokeWidth = 1;
      for (var at = plot.top; at < plot.bottom; at += 7) {
        canvas.drawLine(
          Offset(best.dx, at),
          Offset(best.dx, math.min(at + 3, plot.bottom)),
          dash,
        );
      }
    }
    canvas.drawPath(
      Path()..addPolygon(points, false),
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    if (!named) return;
    canvas
      ..drawCircle(best, 7, Paint()..color = card)
      ..drawCircle(best, 5, Paint()..color = line);

    final date = dates[peak];
    final when = _text(
      date == null ? '' : peakDay.format(date),
      label.copyWith(color: onTag),
    );
    final count = values[peak];
    final many = _text(
      '${formatCompactCount(count)} ${count == 1 ? 'view' : 'views'}',
      label.copyWith(
        fontSize: AppFontSize.label,
        fontWeight: AppTypeTokens.weightUi,
        color: onTag,
      ),
    );
    final width = math.max(when.width, many.width) + 24;
    final height = when.height + many.height + 14;
    // Before the point where there is room, else after it.
    final left = best.dx - 14 - width >= plot.left
        ? best.dx - 14 - width
        : math.min(best.dx + 14, size.width - width);
    final box = Rect.fromLTWH(
      left,
      math.min(best.dy + 8, plot.bottom - height),
      width,
      height,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(10)),
      Paint()..color = tag,
    );
    when.paint(canvas, box.topLeft + const Offset(12, 7));
    many.paint(canvas, box.topLeft + Offset(12, 7 + when.height));
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.values != values ||
      old.dates != dates ||
      old.line != line ||
      old.card != card ||
      old.tag != tag ||
      old.label != label ||
      old.scaler != scaler ||
      old.direction != direction;
}
