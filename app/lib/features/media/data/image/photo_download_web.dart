import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

// Hand-written interop, as the app's other web files: only what is used here.

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external factory _Blob(JSArray<JSAny> parts, _BlobOptions options);
}

extension type _BlobOptions._(JSObject _) implements JSObject {
  external factory _BlobOptions({String type});
}

@JS('URL')
extension type _Url._(JSObject _) implements JSObject {
  external static String createObjectURL(JSObject object);
  external static void revokeObjectURL(String url);
}

@JS('document.createElement')
external _Anchor _createElement(String tag);

extension type _Anchor._(JSObject _) implements JSObject {
  external set href(String value);
  external set download(String value);
  external void click();
}

const bool photoDownloadAvailable = true;

void startPhotoDownload(Uint8List jpeg, String name) {
  final url = _Url.createObjectURL(
    _Blob([jpeg.toJS].toJS, _BlobOptions(type: 'image/jpeg')),
  );
  _createElement('a')
    ..href = url
    ..download = name
    ..click();
  // The browser reads the link after this call.
  Timer(const Duration(minutes: 1), () => _Url.revokeObjectURL(url));
}
