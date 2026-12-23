import 'dart:typed_data';

import 'package:dzeroth/features/media/data/image/image_picker_service.dart';
import 'package:dzeroth/features/media/data/image/recent_photos_source.dart';

import '../fixtures/media_fixtures.dart';

/// A photo library of [count] photos tagged 'a', 'b', ...: the composer's
/// fake processor reads the tag from the first byte. Thumbnails are null so
/// the strip draws its placeholder (no image decoding in a widget test).
class FakeRecentPhotos implements RecentPhotosSource {
  FakeRecentPhotos({
    this.state = RecentPhotosAccess.granted,
    this.afterRequest = RecentPhotosAccess.granted,
    int count = 5,
  }) : photos = [
         for (var i = 0; i < count; i++)
           RecentPhoto(
             id: 'p$i',
             loadThumbnail: () async => null,
             loadBytes: () async => imageBytes(String.fromCharCode(97 + i)),
           ),
       ];

  RecentPhotosAccess state;
  final RecentPhotosAccess afterRequest;
  final List<RecentPhoto> photos;
  int requests = 0;
  int manages = 0;
  int settings = 0;

  @override
  Future<RecentPhotosAccess> access() async => state;

  @override
  Future<RecentPhotosAccess> requestAccess() async {
    requests++;
    return state = afterRequest;
  }

  @override
  Future<List<RecentPhoto>> recent({int count = 30}) async =>
      photos.take(count).toList();

  @override
  Future<void> manageLimited() async => manages++;

  @override
  Future<void> openSettings() async => settings++;
}

class FakeCamera implements CameraPhotoService {
  Uint8List? next;
  int shots = 0;

  @override
  Future<Uint8List?> takePhoto() async {
    shots++;
    return next;
  }
}
