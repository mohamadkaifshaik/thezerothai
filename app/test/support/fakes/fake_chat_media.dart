import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/chat_media_sends.dart';
import 'package:dzeroth/features/messages/domain/chat_media_store.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter/painting.dart' show HSVColor;
import 'package:image/image.dart' as img;

import 'fake_crypto_engine.dart';

/// The [length] bytes of an upload, which has to say how many there are.
Future<Uint8List> allBytes(Stream<Uint8List> body, int length) async {
  final out = BytesBuilder();
  await body.forEach(out.add);
  if (out.length != length) throw StateError('${out.length} is not $length');
  return out.takeBytes();
}

/// [ChatMediaStore] in memory.
class MemoryChatMediaStore implements ChatMediaStore {
  final files = <String, Uint8List>{};
  final saved = <String, StoredChatMediaSend>{};

  @override
  Future<Uint8List?> read(String objectId, {int part = 0}) async =>
      files['$objectId#$part'];

  @override
  Future<void> keep(
    ChatScope scope,
    String messageId,
    String objectId,
    Uint8List sealed, {
    int part = 0,
  }) async => files['$objectId#$part'] = sealed;

  @override
  Future<List<StoredChatMediaSend>> sends() async => [...saved.values];

  @override
  Future<void> putSend(StoredChatMediaSend send, List<Uint8List> parts) async {
    saved[send.localId] = send;
    for (final (i, part) in parts.indexed) {
      files['${send.localId}#$i'] = part;
    }
  }

  @override
  Future<void> nameSend(
    String localId,
    String objectId,
    Uint8List content,
  ) async {
    for (var i = 0; files.containsKey('$localId#$i'); i++) {
      files['$objectId#$i'] = files.remove('$localId#$i')!;
    }
  }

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

  /// Where each download started and how much it wanted.
  final ranges = <(int?, int)>[];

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
    Stream<Uint8List> body,
    int length, {
    void Function(double sent)? onProgress,
  }) async {
    if (uploads.isNotEmpty) await uploads.removeAt(0)(onProgress);
    objects[url] = await allBytes(body, length);
  }

  @override
  Future<Uint8List> get(String url, {required int maxBytes, int? from}) async {
    ranges.add((from, maxBytes));
    final all = objects[url];
    if (all == null) throw const ChatImageException(kChatFileExpired);
    return from == null
        ? all
        : Uint8List.sublistView(
            all,
            from,
            math.min(all.length, from + maxBytes),
          );
  }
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

/// The start of a PNG whose header declares [width] by [height] pixels: all
/// that is read of a chat photo before it is shown.
Uint8List pngOf(int width, int height) {
  final header = ByteData(33)
    ..setUint64(0, 0x89504E470D0A1A0A)
    ..setUint32(8, 13)
    ..setUint32(12, 0x49484452)
    ..setUint32(16, width)
    ..setUint32(20, height)
    ..setUint32(24, 0x08020000);
  return header.buffer.asUint8List();
}
