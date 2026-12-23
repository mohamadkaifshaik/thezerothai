import 'dart:async';
import 'dart:js_interop';

// Hand-written interop, as the app's other web files: only what is used here.

@JS('document')
external _Document get _document;

extension type _Document._(JSObject _) implements JSObject {
  external _Element get documentElement;
  external JSObject? get fullscreenElement;
  external JSPromise<JSAny?> exitFullscreen();
  external void addEventListener(String type, JSFunction listener);
  external void removeEventListener(String type, JSFunction listener);
}

extension type _Element._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> requestFullscreen();
}

void requestFullScreen({required bool on}) {
  if (on == (_document.fullscreenElement != null)) return;
  unawaited(_request(on));
}

Future<void> _request(bool on) async {
  try {
    await (on
            ? _document.documentElement.requestFullscreen()
            : _document.exitFullscreen())
        .toDart;
  } on Object {
    // Not supported or not allowed (an iPhone's browser, a frame): the clip
    // still fills the page.
  }
}

void Function() listenFullScreenLeft(void Function() onLeft) {
  void changed(JSAny _) {
    if (_document.fullscreenElement == null) onLeft();
  }

  final listener = changed.toJS;
  _document.addEventListener('fullscreenchange', listener);
  return () => _document.removeEventListener('fullscreenchange', listener);
}
