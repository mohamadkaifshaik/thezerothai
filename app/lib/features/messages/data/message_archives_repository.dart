import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;
import 'package:fixnum/fixnum.dart' show Int64;

import 'dart:convert' show base64Encode;

import '../../../core/feature_flags/service_feature_gate.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/app_exception.dart';
import '../../../gen/dzeroth/keys/v1/keys.pb.dart' as kpb;
import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../keys/data/keys_repository.dart';
import '../domain/chat_images.dart';
import '../domain/history/message_history.dart';
import 'messaging_repository.dart' show kMlsRpcTimeout;

/// [ArchiveApi] over `MessagingService` (behind the `history_transfer` flag's
/// gate). The files go as those of chats do ([files]): to the signed URLs, with
/// no auth header. Logs nothing.
class MessageArchivesRepository implements ArchiveApi {
  MessageArchivesRepository({
    required ApiClient apiClient,
    required ServiceFeatureGate gate,
    required ChatImagesApi files,
  }) : _api = apiClient,
       _gate = gate,
       _files = files;

  final ApiClient _api;
  final ServiceFeatureGate _gate;
  final ChatImagesApi _files;

  Future<T> _call<T>(Future<T> Function() call) => _gate.run(
    () => call().timeout(
      kMlsRpcTimeout,
      onTimeout: () => throw const NetworkException('timed out'),
    ),
  );

  @override
  Future<void> upload(String archiveId, int file, Uint8List sealed) async {
    final to = await _call(
      () => _api.messaging.createArchiveUpload(
        pb.CreateArchiveUploadRequest(
          archiveId: archiveId,
          file: file,
          sizeBytes: Int64(sealed.length),
          contentMd5: base64Encode(md5.convert(sealed).bytes),
        ),
      ),
    );
    await _files.put(
      to.uploadUrl,
      to.uploadHeaders,
      Stream.value(sealed),
      sealed.length,
    );
  }

  @override
  Future<void> offer(pb.OfferArchiveRequest request) =>
      _call(() => _api.messaging.offerArchive(request));

  @override
  Future<List<pb.Archive>> list(String deviceId) => _call(
    () async => (await _api.messaging.listArchives(
      pb.ListArchivesRequest(deviceId: deviceId),
    )).archives,
  );

  @override
  Future<Uint8List> download(
    String archiveId,
    String deviceId,
    int file, {
    required int maxBytes,
  }) async {
    final url = await _call(
      () async => (await _api.messaging.getArchiveDownload(
        pb.GetArchiveDownloadRequest(
          archiveId: archiveId,
          deviceId: deviceId,
          file: file,
        ),
      )).url,
    );
    return _files.get(url, maxBytes: maxBytes);
  }

  @override
  Future<void> delete(String archiveId) => _call(
    () => _api.messaging.deleteArchive(
      pb.DeleteArchiveRequest(archiveId: archiveId),
    ),
  );
}

/// [OwnKeys] over the key directory.
class DirectoryOwnKeys implements OwnKeys {
  DirectoryOwnKeys(this._keys, {required this.ownUserId, required this.newKey});

  final KeysRepository _keys;
  final String Function() ownUserId;
  final String Function() newKey;

  @override
  Future<List<kpb.KeyDevice>> devices() async =>
      (await _keys.listMine()).devices;

  @override
  Future<List<kpb.ClaimedKeyPackage>> claim(String exceptDeviceId) async =>
      (await _keys.claim(
        userId: ownUserId(),
        excludeDeviceId: exceptDeviceId,
        idempotencyKey: newKey(),
      )).keyPackages;
}
