import 'dart:io';

import 'package:dzeroth/app/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

/// Dev is served on two addresses (the Hosting default and dev.dzeroth.com).
/// Links must agree on one: a link made on one and opened on the other finds
/// nobody signed in, and Android opens the app for one of them only.
void main() {
  test('the app, the API and the deploy smokes name the same dev address', () {
    final config = File(
      '../backend/pkg/platform/config/config.go',
    ).readAsStringSync();
    expect(
      RegExp(
        r'defaultWebOrigin = "(https://[^"]*dev[^"]*)"',
      ).allMatches(config).map((m) => m[1]).toList(),
      [kDevShareOrigin],
    );
    expect(
      File('../scripts/promotion/promote-dev.sh').readAsStringSync(),
      contains('SMOKE_REFERER:-$kDevShareOrigin/'),
    );
  });
}
