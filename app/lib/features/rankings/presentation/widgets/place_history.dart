import 'dart:math' as math;

import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/format/ordinal.dart';
import '../../domain/ranking_models.dart';

/// The place of each past week as one line, first at the top.
class PlaceHistory extends StatelessWidget {
  const PlaceHistory({super.key, required this.weeks});

  /// Two or more, oldest first.
  final List<WeekPlace> weeks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final small = theme.textTheme.bodySmall!.copyWith(
      fontSize: AppFontSize.caption,
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Semantics(
      container: true,
      image: true,
      label:
          'Place over ${weeks.length} weeks: '
          '${[for (final w in weeks) formatOrdinal(w.rank)].join(', ')}',
      child: CustomPaint(
        size: Size(double.infinity, 120 + 2 * scaler.scale(18)),
        painter: _HistoryPainter(
          weeks: weeks,
          day: DateFormat.MMMd(Localizations.localeOf(context).toString()),
          scaler: scaler,
          axis: small,
          last: small.copyWith(
            fontSize: AppFontSize.label,
            fontWeight: AppTypeTokens.weightUi,
            color: theme.colorScheme.onSurface,
          ),
          line: context.appColors.accentText,
          grid: theme.colorScheme.outlineVariant,
          rtl: Directionality.of(context) == TextDirection.rtl,
        ),
      ),
    );
  }
}

class _HistoryPainter extends CustomPainter {
  _HistoryPainter({
    required this.weeks,
    required this.day,
    required this.scaler,
    required this.axis,
    required this.last,
    required this.line,
    required this.grid,
    required this.rtl,
  });

  final List<WeekPlace> weeks;
  final DateFormat day;
  final TextScaler scaler;
  final TextStyle axis;
  final TextStyle last;
  final Color line;
  final Color grid;
  final bool rtl;

  TextPainter _text(String text, TextStyle style) => TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final worst = math.max(weeks.fold(1, (m, w) => math.max(m, w.rank)), 5);
    final ticks = {1, (worst + 1) ~/ 2, worst};
    final names = {for (final t in ticks) t: _text('$t', axis)};
    final left = names.values.fold(0.0, (m, t) => math.max(m, t.width)) + 14;
    final footer = scaler.scale(18) + 8;
    const top = 16.0;
    final bottom = size.height - footer - scaler.scale(18);
    // Time runs with the reading direction; the axis is on its start.
    double x(double at) => rtl ? size.width - at : at;
    double y(int rank) => top + (rank - 1) * (bottom - top) / (worst - 1);

    final rule = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final MapEntry(key: rank, value: name) in names.entries) {
      canvas.drawLine(
        Offset(x(left), y(rank)),
        Offset(x(size.width), y(rank)),
        rule,
      );
      name.paint(
        canvas,
        Offset(rtl ? size.width - name.width : 0, y(rank) - name.height / 2),
      );
    }

    final step = (size.width - left - 48) / (weeks.length - 1);
    final points = [
      for (final (i, w) in weeks.indexed)
        Offset(x(left + 20 + i * step), y(w.rank)),
    ];
    canvas.drawPath(
      Path()..addPolygon(points, false),
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    for (final (i, p) in points.indexed) {
      canvas.drawCircle(
        p,
        i == points.length - 1 ? 6 : 4.5,
        Paint()..color = line,
      );
    }
    void centred(TextPainter text, double at, double dy) => text.paint(
      canvas,
      Offset(
        (at - text.width / 2).clamp(0, math.max(0, size.width - text.width)),
        dy,
      ),
    );
    centred(
      _text(formatOrdinal(weeks.last.rank), last),
      points.last.dx,
      points.last.dy + 9,
    );
    // As many dates as fit, always the last one.
    final dates = [for (final w in weeks) _text(day.format(w.monday), axis)];
    final widest = dates.fold(0.0, (m, t) => math.max(m, t.width)) + 10;
    final every = math.max(1, (widest / step).ceil());
    for (var i = weeks.length - 1; i >= 0; i -= every) {
      centred(dates[i], points[i].dx, size.height - scaler.scale(16));
    }
  }

  @override
  bool shouldRepaint(_HistoryPainter old) =>
      old.weeks != weeks ||
      old.line != line ||
      old.scaler != scaler ||
      old.rtl != rtl;
}
