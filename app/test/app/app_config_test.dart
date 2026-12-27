import 'package:dzeroth/app/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppConfig.checkBuild', () {
    void check({
      FirebaseEnv env = FirebaseEnv.prod,
      bool release = true,
      bool emulators = false,
      String billingKey = '',
    }) => AppConfig.checkBuild(
      firebaseEnv: env,
      releaseMode: release,
      useEmulators: emulators,
      billingPublicKey: billingKey,
    );
    final refused = throwsA(isA<AppConfigError>());

    test('a prod release cannot use the emulators', () {
      expect(() => check(emulators: true), refused);
      expect(() => check(emulators: true, release: false), returnsNormally);
      expect(
        () => check(emulators: true, env: FirebaseEnv.dev),
        returnsNormally,
      );
    });

    test('a RevenueCat secret key is refused in every build', () {
      expect(
        () => check(billingKey: 'sk_abc', env: FirebaseEnv.dev, release: false),
        refused,
      );
    });

    test('the RevenueCat test store is refused in a prod release only', () {
      expect(() => check(billingKey: 'test_abc'), refused);
      expect(
        () => check(billingKey: 'test_abc', env: FirebaseEnv.dev),
        returnsNormally,
      );
    });

    test('a store key passes, and so does none', () {
      expect(() => check(billingKey: 'goog_abc'), returnsNormally);
      expect(check, returnsNormally);
    });

    test('the message never holds the key', () {
      try {
        check(billingKey: 'sk_abc');
        fail('accepted');
      } on AppConfigError catch (e) {
        expect(e.toString(), isNot(contains('sk_abc')));
      }
    });
  });

  group('AppConfig.resolveApiBaseUrl', () {
    test('an explicit dart-define always wins', () {
      expect(
        AppConfig.resolveApiBaseUrl(
          definedApiBaseUrl: 'https://example.test/api',
          releaseMode: true,
          isWeb: false,
        ),
        'https://example.test/api',
      );
      expect(
        AppConfig.resolveApiBaseUrl(
          definedApiBaseUrl: 'https://example.test/api',
          releaseMode: false,
          isWeb: true,
        ),
        'https://example.test/api',
      );
    });

    test('debug/profile builds default to the local API on :8081', () {
      // :8080 is the Firestore emulator (see Makefile) — the local API
      // itself runs on :8081.
      expect(
        AppConfig.resolveApiBaseUrl(
          definedApiBaseUrl: '',
          releaseMode: false,
          isWeb: false,
        ),
        'http://localhost:8081',
      );
      expect(
        AppConfig.resolveApiBaseUrl(
          definedApiBaseUrl: '',
          releaseMode: false,
          isWeb: true,
        ),
        'http://localhost:8081',
      );
    });

    test('release web builds default to the Firebase Hosting /api rewrite', () {
      expect(
        AppConfig.resolveApiBaseUrl(
          definedApiBaseUrl: '',
          releaseMode: true,
          isWeb: true,
        ),
        '/api',
      );
    });

    test('release mobile builds with no dart-define throw AppConfigError', () {
      expect(
        () => AppConfig.resolveApiBaseUrl(
          definedApiBaseUrl: '',
          releaseMode: true,
          isWeb: false,
        ),
        throwsA(isA<AppConfigError>()),
      );
    });
  });

  group('AppConfig.resolveApiBaseUrl validation', () {
    String? resolve(String url, {required bool release, bool web = false}) {
      try {
        return AppConfig.resolveApiBaseUrl(
          definedApiBaseUrl: url,
          releaseMode: release,
          isWeb: web,
        );
      } on AppConfigError {
        return null;
      }
    }

    const acceptedRelease = <String>[
      'https://api.dzeroth.com',
      'https://api.dzeroth.com/',
      'https://example.test/api',
      'https://api.dzeroth.com:443',
    ];
    for (final url in acceptedRelease) {
      test('release accepts $url', () {
        expect(resolve(url, release: true), url);
      });
    }

    const rejectedRelease = <String>[
      'http://api.dzeroth.com',
      'http://localhost:8081',
      'http://10.0.2.2:8081',
      'https://',
      'https:///api',
      'https://user:pw@api.dzeroth.com',
      'https://user@api.dzeroth.com',
      'https://api.dzeroth.com?x=1',
      'https://api.dzeroth.com/api?x=1',
      'https://api.dzeroth.com/#frag',
      'https://api.dzeroth.com:8443',
      'https://localhost:8443',
      'ftp://api.dzeroth.com',
      'api.dzeroth.com',
      '//evil.test/api',
      '/api',
      ' https://api.dzeroth.com',
    ];
    for (final url in rejectedRelease) {
      test('release mobile rejects "$url"', () {
        expect(resolve(url, release: true), isNull);
      });
    }

    test('release web accepts a same-origin relative path only', () {
      expect(resolve('/api', release: true, web: true), '/api');
      expect(resolve('/api/v1', release: true, web: true), '/api/v1');
      expect(resolve('//evil.test/api', release: true, web: true), isNull);
      expect(resolve('/api?x=1', release: true, web: true), isNull);
      expect(resolve('/api#x', release: true, web: true), isNull);
      expect(
        resolve('http://api.dzeroth.com', release: true, web: true),
        isNull,
      );
      expect(
        resolve('https://api.dzeroth.com', release: true, web: true),
        'https://api.dzeroth.com',
      );
    });

    const acceptedDebug = <String>[
      'http://localhost:8081',
      'http://127.0.0.1:8081',
      'http://10.0.2.2:8081',
      'https://api.dzeroth.com',
      'https://dev.example.test:8443/api',
    ];
    for (final url in acceptedDebug) {
      test('non-release accepts $url', () {
        expect(resolve(url, release: false), url);
      });
    }

    const rejectedDebug = <String>[
      'http://api.dzeroth.com',
      'http://192.168.1.5:8081',
      'http://localhost.evil.test',
      'http://user:pw@localhost:8081',
      'http://localhost:8081?x=1',
      'http://localhost:8081/#f',
      'https://user:pw@api.dzeroth.com',
      'https://api.dzeroth.com?x=1',
      'https://',
      'ftp://localhost',
    ];
    for (final url in rejectedDebug) {
      test('non-release rejects "$url"', () {
        expect(resolve(url, release: false), isNull);
      });
    }

    test('the error never echoes userinfo from the rejected value', () {
      try {
        AppConfig.resolveApiBaseUrl(
          definedApiBaseUrl: 'https://user:s3cret@api.dzeroth.com',
          releaseMode: true,
          isWeb: false,
        );
        fail('expected AppConfigError');
      } on AppConfigError catch (e) {
        expect(e.message, isNot(contains('s3cret')));
      }
    });
  });

  group('AppConfig.resolveFirebaseEnv', () {
    test('empty and "dev" map to dev', () {
      expect(AppConfig.resolveFirebaseEnv(''), FirebaseEnv.dev);
      expect(AppConfig.resolveFirebaseEnv('dev'), FirebaseEnv.dev);
    });

    test('"prod" maps to prod', () {
      expect(AppConfig.resolveFirebaseEnv('prod'), FirebaseEnv.prod);
    });

    test('anything else throws AppConfigError instead of guessing', () {
      expect(
        () => AppConfig.resolveFirebaseEnv('production'),
        throwsA(isA<AppConfigError>()),
      );
    });
  });

  group('AppConfig.fromEnvironment', () {
    test('defaults useEmulators to true and apiBaseUrl to localhost:8081 '
        'when nothing is passed (flutter test runs in non-release mode)', () {
      final config = AppConfig.fromEnvironment();

      expect(config.useEmulators, isTrue);
      expect(config.apiBaseUrl, 'http://localhost:8081');
      expect(config.firebaseEnv, FirebaseEnv.dev);
    });
  });
  group('AppConfig.resolveAuthEmulatorHost', () {
    String resolve(String defined, {bool emulators = true}) =>
        AppConfig.resolveAuthEmulatorHost(
          definedHost: defined,
          useEmulators: emulators,
        );

    test('an absent or empty define falls back to the local emulator', () {
      expect(resolve(''), '127.0.0.1:9099');
      expect(AppConfig.fromEnvironment().authEmulatorHost, '127.0.0.1:9099');
    });

    test('a well-formed host:port is kept', () {
      expect(resolve('localhost:9099'), 'localhost:9099');
      expect(resolve('10.0.2.2:9199'), '10.0.2.2:9199');
    });

    test('malformed values fail closed instead of reaching production', () {
      for (final bad in [
        ':9099',
        'localhost',
        'localhost:',
        'localhost:0',
        'localhost:70000',
        'http://localhost:9099',
        'localhost:9099/x',
        ' localhost:9099',
        'a b:9099',
      ]) {
        expect(() => resolve(bad), throwsA(isA<AppConfigError>()), reason: bad);
      }
    });

    test('is not validated when emulators are off', () {
      expect(resolve('', emulators: false), '');
    });
  });

  group('AppConfig.resolveShareOrigin', () {
    String resolve(String defined, [FirebaseEnv env = FirebaseEnv.dev]) =>
        AppConfig.resolveShareOrigin(definedOrigin: defined, firebaseEnv: env);

    test('defaults follow the Firebase env', () {
      expect(resolve('', FirebaseEnv.prod), 'https://dzeroth.com');
      expect(resolve('', FirebaseEnv.dev), 'https://dzeroth-dev.web.app');
    });

    test('an https origin override wins, one trailing slash dropped', () {
      expect(
        resolve('https://staging.example.test', FirebaseEnv.prod),
        'https://staging.example.test',
      );
      expect(
        resolve('https://example.test:8443/'),
        'https://example.test:8443',
      );
    });

    test('anything that is not a bare https origin is refused', () {
      for (final bad in [
        'http://example.test',
        'example.test',
        '//example.test',
        'https://',
        'https://example.test/app',
        'https://example.test//',
        'https://example.test?x=1',
        'https://example.test/?x=1',
        'https://example.test#top',
        'https://user:pw@example.test',
        'javascript:alert(1)',
      ]) {
        expect(() => resolve(bad), throwsA(isA<AppConfigError>()), reason: bad);
      }
    });

    test('the W2-14 probes are refused (L-4)', () {
      for (final bad in [
        // Newline, space, percent-encoded fragment, backslash.
        'https://a.com\nb',
        'https://a.com\r\nb',
        'https://dzeroth.com\n',
        'https://a b.com',
        'https://evil.com%23.dzeroth.com',
        r'https://evil.com\@dzeroth.com',
        // Trailing dot, IDN, IP literals, single label.
        'https://dzeroth.com.',
        'https://bücher.example',
        'https://münchen.de',
        'https://[::1]',
        'https://[::1]:8443',
        'https://127.0.0.1',
        'https://127.0.0.1:8443',
        'https://2130706433.1',
        'https://localhost',
        // Ports: empty, out of range, non-default on a default host.
        'https://a.com:',
        'https://a.com:0',
        'https://a.com:99999',
        'https://a.com:abc',
        'https://dzeroth.com:8443',
        'https://DZEROTH-DEV.web.app:444',
        // User info, path, query, fragment, wrong shape.
        'https://user@dzeroth.com',
        'https://dzeroth.com/x',
        'https://dzeroth.com?',
        'https://dzeroth.com#',
        'https:a.com',
        'https:///a.com',
        '//',
        '/',
        'https:',
        'https://-',
        'ftp://dzeroth.com',
      ]) {
        expect(() => resolve(bad), throwsA(isA<AppConfigError>()), reason: bad);
      }
    });

    test('an accepted origin comes back canonical (L-4)', () {
      expect(resolve('HTTPS://DZEROTH.COM'), 'https://dzeroth.com');
      expect(resolve('https://DZEROTH.COM/'), 'https://dzeroth.com');
      expect(resolve('https://dzeroth.com:443'), 'https://dzeroth.com');
      expect(resolve('https://Example.Test:8443'), 'https://example.test:8443');
      expect(
        resolve('https://xn--bcher-kva.example'),
        'https://xn--bcher-kva.example',
      );
      expect(resolve('https://a-b.c1.example'), 'https://a-b.c1.example');
      expect(resolve('https://app.example2'), 'https://app.example2');
    });

    test('fromEnvironment carries the dev default', () {
      expect(
        AppConfig.fromEnvironment().shareOrigin,
        'https://dzeroth-dev.web.app',
      );
    });
  });
}
