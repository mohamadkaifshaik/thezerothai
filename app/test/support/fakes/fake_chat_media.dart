import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/chat_media_sends.dart';
import 'package:dzeroth/features/messages/domain/chat_media_store.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter/painting.dart' show HSVColor;
import 'package:image/image.dart' as img;

import 'fake_crypto_engine.dart';

/// [ChatMediaStore] in memory.
class MemoryChatMediaStore implements ChatMediaStore {
  final files = <String, Uint8List>{};
  final saved = <String, StoredChatMediaSend>{};

  @override
  Future<Uint8List?> read(String objectId) async => files[objectId];

  @override
  Future<void> keep(
    ChatScope scope,
    String messageId,
    String objectId,
    Uint8List sealed,
  ) async => files[objectId] = sealed;

  @override
  Future<List<StoredChatMediaSend>> sends() async => [...saved.values];

  @override
  Future<void> putSend(StoredChatMediaSend send, Uint8List sealed) async {
    saved[send.localId] = send;
    files[send.localId] = sealed;
  }

  @override
  Future<void> nameSend(
    String localId,
    String objectId,
    Uint8List content,
  ) async => files[objectId] = files.remove(localId)!;

  @override
  Future<void> deleteSend(String localId) async => saved.remove(localId);

  @override
  Future<void> sweep() async {}
}

/// The server of chat photos in memory. Each upload does what the next entry
/// of [uploads] says; without one it succeeds.
class ScriptedChatImagesApi implements ChatImagesApi {
  final objects = <String, Uint8List>{};
  final uploads = <Future<void> Function(void Function(double sent)? told)>[];
  int asked = 0;

  @override
  Future<pb.CreateChatMediaUploadResponse> createUpload(
    pb.CreateChatMediaUploadRequest request,
  ) async {
    asked++;
    final chat = request.groupId.isEmpty
        ? 'c/${request.conversationId}'
        : 'g/${request.groupId}';
    final id = '$chat/${request.idempotencyKey}';
    return pb.CreateChatMediaUploadResponse(objectId: id, uploadUrl: id);
  }

  @override
  Future<String> downloadUrl(pb.GetChatMediaDownloadRequest request) async =>
      request.objectId;

  @override
  Future<void> put(
    String url,
    Map<String, String> headers,
    Uint8List body, {
    void Function(double sent)? onProgress,
  }) async {
    if (uploads.isNotEmpty) await uploads.removeAt(0)(onProgress);
    objects[url] = body;
  }

  @override
  Future<Uint8List> get(String url, {required int maxBytes}) async =>
      objects[url] ??
      (throw const ChatImageException('This photo has expired.'));
}

/// The photos on their way, in memory. [delivered] lists what the chats got.
class FakeChatMedia {
  FakeChatMedia({DateTime Function() now = DateTime.now}) {
    images = ChatImages(api: api, engine: FakeCryptoEngine.new, store: store);
    sends = ChatMediaSends(
      images: images,
      store: store,
      deliver: (scope, id, content) async => delivered.add((scope, content)),
      newId: () => 'local-photo-${_ids++}',
      now: now,
    );
  }

  var _ids = 0;
  final store = MemoryChatMediaStore();
  final api = ScriptedChatImagesApi();
  final delivered = <(ChatScope, pb.MessageContent)>[];
  late final ChatImages images;
  late final ChatMediaSends sends;
}

/// A photo that is easy to tell from another: a gradient of [hue] degrees.
ProcessedImage testPhoto(int hue, {int width = 400, int height = 300}) {
  final image = img.Image(width: width, height: height);
  for (final p in image) {
    final c = HSVColor.fromAHSV(
      1,
      hue + 0.0,
      0.6,
      0.4 + 0.5 * p.y / height,
    ).toColor();
    p.setRgb(c.r * 255, c.g * 255, c.b * 255);
  }
  return ProcessedImage(
    fullBytes: Uint8List.fromList(img.encodePng(image)),
    thumbBytes: Uint8List(0),
    width: width,
    height: height,
    fullMd5: '',
    thumbMd5: '',
    blurhash: '',
    contentType: 'image/png',
  );
}
