// Asks the browser to confirm before the tab closes or reloads while an
// article has changes that are not saved yet (web only; a no-op elsewhere,
// where the system back is handled by PopScope).
export 'unload_guard_stub.dart'
    if (dart.library.js_interop) 'unload_guard_web.dart';
