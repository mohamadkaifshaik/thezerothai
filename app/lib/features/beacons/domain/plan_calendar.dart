import 'dart:convert';

import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;

/// [plan] as an iCalendar file (RFC 5545) with one event, for the calendar
/// the person uses. It holds what the plan page shows and [url], its link; no
/// person is named.
String planCalendarFile(pb.Beacon plan, {String? url, DateTime? now}) {
  final start = plan.startAt.toDateTime().toUtc();
  final description = [
    if (plan.details.isNotEmpty) plan.details,
    ?url,
  ].join('\n\n');
  return [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//DZEROTH//Plans//EN',
    'BEGIN:VEVENT',
    'UID:plan-${plan.beaconId}@dzeroth',
    'DTSTAMP:${_time((now ?? DateTime.now()).toUtc())}',
    'DTSTART:${_time(start)}',
    'DTEND:${_time(start.add(Duration(minutes: plan.durationMinutes)))}',
    'SUMMARY:${_text(plan.title)}',
    if (plan.venue.isNotEmpty) 'LOCATION:${_text(plan.venue)}',
    if (description.isNotEmpty) 'DESCRIPTION:${_text(description)}',
    if (url != null) 'URL:$url',
    'END:VEVENT',
    'END:VCALENDAR',
  ].map((line) => '${_fold(line)}\r\n').join();
}

/// `20990605T093000Z`.
String _time(DateTime utc) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${utc.year}${two(utc.month)}${two(utc.day)}'
      'T${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
}

/// [text] as a value: a break, a comma, a semicolon and a backslash mean
/// something in the file.
String _text(String text) => text
    .replaceAll(r'\', r'\\')
    .replaceAll(RegExp(r'\r\n|\r|\n'), r'\n')
    .replaceAll(',', r'\,')
    .replaceAll(';', r'\;');

/// [line] in pieces of at most 75 bytes, the later ones after a space.
String _fold(String line) {
  final out = StringBuffer();
  var width = 0;
  for (final rune in line.runes) {
    final char = String.fromCharCode(rune);
    final bytes = utf8.encode(char).length;
    if (width + bytes > 75) {
      out.write('\r\n ');
      width = 1;
    }
    out.write(char);
    width += bytes;
  }
  return out.toString();
}
