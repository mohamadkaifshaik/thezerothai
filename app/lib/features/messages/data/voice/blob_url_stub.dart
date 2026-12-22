import 'dart:typed_data';

String makeBlobUrl(Uint8List bytes, String mimeType) =>
    throw UnsupportedError('web only');

void dropBlobUrl(String url) => throw UnsupportedError('web only');

/// The bytes behind [url], which is then dropped.
Future<Uint8List> takeBlobUrl(String url) => throw UnsupportedError('web only');
