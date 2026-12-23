import 'package:dzeroth/features/beacons/domain/plan_day.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The week of Monday 2 March 2020; a clock of its own, never the real one.
  DateTime at(int day, [int hour = 15]) => DateTime(2020, 3, day, hour);

  test('any day has no ends', () {
    expect(PlanDay.any.window(at(4)), (from: null, before: null));
  });

  test('today ends at midnight', () {
    expect(PlanDay.today.window(at(4, 23)), (from: null, before: at(5, 0)));
    expect(PlanDay.today.holds(at(4, 23), at(4)), isTrue);
    expect(PlanDay.today.holds(at(5, 0), at(4)), isFalse);
  });

  test('this weekend is Saturday and Sunday, or what is left of them', () {
    expect(PlanDay.weekend.window(at(4)), (from: at(7, 0), before: at(9, 0)));
    expect(PlanDay.weekend.window(at(6)), (from: at(7, 0), before: at(9, 0)));
    expect(PlanDay.weekend.window(at(7)), (from: null, before: at(9, 0)));
    expect(PlanDay.weekend.window(at(8)), (from: null, before: at(9, 0)));
    expect(PlanDay.weekend.holds(at(6, 23), at(4)), isFalse);
    expect(PlanDay.weekend.holds(at(8, 23), at(4)), isTrue);
    expect(PlanDay.weekend.holds(at(9, 0), at(4)), isFalse);
  });

  test('next week is the coming Monday to Sunday, on every day', () {
    for (var day = 2; day <= 8; day++) {
      expect(PlanDay.nextWeek.window(at(day)), (
        from: at(9, 0),
        before: at(16, 0),
      ), reason: 'on March $day');
    }
  });
}
