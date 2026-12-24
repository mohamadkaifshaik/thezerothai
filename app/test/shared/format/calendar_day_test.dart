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

  test('the heading of a day of coming things', () {
    String at(int year, int month, int day) =>
        formatDayHeading(DateTime(year, month, day, 6), now);
    expect(at(2026, 12, 23), 'Today, Dec 23');
    expect(at(2026, 12, 24), 'Tomorrow, Dec 24');
    expect(at(2027, 1, 1), 'Fri, Jan 1');
    expect(at(2027, 12, 1), 'Wed, Dec 1, 2027');
    expect(at(2026, 12, 1), 'Tue, Dec 1, 2026');
  });

  test('a wire time in UTC is shown in the device zone', () {
    final local = DateTime(2026, 12, 4, 12);
    expect(formatDay(local.toUtc()), formatDay(local));
  });

  test('a past day is Today, Yesterday, then its date', () {
    final now = DateTime(DateTime.now().year, 6, 15, 0, 30);
    expect(formatPastDay(now, now), 'Today');
    // Half an hour ago is another day.
    expect(
      formatPastDay(now.subtract(const Duration(hours: 1)), now),
      'Yesterday',
    );
    expect(formatPastDay(now.subtract(const Duration(days: 2)), now), 'Jun 13');
    expect(
      formatPastDay(DateTime(now.year - 1, 6, 15), now),
      'Jun 15, ${now.year - 1}',
    );
  });
}
