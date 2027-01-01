import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'google_sign_in_bridge_io.dart'
    if (dart.library.js_interop) 'google_sign_in_bridge.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../../core/network/auth_token_provider.dart';
import '../../../core/session/session_end.dart';
import '../domain/app_user.dart';
import '../domain/auth_failure.dart';

/// How long [AuthRepository.sendPasswordResetEmail] waits before it sends
/// another reset email to the same address.
const kPasswordResetCooldown = Duration(seconds: 60);

/// Outcome of [AuthRepository.reauthenticate].
class ReauthResult {
  const ReauthResult({this.appleAuthorizationCode});

  /// Set after a native Apple re-auth; hand it to
  /// [AuthRepository.revokeAppleToken].
  final String? appleAuthorizationCode;
}

/// What [AuthRepository.probeSignIn] found (remover copy fix round 1, R2).
enum SignInProbe {
  /// A forced refresh minted a new token: this sign-in was not revoked.
  alive,

  /// The SDK said the sign-in is dead (revoked, disabled or deleted).
  dead,

  /// The refresh failed otherwise (offline, a timeout), or nobody is signed
  /// in: nothing is known.
  unknown,
}

/// Wraps Firebase Auth + Google Sign-In + Sign in with Apple behind one
/// interface. No phone/SMS auth: the sign-in surface is
/// intentionally limited to email/password, Google and Apple.
///
/// Also implements [AuthTokenProvider] so `core/network/api_client.dart` can
/// attach a fresh Firebase ID token to every API call without depending on
/// this feature package for anything but that one method.
class AuthRepository implements AuthTokenProvider {
  AuthRepository({
    fb.FirebaseAuth? firebaseAuth,
    GoogleSignIn? googleSignIn,
    this.googleWebClientId,
    this.googleIosClientId,
    this.appleServiceId,
    this.appleRedirectUri,
    this.verificationReturnUrl,
    @visibleForTesting bool isWeb = kIsWeb,
    @visibleForTesting TargetPlatform? platform,
    @visibleForTesting DateTime Function()? clock,
    UnexpectedAuthErrorReporter? onUnexpectedError,
  }) : _onUnexpectedError = onUnexpectedError,
       _firebaseAuth = firebaseAuth ?? fb.FirebaseAuth.instance,
       _googleSignIn = googleSignIn ?? GoogleSignIn.instance,
       _isWeb = isWeb,
       _platform = platform ?? defaultTargetPlatform,
       _clock = clock ?? DateTime.now;

  final UnexpectedAuthErrorReporter? _onUnexpectedError;

  /// Sends [error] to the crash reporter and returns the failure the user
  /// sees: fixed copy, never the raw text (audit P2-2).
  AuthFailure _reportUnexpected(Object error, StackTrace stack) {
    _onUnexpectedError?.call(error, stack);
    return const AuthFailure.unknown('');
  }

  /// Provider configuration of this build (from `AppConfig`): the one source
  /// for sign-in and re-authentication. [googleWebClientId] is the Web OAuth
  /// client of the build's Firebase project; [appleServiceId] and
  /// [appleRedirectUri] drive Apple's web flow (web and Android).
  final String? googleWebClientId;

  /// The iOS OAuth client id of this build's Firebase project (from the
  /// matching `firebase_options*.dart`), passed to Google Sign-In as
  /// `clientId` on iOS only.
  final String? googleIosClientId;
  final String? appleServiceId;
  final String? appleRedirectUri;

  /// Where the page behind the verification link leads on to.
  final String? verificationReturnUrl;
  final TargetPlatform _platform;

  String? get _googleClientId =>
      (googleWebClientId == null || googleWebClientId!.isEmpty)
      ? null
      : googleWebClientId;

  WebAuthenticationOptions? get _appleWebOptions {
    final id = appleServiceId;
    final uri = appleRedirectUri;
    if (id == null || id.isEmpty || uri == null || uri.isEmpty) return null;
    return WebAuthenticationOptions(clientId: id, redirectUri: Uri.parse(uri));
  }

  final fb.FirebaseAuth _firebaseAuth;
  final GoogleSignIn _googleSignIn;
  final bool _isWeb;
  final DateTime Function() _clock;

  /// Lower-cased address -> when its last reset request was answered
  /// (see [sendPasswordResetEmail]). In memory only, pruned on every request.
  final Map<String, DateTime> _resetSentAt = {};
  bool _googleInitialized = false;

  /// True when [reauthenticate] needs a fresh user gesture (web popups are
  /// blocked outside one), so callers must not re-run it from a later async
  /// continuation.
  bool get reauthNeedsGesture => _isWeb;

  /// How recent a sign-in must be for [canSkipDeleteReauth]. Under the
  /// server's default `ACCOUNT_DELETE_REAUTH_MAX_AGE` (5 min) with room for
  /// the round trip; a longer server window is never assumed.
  static const kRecentSignInWindow = Duration(minutes: 3);

