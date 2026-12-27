/// The photo and the video editor, for whoever opens them. The web app loads
/// them when a photo or a video is added, so that they are not in everybody's
/// first download; elsewhere they are part of the app. Both sides declare the
/// same functions.
library;

export 'media_editors_io.dart'
    if (dart.library.js_interop) 'media_editors_web.dart';
export 'photo_edit_result.dart';
