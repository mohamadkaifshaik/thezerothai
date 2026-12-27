import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) =>
    File(path).readAsStringSync().replaceAll('\r\n', '\n');

/// A prod build must not register dev's web address or dev's Google sign-in
/// scheme, nor the reverse: Android before 12 stops verifying a link filter
/// when one of its hosts fails, and a shared scheme can be answered by either
/// app. The host and scheme come from the build (build.gradle.kts, ios/Flutter).
void main() {
  test('the Android manifest takes its link host from the build', () {
    final manifest = _read('android/app/src/main/AndroidManifest.xml');
    final hosts = RegExp('android:host="([^"]*)"')
        .allMatches(manifest)
        .map((m) => m[1])
        .toSet();
    expect(hosts, {r'${appLinkHost}'});
  });

  test('iOS takes its link host and sign-in scheme from the build', () {
    final entitlements = _read('ios/Runner/Runner.entitlements');
    final links = RegExp('applinks:([^<]*)')
        .allMatches(entitlements)
        .map((m) => m[1])
        .toList();
    expect(links, [r'$(APP_LINK_HOST)']);
    expect(
      RegExp(r'<string>(\$\(GOOGLE_REVERSED[^<]*)</string>')
          .allMatches(_read('ios/Runner/Info.plist'))
          .map((m) => m[1])
          .toList(),
      [r'$(GOOGLE_REVERSED_CLIENT_ID)'],
    );
  });

  test('each iOS configuration names one project throughout', () {
    for (final (file, project, host, options) in [
      (
        'Debug',
        '276998253227',
        'dzeroth-dev.web.app',
        'lib/firebase_options.dart',
      ),
      (
        'Release',
        '1053765609011',
        'dzeroth.com',
        'lib/firebase_options_prod.dart',
      ),
    ]) {
      final config = _read('ios/Flutter/$file.xcconfig');
      String value(String key) =>
          RegExp('^$key = (.*)\$', multiLine: true).firstMatch(config)![1]!;
      final client = value('GOOGLE_IOS_CLIENT_ID');
      expect(client, startsWith('$project-'), reason: file);
      expect(_read(options), contains(client), reason: file);
      expect(
        value('GOOGLE_REVERSED_CLIENT_ID'),
        client.split('.').reversed.join('.'),
        reason: file,
      );
      expect(value('APP_LINK_HOST'), host, reason: file);
    }
  });
}
