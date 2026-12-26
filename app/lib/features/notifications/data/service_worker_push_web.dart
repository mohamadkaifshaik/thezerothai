import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// What the page's service worker posts to it, as Dart values. Listens while
/// somebody does.
Stream<Object?> serviceWorkerMessages() {
  final navigator = globalContext.getProperty<JSObject?>('navigator'.toJS);
  final workers = navigator?.getProperty<JSObject?>('serviceWorker'.toJS);
  // An insecure origin or a private window has none.
  if (workers == null) return const Stream.empty();
  JSFunction? listener;
  late final StreamController<Object?> messages;
  messages = StreamController.broadcast(
    onListen: () {
      listener = ((JSObject event) {
        messages.add(event.getProperty<JSAny?>('data'.toJS).dartify());
      }).toJS;
      workers
        ..callMethod('addEventListener'.toJS, 'message'.toJS, listener)
        // With addEventListener the queue has to be opened by hand.
        ..callMethod('startMessages'.toJS);
    },
    onCancel: () {
      workers.callMethod('removeEventListener'.toJS, 'message'.toJS, listener);
      listener = null;
    },
  );
  return messages.stream;
}
