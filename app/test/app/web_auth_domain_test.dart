import 'package:dzeroth/app/app_config.dart';
import 'package:dzeroth/app/web_auth_domain.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';

/// Auth audit P2-4: the web build can serve Firebase Auth from its own domain.
void main() {
  const base = FirebaseOptions(
    apiKey: 'k',
    appId: 'a',
    messagingSenderId: 'm',
    projectId: 'p',
    authDomain: 'p.firebaseapp.com',
  );

  test('web with a host name uses it', () {
    final out = withWebAuthDomain(base, isWeb: true, authDomain: 'dzeroth.com');
    expect(out.authDomain, 'dzeroth.com');
    expect(out.projectId, 'p');
  });

  test('empty, or not the web, keeps the project default', () {
    for (final (isWeb, domain) in [
      (true, ''),
      (true, '  '),
      (false, 'dzeroth.com'),
      (false, 'https://dzeroth.com'),
    ]) {
      expect(
        withWebAuthDomain(base, isWeb: isWeb, authDomain: domain).authDomain,
        'p.firebaseapp.com',
        reason: '$isWeb $domain',
      );
    }
  });

  test('a malformed value is refused', () {
    for (final domain in [
      'https://dzeroth.com',
      'dzeroth.com/__/auth',
      'dzeroth.com:443',
      'DZEROTH.COM',
      'localhost',
    ]) {
      expect(
        () => withWebAuthDomain(base, isWeb: true, authDomain: domain),
        throwsA(isA<AppConfigError>()),
        reason: domain,
      );
    }
  });
}
