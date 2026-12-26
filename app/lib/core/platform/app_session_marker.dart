import 'package:flutter/foundation.dart' show kIsWeb;

import 'app_session_marker_stub.dart'
    if (dart.library.js_interop) 'app_session_marker_web.dart';

/// Tells the server that somebody is signed in to the web app here: a reload
/// of a shared page (`/post/...`, `/profile/...`) then goes back into the app
/// instead of to the page a visitor sees (backend/internal/webpreview,
/// `appSession`). It says only that, never who. Does nothing outside the web.
void markAppSession({required bool signedIn}) {
  if (kIsWeb) writeCookie(appSessionCookie(signedIn: signedIn));
}

/// `__session` is the one cookie Firebase Hosting passes on, and part of its
/// cache key.
String appSessionCookie({required bool signedIn}) =>
    '__session=${signedIn ? 'app' : ''}; Path=/; '
    'Max-Age=${signedIn ? 31536000 : 0}; SameSite=Lax; Secure';
