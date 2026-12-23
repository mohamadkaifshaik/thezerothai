import 'dart:convert';
import 'dart:ui' show Rect;

import 'package:share_plus/share_plus.dart';

/// Hands a calendar file to the device: the share sheet, where the calendar
/// apps are, or a download in a browser without one. [anchor] places the
/// sheet on iPad and macOS.
typedef ShareCalendarFile = Future<void> Function(
  String file, {
  required String name,
  Rect? anchor,
});

Future<void> shareCalendarFile(
  String file, {
  required String name,
  Rect? anchor,
}) => SharePlus.instance.share(
  ShareParams(
    files: [XFile.fromData(utf8.encode(file), mimeType: 'text/calendar')],
    fileNameOverrides: [name],
    sharePositionOrigin: anchor,
    mailToFallbackEnabled: false,
  ),
);
