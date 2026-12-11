import 'dart:convert';
import 'dart:io';

import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// The browser and installed web app paint the phone status bar from
/// `web/manifest.json` and the `theme-color` meta tags. They must match the
/// app background, never Flutter's template blue (#0175C2).
String _hex(Color c) {
  final rgb = c.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

void main() {
  final light = _hex(AppPalette.pearl);
  final dark = _hex(AppPalette.darkSurface);

  test('the manifest: light status bar, navy launch splash', () {
    final manifest = jsonDecode(
      File('web/manifest.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect((manifest['theme_color'] as String).toUpperCase(), light);
    // The installed app's launch splash is Deep Navy, like index.html's
    // launch screen and the Flutter splash after it (no colour flash).
    expect(
      (manifest['background_color'] as String).toUpperCase(),
      _hex(AppPalette.navy),
    );
  });

  test('index.html sets a theme colour per colour scheme', () {
    final html = File('web/index.html').readAsStringSync();
    final tags = RegExp(r'<meta name="theme-color"[^>]*>')
        .allMatches(html)
        .map((m) => m.group(0)!)
        .toList();
    expect(tags, hasLength(2));
    final byScheme = {
      for (final tag in tags)
        RegExp(r'prefers-color-scheme: (\w+)')
            .firstMatch(tag)!
            .group(1)!: RegExp(r'content="(#[0-9A-Fa-f]{6})"')
            .firstMatch(tag)!
            .group(1)!
            .toUpperCase(),
    };
    expect(byScheme, {'light': light, 'dark': dark});
  });

  test('no web file keeps the template blue', () {
    for (final path in ['web/manifest.json', 'web/index.html']) {
      expect(
        File(path).readAsStringSync().toUpperCase(),
        isNot(contains('#0175C2')),
        reason: path,
      );
    }
  });

  test('iOS standalone status bar is translucent and the page covers it', () {
    final html = File('web/index.html').readAsStringSync();
    expect(
      html,
      contains(
        '<meta name="apple-mobile-web-app-status-bar-style" '
        'content="black-translucent">',
      ),
    );
    final viewport = RegExp(r'<meta name="viewport"[^>]*>').firstMatch(html);
    expect(viewport, isNotNull);
    // Without viewport-fit=cover the engine reports no safe-area insets and
    // content would sit under the translucent status bar.
    expect(viewport!.group(0), contains('viewport-fit=cover'));
  });
}
