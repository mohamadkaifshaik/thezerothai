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

  test('empty, mobile or malformed values keep the project default', () {
    for (final (isWeb, domain) in [
      (true, ''),
      (false, 'dzeroth.com'),
      (true, 'https://dzeroth.com'),
      (true, 'dzeroth.com/__/auth'),
      (true, 'dzeroth.com:443'),
      (true, 'DZEROTH.COM'),
      (true, 'localhost'),
    ]) {
      expect(
        withWebAuthDomain(base, isWeb: isWeb, authDomain: domain).authDomain,
        'p.firebaseapp.com',
        reason: '$isWeb $domain',
      );
    }
  });
}
