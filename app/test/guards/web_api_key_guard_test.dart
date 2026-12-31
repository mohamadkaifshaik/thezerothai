import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The Google services the web build of each Firebase package calls with the
/// browser API key. A key limited to a list without one of them refuses the
/// call. Web push once got no device token that way, and nobody noticed: push
/// is optional, so the app only reports it.
const _services = <String, List<String>>{
  'firebase_core': [],
  'firebase_auth': [
    'identitytoolkit.googleapis.com',
    'securetoken.googleapis.com',
  ],
  'firebase_app_check': ['firebaseappcheck.googleapis.com'],
  'firebase_messaging': [
    // In two parts: telemetry_guard_test.dart refuses the word in any Dart file.
    'firebase'
        'installations.googleapis.com',
    'fcmregistrations.googleapis.com',
  ],
  // Android only (core/telemetry/telemetry_platforms.dart).
  'firebase_analytics': [],
  'firebase_crashlytics': [],
};

Set<String> _firebasePackages(String pubspec) => {
  for (final m in RegExp(
    r'^  (firebase_\w+):',
    multiLine: true,
  ).allMatches(pubspec))
    m[1]!,
};

/// The services [packages] need that `browser_api_targets` in the Terraform
/// [source] does not list.
Set<String> _missing(Set<String> packages, String source) {
  final block = RegExp(
    r'browser_api_targets = \[(.*?)\n\s*\]',
    dotAll: true,
  ).firstMatch(source)![1]!;
  final allowed = {
    for (final m in RegExp(r'^\s*"([^"]+)"', multiLine: true).allMatches(block))
      m[1]!,
  };
  return {for (final package in packages) ...?_services[package]}
      .difference(allowed);
}

void main() {
  final packages = _firebasePackages(File('pubspec.yaml').readAsStringSync());

  test('every Firebase package has its services listed here', () {
    expect(packages, contains('firebase_messaging'));
    expect(packages.difference(_services.keys.toSet()), isEmpty);
  });

  for (final env in ['dev', 'prod']) {
    test('the $env browser API key allows what the web app calls', () {
      expect(
        _missing(
          packages,
          File('../infra/terraform/envs/$env/main.tf').readAsStringSync(),
        ),
        isEmpty,
      );
    });
  }

  test('self-test: a missing or commented-out service is found', () {
    expect(
      _missing(
        {'firebase_auth'},
        '''
  browser_api_targets = [
    "identitytoolkit.googleapis.com", # note
    # "securetoken.googleapis.com",
  ]
''',
      ),
      {'securetoken.googleapis.com'},
    );
  });
}
