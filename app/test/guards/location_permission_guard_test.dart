// guards: Location is place-based. The user picks an area from the catalogue;
// the app never reads the device position (location audit Phase D, design
// 2026-11-15). So no Android manifest declares a location permission, the iOS
// plist has no location usage string, and no location or geolocation package
// is in the build. Each check is also proven on synthetic input first, so it
// cannot pass because its pattern stopped matching.
//
// A plugin can add a permission to the merged Android manifest even when the
// source manifests have none; the pubspec.lock check covers that by keeping
// such plugins out of the build altogether.
//
// Run from app/ (as `flutter test` does).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'telemetry_scan.dart';

const _locationPermissions = [
  'android.permission.ACCESS_FINE_LOCATION',
  'android.permission.ACCESS_COARSE_LOCATION',
  'android.permission.ACCESS_BACKGROUND_LOCATION',
  'android.permission.ACCESS_MEDIA_LOCATION',
];

/// `<uses-permission>` tags (comments ignored) that grant a location
/// permission, that is, name one and do not remove it.
List<String> locationPermissionTags(String manifest) => [
  for (final m in RegExp(
    r'<uses-permission[^>]*>',
  ).allMatches(stripXmlComments(manifest)))
    if (_locationPermissions.any((p) => m.group(0)!.contains('"$p"')) &&
        !m.group(0)!.contains('tools:node="remove"'))
      m.group(0)!,
];

/// Info.plist keys (comments ignored) that ask iOS for the device position.
List<String> locationUsageKeys(String plist) => [
  for (final m in RegExp(
    r'<key>(NSLocation[A-Za-z]*)</key>',
  ).allMatches(stripXmlComments(plist)))
    m.group(1)!,
];

/// Package names in a pubspec.lock that read the device position.
List<String> locationPackages(String lock) => [
  for (final m in RegExp(
    r'^  ([a-z0-9_]+):\s*$',
    multiLine: true,
  ).allMatches(lock))
    if (RegExp(
      r'(^|_)(geolocator|geolocation|location|geocoding|gps)(_|$)',
    ).hasMatch(m.group(1)!))
      m.group(1)!,
];

String _read(String path) => File(path).readAsStringSync();

void main() {
  group('scanners', () {
    test('find location permissions and ignore comments and removals', () {
      const fine =
          '<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>';
      expect(locationPermissionTags(fine), hasLength(1));
      expect(
        locationPermissionTags(
          '<uses-permission android:name="android.permission.ACCESS_BACKGROUND_LOCATION" />',
        ),
        hasLength(1),
      );
      expect(locationPermissionTags('<!-- $fine -->'), isEmpty);
      expect(
        locationPermissionTags(
          '<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" tools:node="remove"/>',
        ),
        isEmpty,
      );
      expect(
        locationPermissionTags(
          '<uses-permission android:name="android.permission.INTERNET"/>',
        ),
        isEmpty,
      );
    });

    test('find iOS location usage keys and ignore comments', () {
      const key =
          '<key>NSLocationWhenInUseUsageDescription</key><string>x</string>';
      expect(locationUsageKeys(key), ['NSLocationWhenInUseUsageDescription']);
      expect(locationUsageKeys('<!-- $key -->'), isEmpty);
      expect(
        locationUsageKeys('<key>NSCameraUsageDescription</key>'),
        isEmpty,
      );
    });

    test('find location packages in a lockfile', () {
      const lock = '''
packages:
  geolocator:
    dependency: "direct main"
  location:
    dependency: "direct main"
  geocoding_platform_interface:
    dependency: transitive
  flutter_bloc:
    dependency: "direct main"
  relocation_tools:
    dependency: transitive
''';
      expect(locationPackages(lock), [
        'geolocator',
        'location',
        'geocoding_platform_interface',
      ]);
    });
  });

  group('app', () {
    test('no Android manifest grants a location permission', () {
      for (final variant in ['main', 'debug', 'profile']) {
        final path = 'android/app/src/$variant/AndroidManifest.xml';
        if (!File(path).existsSync()) continue;
        expect(locationPermissionTags(_read(path)), isEmpty, reason: path);
      }
      expect(
        File('android/app/src/main/AndroidManifest.xml').existsSync(),
        isTrue,
      );
    });

    test('the iOS plist asks for no location', () {
      expect(locationUsageKeys(_read('ios/Runner/Info.plist')), isEmpty);
    });

    test('no location package is in the build', () {
      expect(locationPackages(_read('pubspec.lock')), isEmpty);
    });
  });
}
