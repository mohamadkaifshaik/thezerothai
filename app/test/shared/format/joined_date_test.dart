import 'package:dzeroth/shared/format/joined_date.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as pb;

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  // Mid-month noon UTC: the same month in every time zone.
  final march = DateTime.utc(2026, 3, 15, 12);

  test('formatJoinedMonth: the month and the year', () {
    expect(formatJoinedMonth(pb.Timestamp.fromDateTime(march)), 'Mar 2026');
  });

  test('formatJoinedMonth: follows the intl locale', () {
    Intl.withLocale('es', () {
      expect(formatJoinedMonth(pb.Timestamp.fromDateTime(march)), 'mar 2026');
    });
  });
}
