import 'dart:typed_data';

import 'photo_download_stub.dart'
    if (dart.library.js_interop) 'photo_download_web.dart';

/// Whether this is a browser, where a photo is saved by downloading it.
bool get canDownloadPhoto => photoDownloadAvailable;

/// Downloads [jpeg] as [name] through the browser.
void downloadPhoto(Uint8List jpeg, String name) =>
    startPhotoDownload(jpeg, name);
