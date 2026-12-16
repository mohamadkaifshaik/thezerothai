import 'package:firebase_core/firebase_core.dart';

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

/// [options] with [authDomain] when this is a web build and [authDomain] is a
/// plain lower-case host name (no scheme, port or path); otherwise [options]
/// unchanged. A malformed value is ignored rather than breaking sign-in.
FirebaseOptions withWebAuthDomain(
  FirebaseOptions options, {
  required bool isWeb,
  String authDomain = kWebAuthDomain,
}) {
  final domain = authDomain.trim();
  if (!isWeb || domain.isEmpty || !_hostname.hasMatch(domain)) return options;
  return options.copyWith(authDomain: domain);
}
