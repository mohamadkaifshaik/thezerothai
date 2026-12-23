import 'dart:typed_data';

const bool photoDownloadAvailable = false;

void startPhotoDownload(Uint8List jpeg, String name) =>
    throw UnsupportedError('Only a browser downloads a photo.');
