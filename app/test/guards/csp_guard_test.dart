// CSP guard (Keys audit K-6): the web app's Content Security Policy keeps its
// hard limits, and the report-only policy that trials Trusted Types stays the
// enforced policy plus that one directive, so the two cannot drift apart (the
// FlutterFire hash check in scripts/csp reads both).
//
// Run from app/ (as `flutter test` does). The CSP lives in the repo-root
// firebase.json, i.e. ../firebase.json.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _trustedTypes = "require-trusted-types-for 'script'";

/// The headers of the catch-all `**` rule in a decoded firebase.json.
Map<String, String> _catchAllHeaders(Object? json) {
  final hosting = (json as Map)['hosting'];
  final sites = hosting is List ? hosting : [hosting];
  final out = <String, String>{};
  for (final site in sites) {
    for (final rule in ((site as Map)['headers'] as List? ?? const [])) {
      if ((rule as Map)['source'] != '**') continue;
      for (final h in rule['headers'] as List) {
        out['${(h as Map)['key']}'] = '${h['value']}';
      }
    }
  }
  return out;
}

/// The directives of [policy], by name, each with its sources.
Map<String, List<String>> _directives(String policy) {
  final out = <String, List<String>>{};
  for (final part in policy.split(';')) {
    final words = part.trim().split(RegExp(r'\s+'));
    if (words.first.isEmpty) continue;
    out[words.first.toLowerCase()] = words.skip(1).toList();
  }
  return out;
}

void main() {
  final file = File('../firebase.json');
  if (!file.existsSync()) {
    fail('guard cannot find ../firebase.json (run from app/)');
  }
  final headers = _catchAllHeaders(jsonDecode(file.readAsStringSync()));
  final enforced = headers['Content-Security-Policy'];
  final reportOnly = headers['Content-Security-Policy-Report-Only'];

  test('the parser reads directives and sources', () {
    expect(_directives("default-src 'self'; script-src 'self' a b ;"), {
      'default-src': ["'self'"],
      'script-src': ["'self'", 'a', 'b'],
    });
  });

  test('the enforced policy keeps its hard limits', () {
    expect(enforced, isNotNull, reason: 'firebase.json lost its CSP header');
    final d = _directives(enforced!);
    expect(d['object-src'], ["'none'"]);
    expect(d['base-uri'], ["'self'"]);
    expect(d['frame-ancestors'], ["'self'"]);
    expect(d['default-src'], ["'self'"]);
    final script = d['script-src'];
    expect(script, isNotNull);
    expect(script, isNot(contains("'unsafe-inline'")));
    expect(script, isNot(contains("'unsafe-eval'")));
    expect(script, isNot(contains('*')));
    expect(script, isNot(contains('https:')));
    expect(script, isNot(contains('data:')));
  });

  test('the report-only policy is the enforced one plus Trusted Types', () {
    expect(
      reportOnly,
      isNotNull,
      reason: 'the Trusted Types trial (Keys audit K-6) lost its header',
    );
    expect(reportOnly, '$enforced; $_trustedTypes');
    expect(
      _directives(enforced!).containsKey('require-trusted-types-for'),
      isFalse,
      reason:
          'move Trusted Types to the enforced policy only once the '
          'report-only trial shows no violations, and then drop the '
          'report-only header',
    );
  });
}
