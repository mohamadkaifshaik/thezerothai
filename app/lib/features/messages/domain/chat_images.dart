import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;
import 'package:fixnum/fixnum.dart' show Int64;

import '../../../core/crypto/crypto_engine.dart';
import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../media/domain/image_preflight.dart' show probeImageDims;
import '../../media/domain/image_processor.dart' show kMaxChatImageBytes;
import '../../media/domain/processed_image.dart';
import 'chat_file_format.dart';
import 'chat_media_store.dart';

/// The wire name of FEATURE_CHAT_MEDIA (encrypted chat images).
const kFeatureChatMedia = 'chat_media';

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

  /// PUT [body], [length] bytes, to a signed URL with exactly [headers].
  /// [onProgress] hears how much of it left, from 0 to 1, where the platform
  /// can tell.
  Future<void> put(
    String url,
    Map<String, String> headers,
    Stream<Uint8List> body,
    int length, {
    void Function(double sent)? onProgress,
  });

  /// GET a signed URL; at most [maxBytes] bytes. [from]: only those from there
  /// on.
  Future<Uint8List> get(String url, {required int maxBytes, int? from});
}

/// Why an image could not be sent or shown.
class ChatImageException implements Exception {
  const ChatImageException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// The most pixels a photo from a chat, or a video's still, may unpack to
/// (64 MB in memory). The app sends 1600 px a side at most.
const kMaxChatPhotoPixels = 4096 * 4096;

/// [bytes] when they may be shown as a photo. The server cannot look into an
/// encrypted chat, and a small file can declare billions of pixels, so the size
/// is read from the file itself, not from the message, before anything unpacks
/// it. A header this app cannot read is none that it sends.
Uint8List checkedChatPhoto(Uint8List bytes) {
  final dims = probeImageDims(bytes);
  if (dims == null ||
      dims.width <= 0 ||
      dims.height <= 0 ||
      dims.width * dims.height > kMaxChatPhotoPixels) {
    throw const ChatImageException('This photo is damaged.');
  }
  return bytes;
}

/// A file sealed for a chat: what its message says of it (without an object
/// id yet) and the ciphertext, in parts. Holds the key: no `toString`.
class SealedChatFile {
  const SealedChatFile(this.media, this.pieces);

  final pb.MessageMedia media;
  final List<Uint8List> pieces;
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

  /// Encrypts [image] (already processed for a chat, see `ImagePurpose.chat`)
  /// under a new key.
  Future<SealedChatFile> seal(ProcessedImage image) async {
    final file = await sealFile(image.fullBytes, image.contentType);
    file.media
      ..blurhash = image.blurhash
      ..width = image.width
      ..height = image.height;
    return file;
  }

  /// Encrypts bytes of at most 1 MiB under a new key.
  Future<SealedChatFile> sealFile(Uint8List plain, String mime) async {
    if (plain.length > kMaxChatImageBytes) {
      throw const ChatImageException('This is too large to send.');
    }
    return sealParts(mime, plain.length, (from, to) async => plain);
  }

  /// Encrypts a file of [length] bytes under a new key, a part at a time:
  /// [read] gives the bytes from `from` up to `to`.
  Future<SealedChatFile> sealParts(
    String mime,
    int length,
    Future<Uint8List> Function(int from, int to) read, {
    int maxBytes = kMaxChatFileBytes,
  }) async {
    if (length <= 0 || length > maxBytes) {
      throw const ChatImageException('This is too large to send.');
    }
    final engine = _engine();
    final key = await engine.randomBytes(32);
    final count = chatFileParts(length);
    final parts = <Uint8List>[];
    for (var i = 0; i < count; i++) {
      final from = i * kChatFilePart;
      final to = math.min(length, from + kChatFilePart);
      final plain = await read(from, to);
      // It changed while it was read.
      if (plain.length != to - from) {
        throw const ChatImageException('This file could not be read.');
      }
      parts.add(await engine.seal(key, chatFileAad(mime, i, count), plain));
    }
    return SealedChatFile(
      pb.MessageMedia(
        mediaKey: key,
        nonce: parts.first.sublist(0, 12),
        mimeType: mime,
        sizeBytes: Int64(sealedChatFileSize(length)),
      ),
      parts,
    );
  }

