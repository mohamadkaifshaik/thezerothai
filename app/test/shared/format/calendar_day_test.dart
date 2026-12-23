import 'package:dzeroth/shared/format/calendar_day.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 23, 18);

  test('a day, with its year or its weekday', () {
    final at = DateTime(2026, 12, 4, 9, 30);
    expect(formatDay(at), 'Dec 4');
    expect(formatFullDay(at), 'Dec 4, 2026');
    expect(formatWeekday(at), 'Fri, Dec 4');
  });

  test('the year shows only when it is not the current one', () {
    expect(formatDayNear(DateTime(2026, 1, 2), now), 'Jan 2');
    expect(formatDayNear(DateTime(2025, 12, 31), now), 'Dec 31, 2025');
  });

  test('today reads as a time, any other day as a date', () {
    expect(
      formatTodayOrDay(DateTime(2026, 12, 23, 15, 5), now),
      // The locale data puts a narrow no-break space before PM.
      'Today, 3:05\u202fPM',
    );
    expect(formatTodayOrDay(DateTime(2026, 12, 22, 23, 59), now), 'Dec 22');
  });

  test('a wire time in UTC is shown in the device zone', () {
    final local = DateTime(2026, 12, 4, 12);
    expect(formatDay(local.toUtc()), formatDay(local));
  });
}
