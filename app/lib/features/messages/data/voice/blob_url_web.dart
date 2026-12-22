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

@JS('fetch')
external JSPromise<_Response> _fetch(String url);

extension type _Response._(JSObject _) implements JSObject {
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

String makeBlobUrl(Uint8List bytes, String mimeType) => _Url.createObjectURL(
  _Blob([bytes.toJS].toJS, _BlobOptions(type: mimeType)),
);

void dropBlobUrl(String url) => _Url.revokeObjectURL(url);

/// The bytes behind [url], which is then dropped.
Future<Uint8List> takeBlobUrl(String url) async {
  try {
    final response = await _fetch(url).toDart;
    return (await response.arrayBuffer().toDart).toDart.asUint8List();
  } finally {
    dropBlobUrl(url);
  }
}
