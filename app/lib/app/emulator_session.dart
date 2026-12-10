// Clears the web sign-in Firebase saved, before Firebase starts, in builds
// that use the Auth emulator (web only; a no-op elsewhere). See
// [forgetsEmulatorSession].
export 'emulator_session_stub.dart'
    if (dart.library.js_interop) 'emulator_session_web.dart';

/// The name of the sessionStorage entry where FlutterFire (debug builds on
/// `localhost` only) keeps the emulator origin across reloads.
String flutterFireEmulatorOriginKey(String appName) =>
    '$appName-firebaseEmulatorOrigin';

/// Whether a web build with the Auth emulator must forget the saved sign-in
/// before Firebase starts.
///
/// On web, Firebase checks a saved sign-in while it starts, before
/// `useAuthEmulator` can run: the check goes to the real Identity Toolkit
/// with the emulator's fake key, and FlutterFire then drops the emulator
/// switch without an error, so the session would carry on against
/// production. Only FlutterFire's own reload path (a [debug] build on
/// `localhost` that already stored the emulator [savedOrigin]) switches
/// before that check; every other emulator build forgets the session and
/// signs in again.
bool forgetsEmulatorSession({
  required bool debug,
  required String host,
  required String? savedOrigin,
}) => !(debug && host == 'localhost' && savedOrigin != null);
