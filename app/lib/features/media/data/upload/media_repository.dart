import 'dart:async';
import 'dart:typed_data';

import 'package:connectrpc/connect.dart' as connect;
import 'package:fixnum/fixnum.dart';
import 'package:http/http.dart' as http;

import '../../../../core/network/api_client.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/media/v1/media.pb.dart' as pb;
import '../../../posts/domain/composer_attachment_rules.dart' show kFeatureGif;
import '../../domain/media_feature_flag.dart';
import '../../domain/processed_image.dart';
import '../../domain/video_edit.dart';
import 'video_parts.dart';

/// Storage answered a signed-URL PUT with a 4xx: the URL is expired or
/// otherwise unusable, so retrying the same URL cannot work. The uploader
/// drops the URLs and re-signs them by replaying the same CreateUpload key.
class StorageRefusedException implements Exception {
  const StorageRefusedException(this.status);
  final int status;

  @override
  String toString() => 'StorageRefusedException($status)';
}

/// An item for FinalizeUpload.
class FinalizeRequestItem {
  const FinalizeRequestItem({required this.mediaId, required this.blurhash});
  final String mediaId;
  final String blurhash;
}

/// Talks to `MediaService` and PUTs post assets directly to signed GCS URLs.
/// The optional caption RPC sends only the selected audio.
///
/// - With the media flag off no RPC is sent ([FeatureDisabledException]); a
///   server FEATURE_DISABLED calls [onFeatureDisabled] so the caller can
///   refresh `GetMe.enabled_features`.
/// - The signed-URL PUT uses a bare [http.Client], never the API client, so
///   no Firebase ID token or App Check token reaches Cloud Storage.
class MediaRepository {
  MediaRepository({
    required ApiClient apiClient,
    required http.Client httpClient,
    required bool Function() isMediaEnabled,
    bool Function()? isGifEnabled,
    void Function()? onFeatureDisabled,
    void Function(Object error, StackTrace stack)? onUnexpectedError,
    Duration putTimeout = const Duration(minutes: 2),
    Duration videoPutTimeout = const Duration(minutes: 9),
  }) : _apiClient = apiClient,
       _http = httpClient,
       _isMediaEnabled = isMediaEnabled,
       _isGifEnabled = isGifEnabled ?? (() => true),
       _onFeatureDisabled = onFeatureDisabled,
       _onUnexpectedError = onUnexpectedError,
       _putTimeout = putTimeout,
       _videoPutTimeout = videoPutTimeout;

  final ApiClient _apiClient;
  final http.Client _http;
  final bool Function() _isMediaEnabled;

  /// `gif` in `GetMe.enabled_features` (a GIF upload needs it as well as
  /// `media`); the default keeps callers that never upload GIFs unchanged.
  final bool Function() _isGifEnabled;
  final void Function()? _onFeatureDisabled;
  final void Function(Object error, StackTrace stack)? _onUnexpectedError;
  final Duration _putTimeout;
  final Duration _videoPutTimeout;

  Future<T> _run<T>(Future<T> Function() call) async {
    if (!_isMediaEnabled()) {
      throw const FeatureDisabledException(
        'Photos are not available.',
        feature: kFeatureMedia,
      );
    }
    try {
      return await guardApiCall(call);
    } on FeatureDisabledException {
      _onFeatureDisabled?.call();
      rethrow;
    } on UnknownApiException catch (error, stack) {
      _onUnexpectedError?.call(error, stack);
      rethrow;
    }
  }

  Future<List<VideoCaption>> transcribeVideoAudio(
    Uint8List audio,
    String language,
  ) async {
    final response = await _run(
      () => _apiClient.media.transcribeVideoAudio(
        pb.TranscribeVideoAudioRequest(oggOpus: audio, languageCode: language),
      ),
    );
    return [
      for (final cue in response.cues)
        (
          start: Duration(milliseconds: cue.startMs),
          end: Duration(milliseconds: cue.endMs),
          text: cue.text,
        ),
    ];
  }

