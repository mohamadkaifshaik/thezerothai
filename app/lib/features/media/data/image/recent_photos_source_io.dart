import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:photo_manager/photo_manager.dart';

import '../../../../core/platform/system_settings.dart';

import 'recent_photos_source.dart';

/// iOS only: `photo_manager`. Android has no strip (null): reading the library
/// needs READ_MEDIA_IMAGES, which Google Play grants only where the system
/// photo picker is not enough. There the composer's Gallery tool opens that
/// picker. Desktop has none either.
RecentPhotosSource? createRecentPhotosSource() =>
    Platform.isIOS ? PhotoManagerRecentPhotos() : null;

/// Reads the newest images of the device library through `photo_manager`.
/// Photos only (no videos), no location data asked for.
class PhotoManagerRecentPhotos implements RecentPhotosSource {
  static const _option = PermissionRequestOption(
    androidPermission: AndroidPermission(
      type: RequestType.image,
      mediaLocation: false,
    ),
  );

  /// The thumbnail edge in pixels: a 104 dp tile at up to about 2.3x.
  static const _thumbEdge = 240;

  /// The attached photo's longer edge, as [PlatformImagePickerService].
  static const _maxEdge = 2048;

  @override
  Future<RecentPhotosAccess> access() async =>
      _map(await PhotoManager.getPermissionState(requestOption: _option));

  @override
  Future<RecentPhotosAccess> requestAccess() async =>
      _map(await PhotoManager.requestPermissionExtend(requestOption: _option));

  @override
  Future<List<RecentPhoto>> recent({int count = 30}) async {
    if (await access() == RecentPhotosAccess.denied) return const [];
    final assets = await PhotoManager.getAssetListPaged(
      page: 0,
      pageCount: count,
      type: RequestType.image,
      filterOption: FilterOptionGroup(
        orders: const [
          OrderOption(type: OrderOptionType.createDate, asc: false),
        ],
      ),
    );
    return [
      for (final asset in assets)
        RecentPhoto(
          id: asset.id,
          loadThumbnail: () => asset.thumbnailDataWithSize(
            const ThumbnailSize.square(_thumbEdge),
            quality: 85,
          ),
          loadBytes: () => _attachable(asset),
        ),
    ];
  }

  /// A JPEG at most [_maxEdge] on its longer side: the library's original
  /// may be HEIC, which the photo processor cannot decode.
  static Future<Uint8List?> _attachable(AssetEntity asset) {
    final w = asset.orientatedWidth, h = asset.orientatedHeight;
    final longer = math.max(w, h);
    final scale = longer > _maxEdge ? _maxEdge / longer : 1.0;
    return asset.thumbnailDataWithSize(
      ThumbnailSize(
        math.max(1, (w * scale).round()),
        math.max(1, (h * scale).round()),
      ),
      quality: 95,
    );
  }

  @override
  Future<void> manageLimited() =>
      PhotoManager.presentLimited(type: RequestType.image);

  @override
  Future<void> openSettings() => openSystemSettings();

  static RecentPhotosAccess _map(PermissionState state) => switch (state) {
    PermissionState.authorized => RecentPhotosAccess.granted,
    PermissionState.limited => RecentPhotosAccess.limited,
    _ => RecentPhotosAccess.denied,
  };
}
