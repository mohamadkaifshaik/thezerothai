import 'dart:convert';

import 'package:dzeroth/features/beacons/domain/plan_calendar.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/beacons_fixtures.dart';

/// The lines of the file, folded ones joined again.
List<String> _lines(String file) =>
    file.replaceAll('\r\n ', '').trimRight().split('\r\n');

void main() {
  final start = DateTime.utc(2099, 6, 5, 9, 30);
  final now = DateTime.utc(2099, 6, 1, 8);

  test('one event with the title, time, place, details and the link', () {
    final file = planCalendarFile(
      beaconView(
        startAt: start,
        id: '42',
        title: 'Sunrise walk',
        venue: 'Cubbon Park, main gate',
        details: 'Easy pace; coffee after.',
      ).beacon,
      url: 'https://example.test/plans/42',
      now: now,
    );
    expect(_lines(file), [
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//DZEROTH//Plans//EN',
      'BEGIN:VEVENT',
      'UID:plan-42@dzeroth',
      'DTSTAMP:20990601T080000Z',
      'DTSTART:20990605T093000Z',
      'DTEND:20990605T103000Z',
      'SUMMARY:Sunrise walk',
      r'LOCATION:Cubbon Park\, main gate',
      r'DESCRIPTION:Easy pace\; coffee after.\n\nhttps://example.test/plans/42',
      'URL:https://example.test/plans/42',
      'END:VEVENT',
      'END:VCALENDAR',
    ]);
  });

  test('without a link or details there is no description and no URL', () {
    final file = planCalendarFile(
      beaconView(startAt: start, title: 'Tea').beacon,
      now: now,
    );
    expect(file, isNot(contains('DESCRIPTION')));
    expect(file, isNot(contains('URL')));
  });

  test('a text cannot end its line and add one of its own', () {
    final file = planCalendarFile(
      beaconView(
        startAt: start,
        title: 'Tea\r\nATTENDEE:x',
        venue: r'a\b',
      ).beacon,
      now: now,
    );
    expect(_lines(file), contains(r'SUMMARY:Tea\nATTENDEE:x'));
    expect(_lines(file), contains(r'LOCATION:a\\b'));
  });

  test('a long line is folded at 75 bytes, never inside a character', () {
    final title = 'फ़िल्टर कॉफ़ी और स्केचिंग ☕️ ' * 6;
    final file = planCalendarFile(
      beaconView(startAt: start, title: title).beacon,
      now: now,
    );
    for (final line in file.split('\r\n')) {
      expect(utf8.encode(line).length, lessThanOrEqualTo(75));
    }
    expect(_lines(file), contains('SUMMARY:$title'));
  });
}
