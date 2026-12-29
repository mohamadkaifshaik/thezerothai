import 'dart:math' as math;

import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/format/ordinal.dart';
import '../../domain/ranking_models.dart';

/// Calendar days keep consecutive Mondays seven days apart across DST.
@visibleForTesting
int rankedDaysBetween(DateTime first, DateTime last) => DateTime.utc(
  last.year,
  last.month,
  last.day,
).difference(DateTime.utc(first.year, first.month, first.day)).inDays;

/// Ranked weeks in calendar order, with breaks for missing placements.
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
    final locale = Localizations.localeOf(context).toString();
    final date = DateFormat.yMMMd(locale);
    final places = [
      for (final w in weeks)
        '${date.format(w.monday)}, ${formatOrdinal(w.rank)}',
    ];
    return Semantics(
      container: true,
      image: true,
      label: 'Ranked weeks. ${places.join('. ')}',
      child: CustomPaint(
        size: Size(double.infinity, 120 + 2 * scaler.scale(18)),
        painter: _HistoryPainter(
          weeks: weeks,
          day: weeks.first.monday.year == weeks.last.monday.year
              ? DateFormat.MMMd(locale)
              : date,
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

    final days = [
      for (final w in weeks) rankedDaysBetween(weeks.first.monday, w.monday),
    ];
    final scale =
        math.max(0.0, size.width - left - 48) / math.max(1, days.last);
    final points = [
      for (final (i, w) in weeks.indexed)
        Offset(x(left + 20 + days[i] * scale), y(w.rank)),
    ];
    final stroke = Paint()
      ..color = line
      ..strokeWidth = 2;
    for (var i = 1; i < points.length; i++) {
      if (days[i] - days[i - 1] == 7) {
        canvas.drawLine(points[i - 1], points[i], stroke);
      }
    }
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
    double? previous;
    for (var i = weeks.length - 1; i >= 0; i--) {
      final text = dates[i];
      final start = (points[i].dx - text.width / 2)
          .clamp(0.0, math.max(0.0, size.width - text.width))
          .toDouble();
      final end = start + text.width;
      if (previous != null &&
          (rtl ? start < previous + 10 : end > previous - 10)) {
        continue;
      }
      text.paint(canvas, Offset(start, size.height - scaler.scale(16)));
      previous = rtl ? end : start;
    }
  }

  @override
  bool shouldRepaint(_HistoryPainter old) =>
      old.weeks != weeks ||
      old.line != line ||
      old.day.locale != day.locale ||
      old.scaler != scaler ||
      old.rtl != rtl;
}
