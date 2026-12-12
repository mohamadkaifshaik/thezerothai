import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// While [active], closing or reloading the tab shows the browser's own
/// "Leave site? Changes you made may not be saved" prompt
/// (`beforeunload`). Browsers ignore custom text; the prompt is theirs.
class UnloadGuard {
  JSFunction? _listener;

  bool get active => _listener != null;

  set active(bool value) {
    if (value == active) return;
    final window = globalContext;
    if (value) {
      final listener = ((JSObject event) {
        event.callMethod('preventDefault'.toJS);
        // Older browsers need returnValue set to show the prompt.
        event.setProperty('returnValue'.toJS, ''.toJS);
      }).toJS;
      window.callMethod('addEventListener'.toJS, 'beforeunload'.toJS, listener);
      _listener = listener;
    } else {
      window.callMethod(
        'removeEventListener'.toJS,
        'beforeunload'.toJS,
        _listener,
      );
      _listener = null;
    }
  }

  void dispose() => active = false;
}