  // Unlike _signInGeneration, this must survive the userChanges events
  // caused by reauthentication itself and its forced token refresh.
  int _reauthGeneration = 0;
  String? _reauthUid;
  DateTime? _lastReauth;

  void _observeReauthOwner(String? uid) {
    if (_reauthUid == uid) return;
    _reauthUid = uid;
    _resetReauth();
  }

  // An explicit sign-in can replace a session without an intervening null
  // event, even when both sign-ins use the same UID.
  void _resetReauth() {
    _reauthGeneration++;
    _lastReauth = null;
  }

  /// True when DeleteAccount may skip the provider re-auth because the
  /// current sign-in is recent enough for the server. Google accounts only
  /// (no password, and not Apple: its revoke needs a fresh authorization
  /// code every time). Best effort: the server still has the last word and a
  /// `REAUTH_REQUIRED` gets one re-auth + retry.
  bool get canSkipDeleteReauth {
    final user = _firebaseAuth.currentUser;
    _observeReauthOwner(user?.uid);
    if (user == null) return false;
    final providers = user.providerData.map((p) => p.providerId).toSet();
    if (providers.contains('password') ||
        providers.contains('apple.com') ||
        !providers.contains('google.com')) {
      return false;
    }
    final last = [_lastReauth, user.metadata.lastSignInTime]
        .whereType<DateTime>()
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    if (last == null) return false;
    final age = _clock().difference(last);
    return !age.isNegative && age <= kRecentSignInWindow;
  }

  /// Supported Firebase sign-in providers for Dzeroth, in deterministic order.
  static const kSupportedSignInProviders = <String>[
    'google.com',
    'apple.com',
    'password',
  ];

  /// The supported sign-in providers linked to the signed-in account, in
  /// deterministic order (`google.com`, `apple.com`, `password`). Empty when
  /// signed out.
  List<String> get linkedSignInProviders {
    final user = _firebaseAuth.currentUser;
    if (user == null) return const [];
    final linked = user.providerData.map((p) => p.providerId).toSet();
    return [
      for (final id in kSupportedSignInProviders)
        if (linked.contains(id)) id,
    ];
  }

  /// True when [reauthenticate] would ask for the password: the same order it
  /// uses (Google, then Apple, then password), so an account with Google or
  /// Apple linked next to a password is NOT a password re-auth (its provider
  /// popup must open inside a tap). False when signed out.
  bool get reauthUsesPassword {
    final user = _firebaseAuth.currentUser;
    if (user == null) return false;
    final providers = user.providerData.map((p) => p.providerId).toSet();
    return providers.contains('password') &&
        !providers.contains('google.com') &&
        !providers.contains('apple.com');
  }

  /// Emits the current [AppUser], or null when signed out. Uses
  /// `userChanges()` (not `authStateChanges()`) so profile reloads —
  /// e.g. after the user confirms email verification — are reflected too.
  ///
  /// Every event bumps the sign-in generation (fix round 1, R3).
  Stream<AppUser?> authStateChanges() {
    return _firebaseAuth
        .userChanges()
        .map((user) {
          // Bumped once per event per subscriber (n2): two listeners bump twice,
          // which only makes the stale-fetch guard stricter, never looser.
          _signInGeneration++;
          return _toAppUser(user);
        })
        .handleError((Object error, StackTrace stack) {
          // AuthBloc treats a stream error as a lost session.
          _resetReauth();
          Error.throwWithStackTrace(error, stack);
        });
  }

  AppUser? get currentUser => _toAppUser(_firebaseAuth.currentUser);

  AppUser? _toAppUser(fb.User? user) {
    _observeReauthOwner(user?.uid);
    if (user == null) return null;
    final isPasswordProvider = user.providerData.any(
      (p) => p.providerId == 'password',
    );
    return AppUser(
      uid: user.uid,
      email: user.email,
      displayName: user.displayName,
      emailVerified: user.emailVerified,
      isPasswordProvider: isPasswordProvider,
    );
  }

  /// How this session signed in (`google.com`, `password`), from its cached
  /// token; null when that is not known.
  Future<String?> sessionSignInProvider() async {
    try {
      final token = await _firebaseAuth.currentUser?.getIdTokenResult();
      return token?.signInProvider;
    } catch (_) {
      return null;
    }
  }

