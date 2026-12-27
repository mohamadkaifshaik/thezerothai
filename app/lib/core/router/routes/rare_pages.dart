/// Pages that few people open. The web app loads each when it is opened, so
/// that it is not in everybody's first download; elsewhere they are part of
/// the app and there at once. Both sides declare the same functions.
library;

export 'rare_pages_io.dart' if (dart.library.js_interop) 'rare_pages_web.dart';
