import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;
import 'package:fixnum/fixnum.dart' show Int64;

import '../../../core/crypto/crypto_engine.dart';
import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../media/domain/image_processor.dart' show kMaxChatImageBytes;
import '../../media/domain/processed_image.dart';
import 'chat_media_store.dart';

/// The wire name of FEATURE_CHAT_MEDIA (encrypted chat images).
const kFeatureChatMedia = 'chat_media';

/// Shown when a photo is sent to a chat that is not end-to-end encrypted
/// (photos go only inside encrypted messages).
const kPhotosEncryptedOnly = 'Photos can be sent only in encrypted chats.';

/// Said when the server's copy of a file is gone (30 days) and this device has
/// none.
const kChatFileExpired = 'This photo has expired.';

/// How many photos are picked at once.
const kMaxPhotosAtOnce = 10;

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

  @override
  bool operator ==(Object other) =>
      other is ChatScope &&
      other.conversationId == conversationId &&
      other.groupId == groupId;

  @override
  int get hashCode => Object.hash(conversationId, groupId);
}

/// The server half of chat images (`MessagingService` and the signed URLs).
abstract interface class ChatImagesApi {
  Future<pb.CreateChatMediaUploadResponse> createUpload(
    pb.CreateChatMediaUploadRequest request,
  );

  /// A short-lived signed GET URL for one object.
  Future<String> downloadUrl(pb.GetChatMediaDownloadRequest request);

  /// PUT [body] to a signed URL with exactly [headers]. [onProgress] hears how
  /// much of it left, from 0 to 1, where the platform can tell.
  Future<void> put(
    String url,
    Map<String, String> headers,
    Uint8List body, {
    void Function(double sent)? onProgress,
  });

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

/// A photo sealed for a chat: what its message says of it (without an object
/// id yet) and the ciphertext. Holds the key: no `toString`.
class SealedChatImage {
  const SealedChatImage(this.media, this.sealed);

  final pb.MessageMedia media;
  final Uint8List sealed;
}

/// Encrypted chat images (messaging phase 3.7).
///
/// Sending: the picked photo is re-encoded on the device (EXIF and GPS
/// dropped, at most 1600 px and 1 MiB), sealed with a fresh 32-byte
/// AES-256-GCM key ([seal]), and the ciphertext is PUT to a create-only signed
/// URL ([upload]). The [pb.MessageMedia] (object id, key, type, size, BlurHash,
/// size in pixels) goes inside the encrypted message, so only the chat's
/// devices ever hold the key. The server sees the chat, the ciphertext size
/// and the time; never the pixels, the key or the BlurHash.
///
/// Showing: [open] takes the ciphertext from this device's store, else
/// through a signed GET, checks its size, and opens it with the message's key.
/// A downloaded file is kept as it came, encrypted, as long as its message is
/// ([ChatMediaStore]), so it outlives the server's copy. Opened images are only
/// ever in a small memory cache.
class ChatImages {
  ChatImages({
    required ChatImagesApi api,
    required CryptoEngine Function() engine,
    ChatMediaStore? store,
    int cacheBytes = 24 * 1024 * 1024,
  }) : _api = api,
       _engine = engine,
       _store = store,
       _cacheBytes = cacheBytes;

  final ChatImagesApi _api;
  final CryptoEngine Function() _engine;
  final ChatMediaStore? _store;
  final int _cacheBytes;

  final _cache = <String, Uint8List>{};
  final _inFlight = <String, Future<Uint8List>>{};
  var _cachedBytes = 0;

  /// The AEAD's associated data: the format and the content type, so a
  /// ciphertext cannot be shown as another type.
  static Uint8List aad(String mimeType) =>
      Uint8List.fromList(utf8.encode('dzeroth/chat-media/v1|$mimeType'));