  Future<({String uid, bool accepted})?> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _firebaseAuth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      _resetReauth();
      final user = credential.user;
      if (user == null) return null;
      // The account already exists. A mail failure must never invite a
      // second attempt to create it.
      try {
        await _sendVerification(user);
        return (uid: user.uid, accepted: true);
      } catch (_) {
        return (uid: user.uid, accepted: false);
      }
    } on fb.FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthException(e);
    }
  }

  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      await _firebaseAuth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      _resetReauth();
    } on fb.FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthException(e);
    }
    await _linkPendingCredential();
  }

  /// The mail's link ends on a page of Firebase's. With [verificationReturnUrl]
  /// that page has a button back to DZEROTH. Firebase refuses an address that
  /// is not among the project's authorized domains: the mail itself matters
  /// more, so it then goes without the button.
  Future<void> _sendVerification(fb.User user) async {
    final url = verificationReturnUrl;
    if (url == null || url.isEmpty) return user.sendEmailVerification();
    try {
      await user.sendEmailVerification(fb.ActionCodeSettings(url: url));
    } on fb.FirebaseAuthException catch (e, stack) {
      const refused = {
        'unauthorized-continue-uri',
        'invalid-continue-uri',
        'missing-continue-uri',
        // What the Android and iOS SDKs call it.
        'unauthorized-domain',
      };
      if (!refused.contains(e.code)) rethrow;
      _onUnexpectedError?.call(e, stack);
      await user.sendEmailVerification();
    }
  }

  Future<void> sendEmailVerification() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) throw const AuthFailure.cancelled();
    try {
      await _sendVerification(user);
    } on fb.FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthException(e);
    }
  }

  /// Sends a password-reset email. Firebase owns the reset link and the
  /// password update; no credentials are stored. Every outcome looks the same
  /// to the caller (no account enumeration) except the two the user can act
  /// on: no connection ([AuthFailure.network]) and Firebase's own throttle
  /// ([AuthFailure.tooManyRequests]). Any other Firebase code (unknown or
  /// disabled account, a malformed address, an unexpected code) is the
  /// neutral success; its raw message never reaches the UI.
  ///
  /// One request per address per [kPasswordResetCooldown]: a repeat inside
  /// the window is the same neutral success without calling Firebase. The
  /// window lives here, not in the dialog, so closing and reopening it does
  /// not reset it. It starts only when the request was answered (sent or
  /// neutral), never after a network or throttle failure, so those can be
  /// retried at once.
  Future<void> sendPasswordResetEmail(String email) async {
    final address = email.trim();
    final key = address.toLowerCase();
    final now = _clock();
    _resetSentAt.removeWhere((_, at) {
      final delta = now.difference(at);
      return delta.isNegative || delta >= kPasswordResetCooldown;
    });
    if (_resetSentAt.containsKey(key)) return;
    try {
      await _firebaseAuth.sendPasswordResetEmail(email: address);
    } on fb.FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'network-request-failed':
          throw const AuthFailure.network();
        case 'too-many-requests':
          throw const AuthFailure.tooManyRequests();
      }
      // Everything else: the same result as a sent email.
    }
    _resetSentAt[key] = _clock();
  }

  /// Changes the signed-in user's password to [newPassword]. Call right
  /// after [reauthenticateWithProvider] with `password`: Firebase refuses an
  /// old sign-in ([AuthFailure.requiresRecentLogin]). Firebase then ends the
  /// account's other sessions (their refresh tokens stop working), and this
  /// device stays signed in. A too-short or rejected password is
  /// [AuthFailure.weakPassword]; nothing is stored here.
  Future<void> updatePassword(String newPassword) async {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      throw const AuthFailure.unknown('You are signed out.');
    }
    try {
      await user.updatePassword(newPassword);
    } on fb.FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthException(e);
    }
    final hook = onPasswordChanged;
    if (hook == null) return;
    try {
      // Bounded: the change is done; a slow server only delays the snackbar
      // this long, and the hook's own record retries the call later.
      await hook(user.uid).timeout(kPasswordChangedHookTimeout);
    } catch (_) {
      // Never fails the change (the hook never throws; a timeout is fine).
    }
  }

  /// How long [updatePassword] waits for [onPasswordChanged].
  static const kPasswordChangedHookTimeout = Duration(seconds: 5);

  /// Told after [updatePassword] changed [uid]'s password; bootstrap points
  /// it at `PasswordChangeSessionEnd.afterPasswordChange`, which ends the
  /// account's other sessions on the server too (auth audit P1-1).
  Future<void> Function(String uid)? onPasswordChanged;

  /// Re-fetches the user from Firebase so `emailVerified` reflects a recent
  /// confirmation. Call after the user taps "I opened the link".
  Future<void> reloadUser() async {
    try {
      await _firebaseAuth.currentUser?.reload();
    } on fb.FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthException(e);
    }
  }

  Future<void> _ensureGoogleInitialized({String? serverClientId}) async {
    if (_googleInitialized) return;
    final server = (serverClientId == null || serverClientId.isEmpty)
        ? null
        : serverClientId;
    final iosClient = googleIosClientId;
    // iOS needs the build's own iOS OAuth client (GIDClientID in Info.plist
    // carries the same value); other platforms must not receive it.
    if (_platform == TargetPlatform.iOS &&
        iosClient != null &&
        iosClient.isNotEmpty) {
      await _googleSignIn.initialize(
        clientId: iosClient,
        serverClientId: server,
      );
    } else {
      await _googleSignIn.initialize(serverClientId: server);
    }
    _googleInitialized = true;
  }

  /// Web: Firebase Auth's own popup. google_sign_in 7 can't sign in
  /// programmatically on web (`supportsAuthenticate()` is false there; it only
  /// supports Google's rendered button).
  ///
  /// Mobile: google_sign_in, then a Firebase credential from its ID token.
  /// [webClientId] (this build's Firebase project's Web OAuth client) is passed
  /// as `serverClientId`, so the ID token is issued for the project the build
  /// targets. Without it, Android falls back to the checked-in (dev)
  /// google-services.json, and prod Firebase would reject the token.
  Future<void> signInWithGoogle({String? webClientId}) async {
    if (_isWeb) {
      try {
        await _firebaseAuth.signInWithPopup(fb.GoogleAuthProvider());
        _resetReauth();
      } on fb.FirebaseAuthException catch (e) {
        throw _mapFirebaseAuthException(e);
      }
      await _linkPendingCredential();
      return;
    }
    try {
      await _ensureGoogleInitialized(
        serverClientId: webClientId ?? _googleClientId,
      );
      if (!_googleSignIn.supportsAuthenticate()) {
        throw const AuthFailure.unknown(
          'Google sign-in is not supported on this platform.',
        );
      }
      final account = await _googleSignIn.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const AuthFailure.unknown(
          'Google sign-in did not return a token.',
        );
      }
      final credential = fb.GoogleAuthProvider.credential(idToken: idToken);
      await _firebaseAuth.signInWithCredential(credential);
      _resetReauth();
    } on GoogleSignInException catch (e, stack) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const AuthFailure.cancelled();
      }
      throw _reportUnexpected(e, stack);
    } on fb.FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthException(e);
    }
    await _linkPendingCredential();
  }

  /// [webOptions] must be provided on web and Android (Apple's REST-based
  /// flow), and are ignored on iOS/macOS where the native Apple ID sheet is
  /// used instead.
  Future<void> signInWithApple({WebAuthenticationOptions? webOptions}) async {
    final rawNonce = _generateNonce();
    final hashedNonce = sha256.convert(utf8.encode(rawNonce)).toString();
    try {
      final appleCredential = await SignInWithApple.getAppleIDCredential(
        scopes: const [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: hashedNonce,
        webAuthenticationOptions: webOptions ?? _appleWebOptions,
      );
      final oauthCredential = fb.OAuthProvider('apple.com').credential(
        idToken: appleCredential.identityToken,
        rawNonce: rawNonce,
        accessToken: appleCredential.authorizationCode,
      );
      await _firebaseAuth.signInWithCredential(oauthCredential);
      _resetReauth();
    } on SignInWithAppleAuthorizationException catch (e, stack) {
      if (e.code == AuthorizationErrorCode.canceled) {
        throw const AuthFailure.cancelled();
      }
      throw _reportUnexpected(e, stack);
    } on fb.FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthException(e);
    }
    await _linkPendingCredential();
  }

  /// Re-authenticates the signed-in user with the provider they signed in
  /// with, then forces an ID-token refresh so the next API call carries a
  /// fresh `auth_time` (needed by sensitive RPCs such as DeleteAccount).
  ///
  /// - Google / Apple: provider flow (web: popup).
  /// - Password: [promptPassword] asks the user; null or empty means they
  ///   cancelled.
  ///
  /// Throws [AuthFailure.cancelled] when the user backs out; nothing is sent
  /// to the API in that case. Returns the Apple authorization code (native
  /// Apple flow only) so the caller can revoke it, see [revokeAppleToken].
  Future<ReauthResult> reauthenticate({
    required Future<String?> Function() promptPassword,
  }) async {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      throw const AuthFailure.unknown('You are signed out.');
    }
    final providers = user.providerData.map((p) => p.providerId).toSet();
    final String providerId;
    if (providers.contains('google.com')) {
      providerId = 'google.com';
    } else if (providers.contains('apple.com')) {
      providerId = 'apple.com';
    } else if (providers.contains('password')) {
      providerId = 'password';
    } else {
      throw const AuthFailure.unknown(
        'This sign-in method cannot be re-confirmed.',
      );
    }
    return reauthenticateWithProvider(
      providerId,
      promptPassword: promptPassword,
    );
  }

  /// Re-authenticates the signed-in user with a specific [providerId]
  /// (`google.com`, `apple.com`, or `password`), then forces an ID-token
  /// refresh so the next API call carries a fresh `auth_time`.
  ///
  /// For `password`, uses [password] when supplied, otherwise calls
  /// [promptPassword]; null or empty throws [AuthFailure.cancelled].
  Future<ReauthResult> reauthenticateWithProvider(
    String providerId, {
    Future<String?> Function()? promptPassword,
    String? password,
  }) async {
    final user = _firebaseAuth.currentUser;
    _observeReauthOwner(user?.uid);
    if (user == null) {
      throw const AuthFailure.unknown('You are signed out.');
    }
    final uid = user.uid;
    final generation = _reauthGeneration;
    void requireSameSession() {
      // The SDK can switch accounts before its stream delivers the event.
      _observeReauthOwner(_firebaseAuth.currentUser?.uid);
      if (_reauthGeneration != generation || _reauthUid != uid) {
        throw const AuthFailure.cancelled();
      }
    }

    // Read before the new sign-in replaces it, and not awaited here: a web
    // popup must open inside the tap.
    final signedInAt = _signedInAt(user);
    String? appleCode;
    try {
      if (providerId == 'google.com') {
        if (_isWeb) {
          await user.reauthenticateWithPopup(fb.GoogleAuthProvider());
        } else {
          await _ensureGoogleInitialized(serverClientId: _googleClientId);
          requireSameSession();
          if (!_googleSignIn.supportsAuthenticate()) {
            throw const AuthFailure.unknown(
              'Google sign-in is not supported on this platform.',
            );
          }
          final account = await _googleSignIn.authenticate();
          requireSameSession();
          final idToken = account.authentication.idToken;
          if (idToken == null) {
            throw const AuthFailure.unknown(
              'Google sign-in did not return a token.',
            );
          }
          await user.reauthenticateWithCredential(
            fb.GoogleAuthProvider.credential(idToken: idToken),
          );
        }
      } else if (providerId == 'apple.com') {
        if (_isWeb) {
          await user.reauthenticateWithPopup(fb.OAuthProvider('apple.com'));
        } else {
          final rawNonce = _generateNonce();
          final hashedNonce = sha256.convert(utf8.encode(rawNonce)).toString();
          final apple = await SignInWithApple.getAppleIDCredential(
            scopes: const [AppleIDAuthorizationScopes.email],
            nonce: hashedNonce,
            webAuthenticationOptions: _appleWebOptions,
          );
          requireSameSession();
          // Only the native iOS/macOS code can be revoked (the Android/web
          // service-id flow belongs to another client). It is single use, so
          // it is deliberately NOT passed as `accessToken` to Firebase here.
          if (_platform == TargetPlatform.iOS ||
              _platform == TargetPlatform.macOS) {
            appleCode = apple.authorizationCode;
          }
          await user.reauthenticateWithCredential(
            fb.OAuthProvider('apple.com')
                .credential(idToken: apple.identityToken, rawNonce: rawNonce),
          );
        }
      } else if (providerId == 'password') {
        final email = user.email;
        if (email == null) {
          throw const AuthFailure.unknown('This account has no email.');
        }
        final resolvedPassword =
            password ??
            (promptPassword != null ? await promptPassword() : null);
        requireSameSession();
        if (resolvedPassword == null || resolvedPassword.isEmpty) {
          throw const AuthFailure.cancelled();
        }
        await user.reauthenticateWithCredential(
          fb.EmailAuthProvider.credential(
            email: email,
            password: resolvedPassword,
          ),
        );
      } else {
        throw const AuthFailure.unknown(
          'This sign-in method cannot be re-confirmed.',
        );
      }
      requireSameSession();
      await user.getIdToken(true);
    } on GoogleSignInException catch (e, stack) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const AuthFailure.cancelled();
      }
      throw _reportUnexpected(e, stack);
    } on AuthFailure {
      rethrow;
    } on SignInWithAppleAuthorizationException catch (e, stack) {
      if (e.code == AuthorizationErrorCode.canceled) {
        throw const AuthFailure.cancelled();
      }
      throw _reportUnexpected(e, stack);
    } on SignInWithAppleException catch (e, stack) {
      // Includes SignInWithAppleNotSupportedException (e.g. no web options).
      throw _reportUnexpected(e, stack);
    } on fb.FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthException(e);
    } on PlatformException {
      // Plugin/channel failure: a friendly message, never raw SDK text.
      // Anything else propagates to the caller's catch-all (reported there).
      throw const AuthFailure.unknown('Sign-in failed. Please try again.');
    } finally {
      // Stale failures must not surface provider details in the next
      // session. Stale successes must not release a code or stamp freshness.
      requireSameSession();
    }
    _lastReauth = _clock();
    final told = onReauthenticated;
    if (told != null) unawaited(signedInAt.then(told));
    return ReauthResult(appleAuthorizationCode: appleCode);
  }

  /// Told after [reauthenticateWithProvider] confirmed the person, with the
  /// `auth_time` the session had until then (null when not known). To the
  /// server the confirmed sign-in is a new session; bootstrap has it continue
  /// the old one. Never waited for, and must not throw.
  void Function(DateTime? signedInAt)? onReauthenticated;

  /// The `auth_time` of [user]'s cached token; null when that is not known.
  Future<DateTime?> _signedInAt(fb.User user) async {
    try {
      return (await user.getIdTokenResult()).authTime;
    } catch (_) {
      return null;
    }
  }

  /// Revokes the Sign in with Apple token (Apple's account-deletion rule,
  /// plan Q7). Call after an Apple [reauthenticate], once DeleteAccount is
  /// accepted (a failed deletion must leave the Apple sign-in working).
  Future<void> revokeAppleToken(String authorizationCode) async {
    try {
      await _firebaseAuth.revokeTokenWithAuthorizationCode(authorizationCode);
    } on fb.FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthException(e);
    }
  }

  /// How long a credential refused with account-exists-with-different-
  /// credential waits for the person to sign in the way they did before.
  static const kPendingLinkWindow = Duration(minutes: 10);

  /// The credential of a sign-in Firebase refused because the email already
  /// belongs to an account with another method (auth audit P2-2), with that
  /// email. In memory only: never written to disk or logged.
  ({String email, fb.AuthCredential credential, DateTime at})? _pendingLink;

  /// Whether a refused credential is waiting to be linked.
  bool get hasPendingLink {
    final pending = _pendingLink;
    if (pending == null) return false;
    final age = _clock().difference(pending.at);
    return !age.isNegative && age <= kPendingLinkWindow;
  }

  /// Drops a refused credential without linking it (the person dismissed the
  /// note).
  void cancelPendingLink() => _pendingLink = null;

  void _notePendingLink(fb.FirebaseAuthException e) {
    final credential = e.credential;
    final email = e.email;
    if (credential == null || email == null || email.isEmpty) {
      _pendingLink = null;
      return;
    }
    _pendingLink = (
      email: email.trim().toLowerCase(),
      credential: credential,
      at: _clock(),
    );
  }

  /// After a successful sign-in: links the refused credential when it was
  /// refused for this same email inside [kPendingLinkWindow], so the person
  /// ends up with both methods on one account instead of a dead end. Best
  /// effort: a failed link never fails the sign-in (the person can still link
  /// from Settings), and the credential is dropped either way.
  Future<void> _linkPendingCredential() async {
    final pending = _pendingLink;
    if (pending == null) return;
    final fresh = hasPendingLink;
    _pendingLink = null;
    final user = _firebaseAuth.currentUser;
    final email = user?.email?.trim().toLowerCase();
    if (!fresh || user == null || email == null || email != pending.email) {
      return;
    }
    try {
      await user.linkWithCredential(pending.credential);
    } on fb.FirebaseAuthException catch (e, stack) {
      switch (e.code) {
        // Already linked here, or taken by another account meanwhile: nothing
        // to add.
        case 'provider-already-linked':
        case 'credential-already-in-use':
        case 'email-already-in-use':
          return;
      }
      _reportUnexpected(e, stack);
    } catch (e, stack) {
      _reportUnexpected(e, stack);
    }
  }

  /// The account deleted on this device, recorded by the account-deletion
  /// flow so the null user that follows (from [deleteCurrentUser], or a
  /// token the server revoked) ends the session as
  /// [SessionEnd.accountDeleted] rather than [SessionEnd.sessionLost].
  String? _deletedAccountUid;

  /// Told at once when the account flow records an accepted deletion
  /// ([noteAccountDeleted]); bootstrap points it at the vault session, which
  /// journals the wipe before anything else can fail. Not called for
  /// [deleteCurrentUser]'s provisional record (that delete can still fail).
  void Function(String uid)? onAccountDeleted;

  /// Records that [uid]'s account was deleted (the server accepted
  /// DeleteAccount, or the client delete succeeded). Bound to [uid]: a later
  /// end of another user's session is never read as this one. Tells
  /// [onAccountDeleted].
  void noteAccountDeleted(String uid) {
    _deletedAccountUid = uid;
    onAccountDeleted?.call(uid);
  }

  /// Withdraws [noteAccountDeleted] for [uid] (the client delete failed).
  void clearAccountDeleted(String uid) {
    if (_deletedAccountUid == uid) _deletedAccountUid = null;
  }

  /// How [uid]'s session that just ended was ended by the account flow, or
  /// null (the auth bloc then decides). Consumes the record.
  SessionEnd? takeSessionEndIntent(String uid) {
    final deleted = _deletedAccountUid;
    _deletedAccountUid = null;
    return deleted == uid ? SessionEnd.accountDeleted : null;
  }

  /// Deletes the signed-in Firebase Auth user from the client (L-5: the
  /// account has no profile, so the server cannot delete it). Call right after
  /// [reauthenticate]. Firebase then emits a signed-out user, which wipes the
  /// local session data through the normal sign-out listener.
  ///
  /// Throws [AuthFailure.requiresRecentLogin] when Firebase still wants a
  /// fresher sign-in.
  Future<void> deleteCurrentUser() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) return;
    // Recorded first: Firebase can emit the null user before delete()
    // returns, and that end must read as accountDeleted.
    _deletedAccountUid = user.uid;
    _resetReauth();
    try {
      await user.delete();
    } on fb.FirebaseAuthException catch (e) {
      clearAccountDeleted(user.uid);
      throw _mapFirebaseAuthException(e);
    } catch (_) {
      clearAccountDeleted(user.uid);
      rethrow;
    }
    // Drop the Google session too (best effort), as sign-out does.
    if (_googleInitialized) {
      try {
        await _googleSignIn.signOut();
      } catch (_) {}
    }
  }

  Future<void> signOut() async {
    _resetReauth();
    await Future.wait([
      _firebaseAuth.signOut(),
      if (_googleInitialized) _googleSignIn.signOut(),
    ]);
  }

  /// The Firebase codes of a sign-in the server will never refresh again
  /// (a revoked refresh token, a disabled or deleted user). Web's
  /// `_logoutIfInvalidated` signs out on these; this repository does not rely
  /// on every platform doing it.
  static const _deadSessionCodes = {
    'user-token-expired',
    'invalid-user-token',
    'user-disabled',
    'user-not-found',
  };

  /// Whether [error] is the SDK saying the sign-in is dead ([_deadSessionCodes]).
  static bool _isDead(Object error) =>
      error is fb.FirebaseAuthException &&
      _deadSessionCodes.contains(error.code);

  /// Bumped on every event of the auth stream ([authStateChanges]): a sign-in,
  /// a sign-out, the same uid signing in again, a re-authentication or a
  /// token change. Fix round 1, R3 (security L1): the defensive sign-out of a
  /// plain token fetch runs only when no event came while the fetch ran, so a
  /// stale fetch that started before a new sign-in never signs that new
  /// sign-in out. Bumping on every event (not only on a uid change) also
  /// covers a re-authentication of the same uid, which mints a new refresh
  /// token without a null user in between.
  int _signInGeneration = 0;

  /// Fix round 1, R4 (code m3): the one defensive sign-out in flight; a burst
  /// of failing fetches joins it.
  Future<void>? _deadSignOut;

  /// Remover copy defensive fix (controller ruling 2026-11-27): a PLAIN token
  /// fetch that fails because the sign-in is dead signs out here, so the app
  /// ends up signed out as [SessionEnd.sessionLost] (no intent is armed: the
  /// vault is kept) instead of staying "signed in" with every call failing
  /// as a NetworkException. Best effort: a failing sign-out is ignored (the
  /// next fetch tries again); the original error is always rethrown.
  ///
  /// Fix round 1, R1 (code M1): a FORCED fetch ([forceRefresh] true, and
  /// [refreshIdToken]) never signs out. The SESSION_ENDED interceptor's
  /// refresh must leave the end to the bloc's cut path (the removed device's
  /// notice), and the auth bloc's own probe must decide for itself.
  @override
  Future<String?> getIdToken({bool forceRefresh = false}) =>
      _token(forceRefresh, signOutIfDead: !forceRefresh);

  /// Fix round 1, R1: forced, never signs out; a dead sign-in throws
  /// [DeadSignInException] (any other failure as the SDK threw it).
  @override
  Future<String?> refreshIdToken() async {
    try {
      return await _token(true, signOutIfDead: false);
    } on fb.FirebaseAuthException catch (e) {
      if (_isDead(e)) throw const DeadSignInException();
      rethrow;
    }
  }

  /// Fix round 1, R2: whether this device's sign-in still holds, by one
  /// forced refresh that never signs out. [SignInProbe.alive] when the SDK
  /// minted a new token, [SignInProbe.dead] when it says the sign-in is dead,
  /// [SignInProbe.unknown] for any other failure (offline, a timeout) or no
  /// user. A removal answer's `other_sessions_ended` means "a cut exists",
  /// not "this token was revoked": only this tells them apart.
  Future<SignInProbe> probeSignIn() async {
    if (_firebaseAuth.currentUser == null) return SignInProbe.unknown;
    try {
      await refreshIdToken();
      return SignInProbe.alive;
    } on DeadSignInException {
      return SignInProbe.dead;
    } catch (_) {
      return SignInProbe.unknown;
    }
  }

  Future<String?> _token(bool force, {required bool signOutIfDead}) async {
    final user = _firebaseAuth.currentUser;
    if (user == null) return null;
    final generation = _signInGeneration;
    try {
      return await user.getIdToken(force);
    } on fb.FirebaseAuthException catch (e) {
      if (signOutIfDead &&
          _isDead(e) &&
          generation == _signInGeneration &&
          _firebaseAuth.currentUser?.uid == user.uid) {
        try {
          await (_deadSignOut ??= signOut().whenComplete(
            () => _deadSignOut = null,
          ));
        } catch (_) {
          // The next token fetch tries again.
        }
      }
      rethrow;
    }
  }

  /// Told when the server ended [reportSessionEnded]'s session (a device was
  /// removed on another device). The auth bloc sets it in its constructor
  /// and signs that uid out as [SessionEnd.sessionLost]. (Not named like the
  /// vault's `onSessionEnded`, which `vault_guard_test` reserves.)
  void Function(String uid)? onServerEndedSession;

  @override
  void reportSessionEnded(String uid) => onServerEndedSession?.call(uid);

  /// Told when the server kept refusing [reportSignInRefused]'s ID token
  /// after a forced refresh (audit P2-3). The auth bloc sets it in its
  /// constructor and signs that uid out as [SessionEnd.sessionLost], with the
  /// plain lost-session notice.
  void Function(String uid)? onServerRefusedSignIn;

  @override
  void reportSignInRefused(String uid) => onServerRefusedSignIn?.call(uid);

  /// Told when THIS device removed another device of the account and the
  /// server answered `other_sessions_ended` (H1 then revoked every
  /// sign-in of the account, this one included). The auth bloc sets it in its
  /// constructor and signs that uid out at once, the vault kept, with the
  /// remover's sign-in notice (controller ruling 2026-11-27, options a + b).
  ///
  /// Fix round 2, F1: [SignInProbe] is the answer of a probe the caller
  /// already ran through [checkOwnRemoval] (the Settings dialog), or null
  /// when none ran (the removal queue): the bloc then probes itself.
  void Function(String uid, SignInProbe? probed)? onRemovalSignedOutAll;

  /// Reports [uid]'s own removal that signed every session out: from the
  /// Settings removal once its dialog closes ([probed]: the answer of its
  /// [checkOwnRemoval]), and from the removal queue when a stored removal's
  /// retry answers later (no [probed]). A no-op without a hook.
  void reportRemovalSignedOutAll(String uid, {SignInProbe? probed}) =>
      onRemovalSignedOutAll?.call(uid, probed);

  /// Fix round 2, F1 (re-review M1, m2): set by the auth bloc. It records
  /// the remover's reason for [uid] BEFORE probing, so a sign-out that
  /// happens during the probe (the SDK signing out on its own) still lands
  /// with the remover's notice; it disarms the reason on [SignInProbe.alive].
  Future<SignInProbe> Function(String uid)? onCheckOwnRemoval;

  /// After a removal answered `other_sessions_ended` true: whether [uid]'s
  /// sign-in on this device ended too. Through the auth bloc
  /// ([onCheckOwnRemoval]); without one, a plain [probeSignIn].
  Future<SignInProbe> checkOwnRemoval(String uid) {
    final check = onCheckOwnRemoval;
    return check != null ? check(uid) : probeSignIn();
  }

  /// The nonce alphabet (Firebase's sample: digits, both letter cases and
  /// `-._`), 65 characters. Visible for the charset test (auth audit P3-1).
  @visibleForTesting
  static String generateNonce([int length = 32]) => _generateNonce(length);

  static String _generateNonce([int length = 32]) {
    const charset =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => charset[random.nextInt(charset.length)],
    ).join();
  }

  AuthFailure _mapFirebaseAuthException(fb.FirebaseAuthException e) {
    switch (e.code) {
      // A disabled account is the same generic answer as a wrong password
      // (auth audit P2-1): the copy never confirms that the account exists.
      case 'invalid-credential':
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-email':
      case 'user-disabled':
        return const AuthFailure.invalidCredentials();
      case 'email-already-in-use':
        return const AuthFailure.emailAlreadyInUse();
      case 'weak-password':
        return const AuthFailure.weakPassword();
      case 'too-many-requests':
        return const AuthFailure.tooManyRequests();
      case 'user-mismatch':
        return const AuthFailure.unknown(
          "Choose the account you're signed in with.",
        );
      case 'requires-recent-login':
        return const AuthFailure.requiresRecentLogin();
      case 'network-request-failed':
        return const AuthFailure.network();
      // Web popup sign-in (signInWithPopup).
      case 'popup-closed-by-user':
      case 'cancelled-popup-request':
      case 'user-cancelled':
        return const AuthFailure.cancelled();
      case 'popup-blocked':
        return const AuthFailure.unknown(
          'Your browser blocked the sign-in window. Allow pop-ups for '
          'this site and try again.',
        );
      case 'account-exists-with-different-credential':
        _notePendingLink(e);
        return const AuthFailure.accountExistsWithDifferentMethod();
      default:
        // A code this switch does not know: fixed copy for the user, the code
        // and the SDK's text for the crash reporter (audit P2-2).
        return _reportUnexpected(e, StackTrace.current);
    }
  }
}
