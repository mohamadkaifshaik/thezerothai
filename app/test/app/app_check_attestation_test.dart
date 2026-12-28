import 'package:dzeroth/app/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

/// Which App Check provider a build uses.
void main() {
  AppCheckAttestation of({
    FirebaseEnv env = FirebaseEnv.dev,
    String token = '',
    bool debugMode = false,
    bool useEmulators = false,
    bool isWeb = false,
    String siteKey = '',
    bool fromStore = false,
  }) => resolveAppCheckAttestation(
    storeInstall: fromStore,
    firebaseEnv: env,
    debugToken: token,
    debugMode: debugMode,
    useEmulators: useEmulators,
    isWeb: isWeb,
    recaptchaSiteKey: siteKey,
  );

  test('a prod release always uses the store provider, whatever token it was '
      'built with', () {
    for (final token in ['', 'a-leaked-or-mistaken-token']) {
      expect(
        of(env: FirebaseEnv.prod, token: token),
        AppCheckAttestation.store,
      );
    }
  });

  test('a dev release is sideloaded, so the store cannot vouch for it: it '
      'uses its debug token, or none', () {
    expect(of(token: 'dev-token'), AppCheckAttestation.debug);
    expect(of(), AppCheckAttestation.off);
  });

  test('a dev build for a store testing track says so, and is attested by '
      'the store', () {
    expect(of(fromStore: true), AppCheckAttestation.store);
    expect(of(fromStore: true, token: 'dev-token'), AppCheckAttestation.store);
  });

  test('a debug build uses the debug provider', () {
    expect(of(debugMode: true), AppCheckAttestation.debug);
    expect(
      of(debugMode: true, env: FirebaseEnv.prod),
      AppCheckAttestation.debug,
    );
  });

  test('the web needs a reCAPTCHA site key', () {
    expect(of(isWeb: true), AppCheckAttestation.off);
    expect(of(isWeb: true, siteKey: 'key'), AppCheckAttestation.store);
  });

  test('a prod web release without a site key is refused, not sent out with '
      'App Check off', () {
    expect(
      () => of(isWeb: true, env: FirebaseEnv.prod),
      throwsA(isA<AppConfigError>()),
    );
    expect(
      of(isWeb: true, env: FirebaseEnv.prod, siteKey: 'key'),
      AppCheckAttestation.store,
    );
    // Someone running the prod web app from source.
    expect(
      of(isWeb: true, env: FirebaseEnv.prod, debugMode: true),
      AppCheckAttestation.off,
    );
  });

  test('the local emulators have no App Check', () {
    expect(
      of(useEmulators: true, token: 'dev-token', debugMode: true),
      AppCheckAttestation.off,
    );
  });
}