  /// Reserves media ids and signed PUT URLs for [images] ([parts], aligned
  /// with [images], names the videos uploaded in parts). Reuse the same
  /// [idempotencyKey] when retrying the same call (the server replays the
  /// stored result and never charges the quota twice).
  Future<List<pb.UploadTarget>> createUpload({
    required String idempotencyKey,
    required pb.MediaPurpose purpose,
    required List<ProcessedImage> images,
    List<VideoParts?>? parts,
    bool scheduled = false,
  }) async {
    // With `gif` off no GIF RPC is sent (the server would answer
    // FEATURE_DISABLED feature=gif, 0 reads).
    if (images.any((i) => i.isGif) && !_isGifEnabled()) {
      throw const FeatureDisabledException(
        'GIFs are not available.',
        feature: kFeatureGif,
      );
    }
    const header = 'X-Dz-Scheduled';
    var privateUpload = false;
    final response = await _run(
      () => _apiClient.media.createUpload(
        pb.CreateUploadRequest(
          idempotencyKey: idempotencyKey,
          purpose: purpose,
          items: [
            for (final (i, image) in images.indexed)
              pb.UploadItem(
                contentType: image.contentType,
                fullSizeBytes: Int64(image.fullBytes.length),
                thumbSizeBytes: Int64(image.thumbBytes.length),
                width: image.width,
                height: image.height,
                // A video in parts: one signed PUT per part instead of one
                // for the file, and no whole-file MD5 (GCS keeps none for the
                // object the server composes); its CRC32C is checked instead.
                fullMd5: parts?[i] == null ? image.fullMd5 : '',
                fullPartMd5s: parts?[i]?.md5s,
                fullCrc32c: parts?[i]?.crc32c,
                thumbMd5: image.thumbMd5,
                // Empty for photos (= the full image's type); `image/jpeg`
                // for a GIF. The signed thumbnail URL pins it.
                thumbContentType: image.thumbContentType,
                videoLabels: image.videoLabels,
                isAiGenerated: image.isAiGenerated,
              ),
          ],
        ),
        headers: scheduled ? (connect.Headers()..[header] = '1') : null,
        onHeader: scheduled
            ? (headers) {
                privateUpload = headers[header] == '1';
              }
            : null,
      ),
    );
    // Do not PUT any bytes when a legacy API or proxy missed the request.
    if (scheduled && !privateUpload) {
      throw const ValidationException(
        'Private photo scheduling is unavailable. Try again later.',
        field: 'media',
      );
    }
    if (response.targets.length != images.length ||
        [
          for (final (i, t) in response.targets.indexed)
            t.fullParts.length != (parts?[i]?.md5s.length ?? 0),
        ].any((bad) => bad)) {
      // Runs after [_run] returned, so report it here (once).
      const error = UnknownApiException('Unexpected upload response.');
      _onUnexpectedError?.call(error, StackTrace.current);
      throw error;
    }
    return response.targets;
  }

  /// PUTs [bytes] to [target] with exactly the headers the server signed.
  /// Network trouble is a [NetworkException]; a 412 means the object is already stored (create-only URL, the first PUT
  /// landed) and is success; another 4xx from storage (expired or
  /// altered upload) is a [StorageRefusedException]; a 5xx is an
  /// [UnknownApiException] (transient).
  ///
  /// With [onSent] the body is streamed in chunks and [onSent] gets the bytes
  /// handed to the connection so far (the last call is the whole length), so
  /// a large file can show its progress while it goes out.
  Future<void> putObject(
    pb.SignedUpload target,
    Uint8List bytes, {
    void Function(int sent)? onSent,
  }) async {
    final url = Uri.parse(target.url);
    final http.BaseRequest request = onSent == null
        ? (http.Request('PUT', url)..bodyBytes = bytes)
        : _StreamedPut(url, bytes, onSent);
    request.headers.addAll(target.headers);
    final int status;
    try {
      final timeout = request.headers['content-type'] == kVideoContentType
          ? _videoPutTimeout
          : _putTimeout;
      final response = await _http.send(request).timeout(timeout);
      await response.stream.drain<void>();
      status = response.statusCode;
    } on TimeoutException {
      throw const NetworkException('The upload timed out.');
    } on Exception {
      throw const NetworkException('The upload could not reach the server.');
    }
    // 412: the signed URL is create-only (x-goog-if-generation-match: 0), so a
    // retry after a PUT that landed but whose answer was lost finds the object
    // already stored. The server re-verifies the stored bytes at finalize.
    if (status == 412) return;
    if (status >= 400 && status < 500) {
      // 403 is the normal "URL expired" answer; anything else 4xx is odd.
      if (status != 403) {
        _onUnexpectedError?.call(
          StorageRefusedException(status),
          StackTrace.current,
        );
      }
      throw StorageRefusedException(status);
    }
    if (status < 200 || status >= 300) {
      final error = UnknownApiException('Upload refused ($status).');
      _onUnexpectedError?.call(error, StackTrace.current);
      throw error;
    }
  }

  /// Verifies and moderates the uploaded objects; one result per item.
  Future<List<pb.MediaResult>> finalizeUpload({
    required String idempotencyKey,
    required List<FinalizeRequestItem> items,
  }) async {
    final response = await _run(
      () => _apiClient.media.finalizeUpload(
        pb.FinalizeUploadRequest(
          idempotencyKey: idempotencyKey,
          items: [
            for (final item in items)
              pb.FinalizeItem(mediaId: item.mediaId, blurhash: item.blurhash),
          ],
        ),
      ),
    );
    return response.results;
  }
}

/// A PUT whose body is pulled in [_chunk] pieces as the connection takes
/// them, reporting each to [_onSent].
class _StreamedPut extends http.BaseRequest {
  _StreamedPut(Uri url, this._bytes, this._onSent) : super('PUT', url) {
    contentLength = _bytes.length;
  }

  static const _chunk = 64 * 1024;

  final Uint8List _bytes;
  final void Function(int sent) _onSent;

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(_chunks());
  }

  Stream<List<int>> _chunks() async* {
    for (var start = 0; start < _bytes.length; start += _chunk) {
      final end = start + _chunk < _bytes.length
          ? start + _chunk
          : _bytes.length;
      yield Uint8List.sublistView(_bytes, start, end);
      _onSent(end);
    }
  }
}
