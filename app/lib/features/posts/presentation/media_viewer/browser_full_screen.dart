import 'browser_full_screen_stub.dart'
    if (dart.library.js_interop) 'browser_full_screen_web.dart';

/// Asks the browser to give the page the whole screen, or to take it back.
/// Does nothing outside a browser, or in one that refuses.
void setBrowserFullScreen({required bool on}) => requestFullScreen(on: on);

/// Calls [onLeft] when the browser itself ends full screen (Escape goes to
/// the browser, not to the page). Call the result to stop listening.
void Function() listenBrowserFullScreenLeft(void Function() onLeft) =>
    listenFullScreenLeft(onLeft);
