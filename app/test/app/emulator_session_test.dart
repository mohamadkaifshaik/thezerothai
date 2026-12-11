import 'package:dzeroth/app/emulator_session.dart';
import 'package:flutter_test/flutter_test.dart';

/// Emulator web builds forget a saved sign-in before Firebase starts, so the
/// start-up check never reaches the real Identity Toolkit (roadmap P2-4, B5).
void main() {
  test("keeps the session only on FlutterFire's own debug reload path", () {
    expect(
      forgetsEmulatorSession(
        debug: true,
        host: 'localhost',
        savedOrigin: 'http://127.0.0.1:9099',
      ),
      isFalse,
    );
  });

  test('forgets it everywhere else', () {
    for (final (debug, host, origin) in const [
      // Profile build: FlutterFire does not switch before the check.
      (false, 'localhost', 'http://127.0.0.1:9099'),
      // First load of the tab: no origin stored yet.
      (true, 'localhost', null),
      // Not "localhost": FlutterFire skips its reload path.
      (true, '127.0.0.1', 'http://127.0.0.1:9099'),
      (false, '192.168.1.20', null),
    ]) {
      expect(
        forgetsEmulatorSession(debug: debug, host: host, savedOrigin: origin),
        isTrue,
        reason: '$debug $host $origin',
      );
    }
  });

  test("matches FlutterFire's sessionStorage key", () {
    expect(
      flutterFireEmulatorOriginKey('demo-dzeroth-local'),
      'demo-dzeroth-local-firebaseEmulatorOrigin',
    );
  });

  test('is a no-op off the web', () async {
    await forgetSavedEmulatorSession('demo-dzeroth-local');
  });
}
