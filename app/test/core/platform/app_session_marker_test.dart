import 'package:dzeroth/core/platform/app_session_marker.dart';
import 'package:flutter_test/flutter_test.dart';

/// The hosting passes only a cookie of this name on to the server, which
/// sends a reload of a shared page back into the app when it is there
/// (backend/internal/webpreview, `appSession`).
void main() {
  test('the marker names nobody and goes with the sign-out', () {
    expect(
      appSessionCookie(signedIn: true),
      '__session=app; Path=/; Max-Age=31536000; SameSite=Lax; Secure',
    );
    expect(
      appSessionCookie(signedIn: false),
      '__session=; Path=/; Max-Age=0; SameSite=Lax; Secure',
    );
  });
}
