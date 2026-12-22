/// Files a browser keeps in memory, by their address. Web only.
library;

export 'blob_url_stub.dart' if (dart.library.js_interop) 'blob_url_web.dart';
