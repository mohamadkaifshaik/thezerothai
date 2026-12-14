// Web stub for `package:google_sign_in/google_sign_in.dart`.
// On web, AuthRepository uses Firebase Auth's `signInWithPopup` directly and
// never calls GoogleSignIn; stubbing the types here keeps `google_sign_in` and
// `google_sign_in_web` out of `main.dart.js`.

enum GoogleSignInExceptionCode { canceled, unknownError }

class GoogleSignInException implements Exception {
  const GoogleSignInException({
    required this.code,
    this.description,
  });

  final GoogleSignInExceptionCode code;
  final String? description;
}

class GoogleSignInAuthentication {
  const GoogleSignInAuthentication({this.idToken});
  final String? idToken;
}

class GoogleSignInAccount {
  const GoogleSignInAccount();
  GoogleSignInAuthentication get authentication =>
      const GoogleSignInAuthentication();
}

class GoogleSignIn {
  GoogleSignIn._();
  static final GoogleSignIn instance = GoogleSignIn._();

  Future<void> initialize({String? clientId, String? serverClientId}) async {}
  bool supportsAuthenticate() => false;
  Future<GoogleSignInAccount> authenticate() =>
      throw UnsupportedError('GoogleSignIn is not used on web');
  Future<void> signOut() async {}
}
