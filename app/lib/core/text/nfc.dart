/// Unicode normalisation (NFC), as the server does it before it counts or
/// compares a text.
///
/// The browser has its own; the tables of `unorm_dart`, which the other
/// platforms use, are over 600 KB of the web app's main script.
library;

export 'nfc_io.dart' if (dart.library.js_interop) 'nfc_web.dart';
