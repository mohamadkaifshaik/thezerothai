import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Before its first frame the web app needs its script, and then the font
/// manifest, and then the fonts, each asked for after the one before arrived.
/// `web/index.html` asks for all of them at once: 0.6 s of 7.2 on a phone's
/// connection. This keeps its list in step with the fonts of pubspec.yaml.
void main() {
  test('index.html preloads what the first frame waits for', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final fonts = [
      for (final m in RegExp(
        r'^\s*- asset: (\S+)\s*$',
        multiLine: true,
      ).allMatches(pubspec))
        'assets/${m[1]}',
    ];
    expect(fonts, isNotEmpty);

    final html = File('web/index.html').readAsStringSync();
    final preloaded = {
      for (final m in RegExp(
        r'<link rel="preload" as="(\w+)"( crossorigin)? href="([^"]+)">',
      ).allMatches(html))
        m[3]!: (as: m[1], crossorigin: m[2] != null),
    };
    // As the engine asks for them, or the browser fetches them twice.
    expect(preloaded, {
      'main.dart.js': (as: 'script', crossorigin: false),
      for (final path in [
        'assets/FontManifest.json',
        'assets/fonts/MaterialIcons-Regular.otf',
        ...fonts,
      ])
        path: (as: 'fetch', crossorigin: true),
    });
    expect(
      html.indexOf('rel="preload"'),
      greaterThan(html.indexOf('<base ')),
      reason: 'the paths are relative to the base',
    );
  });

  test('a new release never runs with parts of the one before', () {
    // The parts keep their names from release to release, so a browser must
    // ask each time whether the one it has is still the right one.
    final hosting =
        (jsonDecode(File('../firebase.json').readAsStringSync())
                as Map<String, dynamic>)['hosting']
            as Map<String, dynamic>;
    final headers = {
      for (final rule in (hosting['headers'] as List).cast<Map>())
        rule['source']: rule['headers'],
    };
    expect(headers['/*.part.js'], headers['/main.dart.js']);
    expect(headers['/*.part.js'], isNotNull);
  });
}
