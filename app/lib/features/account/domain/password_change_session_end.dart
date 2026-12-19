import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;

import '../../../core/network/app_exception.dart';

/// Ends the account's other sessions on the server after a password change
/// (auth audit P1-1, `IdentityService.EndOtherSessions`).
///
/// Firebase revokes the other devices' refresh tokens on a password change,
/// but an ID token they already hold stays valid for up to an hour. The
/// server's session cut closes that window. The call is recorded first, so an
/// offline change (or an app killed mid-call) is retried at the next sign-in
/// or start-up, within [kRetryWindow].
///
/// The record names the account only by a hash of its uid, and lives in the
/// device settings, which a sign-out keeps. It never throws.
class PasswordChangeSessionEnd {
  PasswordChangeSessionEnd({
    required Future<void> Function() endOtherSessions,
    required Future<String?> Function(String key) readSetting,
    required Future<void> Function(String key, String value) writeSetting,
    required Future<void> Function(String key) deleteSetting,
    DateTime Function()? clock,
    void Function(Object error, StackTrace stack)? onUnexpectedError,
  }) : _endOtherSessions = endOtherSessions,
       _read = readSetting,
       _write = writeSetting,
       _delete = deleteSetting,
       _clock = clock ?? DateTime.now,
       _onUnexpectedError = onUnexpectedError;

  /// After this long the cut changes nothing (every ID token minted before
  /// the change has expired), so a record this old is dropped unsent. The
  /// server also refuses the call once the sign-in is no longer recent
  /// (REAUTH_REQUIRED), which drops it too.
  static const kRetryWindow = Duration(hours: 1);

  /// Device-setting key prefix. Not under `account:`, so the sign-out cache
  /// wipe keeps it.
  static const kKeyPrefix = 'auth.pendingSessionEnd.';

  final Future<void> Function() _endOtherSessions;
  final Future<String?> Function(String key) _read;
  final Future<void> Function(String key, String value) _write;
  final Future<void> Function(String key) _delete;
  final DateTime Function() _clock;
  final void Function(Object error, StackTrace stack)? _onUnexpectedError;

  /// The uid whose call is in flight, so a start-up retry and the change
  /// itself never send twice at once.
  final Set<String> _inFlight = {};

  /// The record key for [uid]: a hash, never the uid itself.
  static String keyFor(String uid) =>
      '$kKeyPrefix${sha256.convert(utf8.encode(uid)).toString().substring(0, 32)}';

  /// Records the change for [uid] and ends the other sessions now.
  Future<void> afterPasswordChange(String uid) async {
    try {
      await _write(
        keyFor(uid),
        jsonEncode({'at': _clock().toUtc().microsecondsSinceEpoch}),
      );
    } catch (error, stack) {
      // Not recorded: the call below still runs, only its retry is lost.
      _onUnexpectedError?.call(error, stack);
    }
    await _attempt(uid);
  }

  /// Sends [uid]'s recorded call, if there is one inside [kRetryWindow].
  /// Call when [uid] is signed in (start-up, a new sign-in).
  Future<void> retryPending(String uid) async {
    final key = keyFor(uid);
    final String? raw;
    try {
      raw = await _read(key);
    } catch (error, stack) {
      _onUnexpectedError?.call(error, stack);
      return;
    }
    if (raw == null) return;
    final at = _decode(raw);
    if (at == null) {
      await _forget(key); // corrupt
      return;
    }
    final age = _clock().toUtc().difference(at);
    if (age.isNegative || age > kRetryWindow) {
      await _forget(key);
      return;
    }
    await _attempt(uid);
  }

  Future<void> _attempt(String uid) async {
    if (!_inFlight.add(uid)) return;
    final key = keyFor(uid);
    try {
      await _endOtherSessions();
      await _forget(key);
    } on AppException catch (error) {
      if (_isFinal(error)) await _forget(key);
      // Otherwise (offline, a paused or degraded service, a rate limit) the
      // record stays for the next start-up.
    } catch (error, stack) {
      _onUnexpectedError?.call(error, stack);
    } finally {
      _inFlight.remove(uid);
    }
  }

  /// Answers that a retry can never change: the sign-in is too old, the
  /// feature is off, or this sign-in itself is gone.
  static bool _isFinal(AppException error) => switch (error) {
    ReauthRequiredException() ||
    FeatureDisabledException() ||
    UnauthenticatedException() ||
    SessionEndedException() ||
    NotFoundException() ||
    ValidationException() => true,
    _ => false,
  };

  Future<void> _forget(String key) async {
    try {
      await _delete(key);
    } catch (error, stack) {
      _onUnexpectedError?.call(error, stack);
    }
  }

  static DateTime? _decode(String value) {
    try {
      final at = (jsonDecode(value) as Map<String, Object?>)['at'];
      if (at is int) {
        return DateTime.fromMicrosecondsSinceEpoch(at, isUtc: true);
      }
    } on FormatException {
      // Corrupt: the caller drops it.
    } on TypeError {
      // Same.
    }
    return null;
  }
}
