import 'dart:js_interop';

extension on JSString {
  external JSString normalize(JSString form);
}

/// [text] in Normalization Form C.
String nfc(String text) => text.toJS.normalize('NFC'.toJS).toDart;
