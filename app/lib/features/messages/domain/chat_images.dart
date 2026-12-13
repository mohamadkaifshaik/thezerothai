import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;
import 'package:fixnum/fixnum.dart' show Int64;

import '../../../core/crypto/crypto_engine.dart';
import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../media/domain/image_processor.dart' show kMaxChatImageBytes;
import '../../media/domain/processed_image.dart';
import 'e2ee/sender/message_content_codec.dart' show validMessageMedia;

/// The wire name of FEATURE_CHAT_MEDIA (encrypted chat images).
const kFeatureChatMedia = 'chat_media';

/// Shown when a photo is sent to a chat that is not end-to-end encrypted
/// (photos go only inside encrypted messages).
const kPhotosEncryptedOnly = 'Photos can be sent only in encrypted chats.';

/// The longest caption sent with a photo, in UTF-8 bytes (the message,
/// photo included, must stay under 4096 bytes).
const kMaxPhotoCaptionBytes = 1024;

/// [text] as a photo's caption: itself when it fits [kMaxPhotoCaptionBytes],
/// else '' (the text then stays in the field to send on its own).
String photoCaptionOf(String text) =>
    utf8.encode(text).length <= kMaxPhotoCaptionBytes ? text : '';

/// The chat an image belongs to: exactly one of a 1:1 [conversationId] or a
/// [groupId]. The server scopes object ids to it and serves an image only to
/// the chat's members.
class ChatScope {
  const ChatScope.conversation(String this.conversationId) : groupId = null;
  const ChatScope.group(String this.groupId) : conversationId = null;

  final String? conversationId;
  final String? groupId;
}

/// The server half of chat images (`MessagingService` and the signed URLs).
abstract interface class ChatImagesApi {
  Future<pb.CreateChatMediaUploadResponse> createUpload(
    pb.CreateChatMediaUploadRequest request,
  );

  /// A short-lived signed GET URL for one object.
  Future<String> downloadUrl(pb.GetChatMediaDownloadRequest request);

  /// PUT [body] to a signed URL with exactly [headers].
  Future<void> put(String url, Map<String, String> headers, Uint8List body);

  /// GET a signed URL; at most [maxBytes] bytes.
  Future<Uint8List> get(String url, {required int maxBytes});
}

/// Why an image could not be sent or shown.
class ChatImageException implements Exception {
  const ChatImageException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Encrypted chat images (messaging phase 3.7).
///
/// Sending: the picked photo is re-encoded on the device (EXIF and GPS
/// dropped, at most 1600 px and 1 MiB), sealed with a fresh 32-byte
/// AES-256-GCM key, and the ciphertext is PUT to a create-only signed URL.
/// The returned [pb.MessageMedia] (object id, key, type, size, BlurHash,
/// size in pixels) goes inside the encrypted message, so only the chat's
/// devices ever hold the key. The server sees the chat, the ciphertext size
/// and the time; never the pixels, the key or the BlurHash.
///
/// Showing: [open] fetches the ciphertext through a signed GET, checks its
/// size, and opens it with the message's key. Opened images stay in a small
/// memory cache (never on disk), so scrolling back does not fetch again.
class ChatImages {
  ChatImages({
    required ChatImagesApi api,
    required CryptoEngine Function() engine,
    required String Function() newKey,
    int cacheBytes = 24 * 1024 * 1024,
  }) : _api = api,
       _engine = engine,
       _newKey = newKey,
       _cacheBytes = cacheBytes;

  final ChatImagesApi _api;
  final CryptoEngine Function() _engine;
  final String Function() _newKey;
  final int _cacheBytes;

  final _cache = <String, Uint8List>{};
  final _inFlight = <String, Future<Uint8List>>{};
  var _cachedBytes = 0;

  /// The AEAD's associated data: the format and the content type, so a
  /// ciphertext cannot be shown as another type.
  static Uint8List aad(String mimeType) =>
      Uint8List.fromList(utf8.encode('dzeroth/chat-media/v1|$mimeType'));

  /// Encrypts and uploads [image] (already processed for a chat, see
  /// `ImagePurpose.chat`) for [scope]; returns what the message carries.
  Future<pb.MessageMedia> upload(ChatScope scope, ProcessedImage image) async {
    final plain = image.fullBytes;
    if (plain.isEmpty || plain.length > kMaxChatImageBytes) {
      throw const ChatImageException('This photo is too large to send.');
    }
    final mime = image.contentType;
    final engine = _engine();
    final key = await engine.randomBytes(32);
    final sealed = await engine.seal(key, aad(mime), plain);
    final answer = await _api.createUpload(
      pb.CreateChatMediaUploadRequest(
        idempotencyKey: _newKey(),
        conversationId: scope.conversationId ?? '',
        groupId: scope.groupId ?? '',
        sizeBytes: Int64(sealed.length),
        contentMd5: base64.encode(md5.convert(sealed).bytes),
      ),
    );
    await _api.put(answer.uploadUrl, answer.uploadHeaders, sealed);
    final media = pb.MessageMedia(
      objectId: answer.objectId,
      mediaKey: key,
      nonce: sealed.sublist(0, 12),
      mimeType: mime,
      sizeBytes: Int64(sealed.length),
      blurhash: image.blurhash,
      width: image.width,
      height: image.height,
    );
    if (!validMessageMedia(media)) {
      throw const ChatImageException('The photo could not be sent.');
    }
    // The sender sees its own photo at once, without a download.
    _remember(media.objectId, plain);
    return media;
  }

  /// The opened image of [media], from memory or the network.
  Future<Uint8List> open(ChatScope scope, pb.MessageMedia media) {
    final id = media.objectId;
    final hit = _cache.remove(id);
    if (hit != null) {
      _cache[id] = hit;
      return Future.value(hit);
    }
    // The block form: an arrow would return the removed future itself, and
    // whenComplete would wait on it forever.
    return _inFlight[id] ??= _fetch(scope, media).whenComplete(() {
      _inFlight.remove(id);
    });
  }

  /// The opened image of [media] when it is in memory now.
  Uint8List? cached(pb.MessageMedia media) => _cache[media.objectId];

  Future<Uint8List> _fetch(ChatScope scope, pb.MessageMedia media) async {
    final url = await _api.downloadUrl(
      pb.GetChatMediaDownloadRequest(
        conversationId: scope.conversationId ?? '',
        groupId: scope.groupId ?? '',
        objectId: media.objectId,
      ),
    );
    final size = media.sizeBytes.toInt();
    final sealed = await _api.get(url, maxBytes: size);
    if (sealed.length != size) {
      throw const ChatImageException('This photo is damaged.');
    }
    final Uint8List plain;
    try {
      plain = await _engine().open(
        Uint8List.fromList(media.mediaKey),
        aad(media.mimeType),
        sealed,
      );
    } on Object {
      throw const ChatImageException('This photo is damaged.');
    }
    _remember(media.objectId, plain);
    return plain;
  }

  void _remember(String id, Uint8List bytes) {
    if (bytes.length > _cacheBytes) return;
    final old = _cache.remove(id);
    if (old != null) _cachedBytes -= old.length;
    _cache[id] = bytes;
    _cachedBytes += bytes.length;
    while (_cachedBytes > _cacheBytes && _cache.isNotEmpty) {
      final first = _cache.keys.first;
      _cachedBytes -= _cache.remove(first)!.length;
    }
  }

  /// Forgets every opened image (sign-out).
  void clear() {
    _cache.clear();
    _cachedBytes = 0;
  }
}