  /// Uploads a sealed file of [size] bytes for [scope] and answers its object
  /// id; [part] reads its parts, twice each. The same [idempotencyKey] gives the
  /// same object, and one that is there already is not written again, so an
  /// upload cut short is simply repeated.
  Future<String> upload(
    ChatScope scope,
    int size,
    Future<Uint8List> Function(int part) part, {
    required String idempotencyKey,
    void Function(double sent)? onProgress,
  }) async {
    final count = sealedChatFileParts(size);
    Stream<Uint8List> all() async* {
      for (var i = 0; i < count; i++) {
        yield await part(i);
      }
    }

    final answer = await _api.createUpload(
      pb.CreateChatMediaUploadRequest(
        idempotencyKey: idempotencyKey,
        conversationId: scope.conversationId ?? '',
        groupId: scope.groupId ?? '',
        sizeBytes: Int64(size),
        contentMd5: base64.encode((await md5.bind(all()).first).bytes),
      ),
    );
    await _api.put(
      answer.uploadUrl,
      answer.uploadHeaders,
      all(),
      size,
      onProgress: onProgress,
    );
    return answer.objectId;
  }

  /// The opened photo or voice message [media] (one part), from memory, this
  /// device or the network.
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
      return Future.sync(() => _shown(media, hit));
    }
    // The block form: an arrow would return the removed future itself, and
    // whenComplete would wait on it forever.
    final loading = _inFlight[id] ??= _load(scope, media, messageId)
        .whenComplete(() {
          _inFlight.remove(id);
        });
    return loading.then((bytes) => _shown(media, bytes));
  }

  /// [bytes] as what [media] says they are: a photo only within the limits of
  /// [checkedChatPhoto]. Asked each time they are handed out, since what is in
  /// memory may have been opened for a message that called it something else.
  static Uint8List _shown(pb.MessageMedia media, Uint8List bytes) =>
      media.mimeType.startsWith('image/') ? checkedChatPhoto(bytes) : bytes;

  /// The opened image of [media] when it is in memory now.
  Uint8List? cached(pb.MessageMedia media) {
    final hit = _cache[media.objectId];
    try {
      return hit == null ? null : _shown(media, hit);
    } on ChatImageException {
      return null; // [open] says why
    }
  }

  /// What was [remember]ed under [id], while it is in memory.
  Uint8List? cachedBytes(String id) => _cache[id];

  Future<Uint8List> _load(
    ChatScope scope,
    pb.MessageMedia media,
    String messageId,
  ) async {
    final plain = await openPart(scope, media, 0, messageId: messageId);
    remember(media.objectId, plain);
    return plain;
  }

  /// Opens part [part] of [media], from this device or the network; what is
  /// loaded is kept for [messageId]. Not remembered in memory.
  Future<Uint8List> openPart(
    ChatScope scope,
    pb.MessageMedia media,
    int part, {
    String messageId = '',
  }) async {
    final id = media.objectId;
    Uint8List? kept;
    try {
      kept = await _store?.read(id, part: part);
    } on Object {
      kept = null; // the vault is closing: ask the server
    }
    if (kept != null) {
      try {
        return await _open(media, part, kept);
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
    final sealed = await _api.get(
      url,
      maxBytes: _sealedLength(media, part),
      from: sealedChatFileParts(media.sizeBytes.toInt()) == 1
          ? null
          : part * kSealedChatFilePart,
    );
    final plain = await _open(media, part, sealed);
    if (messageId.isNotEmpty) {
      // No room, no vault: it shows all the same.
      unawaited(
        Future(
          () async => _store?.keep(scope, messageId, id, sealed, part: part),
        ).then((_) {}, onError: (Object _) {}),
      );
    }
    return plain;
  }

  static int _sealedLength(pb.MessageMedia media, int part) => math.min(
    kSealedChatFilePart,
    media.sizeBytes.toInt() - part * kSealedChatFilePart,
  );

  Future<Uint8List> _open(
    pb.MessageMedia media,
    int part,
    Uint8List sealed,
  ) async {
    if (sealed.length != _sealedLength(media, part)) {
      throw const ChatImageException('This photo is damaged.');
    }
    try {
      return await _engine().open(
        Uint8List.fromList(media.mediaKey),
        chatFileAad(
          media.mimeType,
          part,
          sealedChatFileParts(media.sizeBytes.toInt()),
        ),
        sealed,
      );
    } on Object {
      throw const ChatImageException('This photo is damaged.');
    }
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