  /// Encrypts [image] (already processed for a chat, see `ImagePurpose.chat`)
  /// under a new key.
  Future<SealedChatImage> seal(ProcessedImage image) async {
    final file = await sealFile(image.fullBytes, image.contentType);
    file.media
      ..blurhash = image.blurhash
      ..width = image.width
      ..height = image.height;
    return file;
  }

  /// Encrypts a file of at most 1 MiB under a new key.
  Future<SealedChatImage> sealFile(Uint8List plain, String mime) async {
    if (plain.isEmpty || plain.length > kMaxChatImageBytes) {
      throw const ChatImageException('This is too large to send.');
    }
    final engine = _engine();
    final key = await engine.randomBytes(32);
    final sealed = await engine.seal(key, aad(mime), plain);
    return SealedChatImage(
      pb.MessageMedia(
        mediaKey: key,
        nonce: sealed.sublist(0, 12),
        mimeType: mime,
        sizeBytes: Int64(sealed.length),
      ),
      sealed,
    );
  }

  /// Uploads [sealed] for [scope] and answers its object id. The same
  /// [idempotencyKey] gives the same object, and one that is there already is
  /// not written again, so an upload cut short is simply repeated.
  Future<String> upload(
    ChatScope scope,
    Uint8List sealed, {
    required String idempotencyKey,
    void Function(double sent)? onProgress,
  }) async {
    final answer = await _api.createUpload(
      pb.CreateChatMediaUploadRequest(
        idempotencyKey: idempotencyKey,
        conversationId: scope.conversationId ?? '',
        groupId: scope.groupId ?? '',
        sizeBytes: Int64(sealed.length),
        contentMd5: base64.encode(md5.convert(sealed).bytes),
      ),
    );
    await _api.put(
      answer.uploadUrl,
      answer.uploadHeaders,
      sealed,
      onProgress: onProgress,
    );
    return answer.objectId;
  }

  /// The opened image of [media], from memory, this device or the network.
  /// [messageId] is the message it belongs to: a download is kept for it.
  Future<Uint8List> open(
    ChatScope scope,
    pb.MessageMedia media, {
    String messageId = '',
  }) {
    final id = media.objectId;
    final hit = _cache.remove(id);
    if (hit != null) {
      _cache[id] = hit;
      return Future.value(hit);
    }
    // The block form: an arrow would return the removed future itself, and
    // whenComplete would wait on it forever.
    return _inFlight[id] ??= _load(scope, media, messageId).whenComplete(() {
      _inFlight.remove(id);
    });
  }

  /// The opened image of [media] when it is in memory now.
  Uint8List? cached(pb.MessageMedia media) => _cache[media.objectId];

  Future<Uint8List> _load(
    ChatScope scope,
    pb.MessageMedia media,
    String messageId,
  ) async {
    final id = media.objectId;
    Uint8List? kept;
    try {
      kept = await _store?.read(id);
    } on Object {
      kept = null; // the vault is closing: ask the server
    }
    if (kept != null) {
      try {
        return await _open(media, kept);
      } on ChatImageException {
        // Not the file it should be: the server's copy decides.
      }
    }
    final url = await _api.downloadUrl(
      pb.GetChatMediaDownloadRequest(
        conversationId: scope.conversationId ?? '',
        groupId: scope.groupId ?? '',
        objectId: id,
      ),
    );
    final sealed = await _api.get(url, maxBytes: media.sizeBytes.toInt());
    final plain = await _open(media, sealed);
    if (messageId.isNotEmpty) {
      // No room, no vault: the photo shows all the same.
      unawaited(
        Future(() async => _store?.keep(scope, messageId, id, sealed))
            .then((_) {}, onError: (Object _) {}),
      );
    }
    return plain;
  }

  Future<Uint8List> _open(pb.MessageMedia media, Uint8List sealed) async {
    if (sealed.length != media.sizeBytes.toInt()) {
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
    remember(media.objectId, plain);
    return plain;
  }

  /// Keeps an opened image in memory under [id]: the sender sees its own photo
  /// at once.
  void remember(String id, Uint8List bytes) {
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
