import 'package:firebase_app_check/firebase_app_check.dart';

import 'auth_token_provider.dart';

/// Thin adapter so `ApiClient` depends on [AppCheckTokenProvider], not on
/// `firebase_app_check` directly.
class FirebaseAppCheckTokenProvider implements AppCheckTokenProvider {
  const FirebaseAppCheckTokenProvider({Future<void>? ready}) : _ready = ready;

  final Future<void>? _ready;

  @override
  Future<String?> getAppCheckToken() async {
    if (_ready case final ready?) {
      await ready;
    }
    return FirebaseAppCheck.instance.getToken();
  }
}
