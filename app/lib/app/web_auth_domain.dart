import 'package:firebase_core/firebase_core.dart';

import 'app_config.dart';

/// The `WEB_AUTH_DOMAIN` build define: the host the web build's Firebase Auth
/// sign-in pages are served from (auth audit P2-4). Empty keeps the project's
/// `<project>.firebaseapp.com`.
///
/// Set it to the app's own domain (Firebase Hosting serves `/__/auth/*` on
/// every connected domain) so popup and redirect sign-in stay first-party,
/// which Safari ITP and Chrome storage partitioning no longer guarantee for
/// a cross-site auth domain. Set it ONLY after
/// `https://<domain>/__/auth/handler` is an authorized redirect URI of the
/// Google OAuth client and of the Apple service id, and the domain is in
/// Firebase Auth's authorized domains: until then web social sign-in fails.
/// See docs/runbooks/auth-hardening-rollout.md.
const kWebAuthDomain = String.fromEnvironment('WEB_AUTH_DOMAIN');

final _hostname = RegExp(
  r'^(?=.{1,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$',
);

/// [options] with [authDomain] when this is a web build and one is given;
/// otherwise [options] unchanged. It must be a plain lower-case host name (no
/// scheme, port or path): anything else throws [AppConfigError]. It used to be
/// ignored, so sign-in quietly stayed on the domain it was meant to leave. The
/// deploys refuse such a value before they build (check-web-auth-domain.sh).
FirebaseOptions withWebAuthDomain(
  FirebaseOptions options, {
  required bool isWeb,
  String authDomain = kWebAuthDomain,
}) {
  final domain = authDomain.trim();
  if (!isWeb || domain.isEmpty) return options;
  if (!_hostname.hasMatch(domain)) {
    throw const AppConfigError(
      'WEB_AUTH_DOMAIN must be a plain host name such as dzeroth.com.',
    );
  }
  return options.copyWith(authDomain: domain);
}
