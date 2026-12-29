import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/network/app_exception.dart';
import 'password_policy.dart';

part 'auth_failure.freezed.dart';

/// Typed failures from Firebase Auth / the platform sign-in SDKs. Kept
/// separate from `core/network/app_exception.dart`'s [AppException] hierarchy
/// because these never come from our API — they come from Firebase Auth,
/// Google Sign-In or Sign in with Apple, each with their own error codes.
@freezed
sealed class AuthFailure with _$AuthFailure {
  const factory AuthFailure.invalidCredentials() = AuthInvalidCredentials;
  const factory AuthFailure.emailAlreadyInUse() = AuthEmailAlreadyInUse;
  const factory AuthFailure.weakPassword() = AuthWeakPassword;

  /// The email already belongs to an account that signs in another way
  /// (account-exists-with-different-credential). The copy names no method and
  /// no provider; the repository keeps the new credential and links it after
  /// the person signs in the way they did before.
  const factory AuthFailure.accountExistsWithDifferentMethod() =
      AuthAccountExistsWithDifferentMethod;
  const factory AuthFailure.tooManyRequests() = AuthTooManyRequests;
  const factory AuthFailure.requiresRecentLogin() = AuthRequiresRecentLogin;
  const factory AuthFailure.network() = AuthNetworkFailure;

  /// The user closed the provider's sign-in sheet/popup. Not an error worth
  /// showing.
  const factory AuthFailure.cancelled() = AuthCancelled;
  const factory AuthFailure.unknown(String message) = AuthUnknown;
}

/// Records an error nothing above it expected, with its stack. Bootstrap passes
/// the app's crash-reporting sink; tests pass nothing or a recorder.
typedef UnexpectedAuthErrorReporter = void Function(
  Object error,
  StackTrace stack,
);

/// The only text shown for a failure that has no message of its own. Raw SDK
/// and exception text never reaches the user (audit P2-2): it goes to the
/// crash reporter instead.
const kAuthUnknownMessage = 'Something went wrong. Please try again.';

extension AuthFailureMessage on AuthFailure {
  /// A friendly, user-facing message. Never surfaces raw SDK text:
  /// [AuthFailure.unknown] carries only fixed copy written here in the app, and
  /// an empty one shows [kAuthUnknownMessage].
  ///
  /// A disabled account reads as [AuthFailure.invalidCredentials] (auth audit
  /// P2-1): sign-in never confirms that a disabled account exists.
  String get message => switch (this) {
    AuthInvalidCredentials() => 'Incorrect email or password.',
    AuthEmailAlreadyInUse() => 'An account with this email already exists.',
    AuthWeakPassword() =>
      'Choose a stronger password (at least $kMinNewPasswordLength characters).',
    AuthAccountExistsWithDifferentMethod() =>
      'This email is already used with another sign-in method. Sign in the '
          'way you did before, and this method will be added to your account.',
    AuthTooManyRequests() => 'Too many attempts. Please wait and try again.',
    AuthRequiresRecentLogin() =>
      'Please sign in again to confirm it is you before doing this.',
    AuthNetworkFailure() => kNetworkFailureMessage,
    AuthCancelled() => '',
    AuthUnknown(:final message) =>
      message.isEmpty ? kAuthUnknownMessage : message,
  };
}
