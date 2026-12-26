//
//  Generated code. Do not modify.
//  source: dzeroth/media/v1/media.proto
//

import "package:connectrpc/connect.dart" as connect;
import "media.pb.dart" as dzerothmediav1media;
import "media.connect.spec.dart" as specs;

extension type MediaServiceClient (connect.Transport _transport) {
  /// Reserve 1-4 media ids and get signed PUT URLs (full + thumb each), 10-minute TTL, bound to the exact object
  /// path, Content-Type, Content-MD5 and x-goog-content-length-range (image <= 2 MiB, MP4 <= 96 MiB, thumb <= 256 KiB).
  /// A purpose other than POST, AVATAR, COMMUNITY_AVATAR or GROUP_AVATAR (UNSPECIFIED, or the removed value 3) => INVALID_ARGUMENT + VALIDATION,
  /// metadata["field"] = "purpose".
  /// No daily upload quota: only the per-minute bucket limits how often a user can call it. Rejected with
  /// DEGRADED_MODE when DEGRADED_MODE != off.
  /// Batch: Create idempotency doc + media docs (PENDING, expireAt = now + 2 d).
  /// GCS: 0 ops here (signing uses IAM signBlob, no GCS call). Client PUTs = 2 Class A per image.
  /// GIF (FEATURE_GIF, wire name "gif"): content_type "image/gif" while gif is not enabled for the caller
  /// => FAILED_PRECONDITION + FEATURE_DISABLED, metadata["feature"] = "gif", before any lookup. POST purpose only (AVATAR =>
  /// VALIDATION field "content_type"); exactly one item in a request that carries a GIF (else VALIDATION field
  /// "items"); full <= 2 MiB (the same signed range); declared width and height <= 1,280; thumb_content_type must be
  /// "image/jpeg" or "image/webp" (else VALIDATION field "thumb_content_type").
  /// A post video is uploaded alone: H.264 MP4, optional AAC, up to 5 minutes and 1920 pixels per side.
  /// A video may instead be uploaded in 8 MiB parts (UploadItem.full_part_md5s): one signed create-only PUT per part
  /// (x-goog-content-length-range <= 8 MiB, Content-MD5 of that part), so a dropped connection costs one part, not the
  /// file. Replaying the same idempotency_key re-signs every URL; a part already stored answers 412.
  Future<dzerothmediav1media.CreateUploadResponse> createUpload(
    dzerothmediav1media.CreateUploadRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.MediaService.createUpload,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Verify and moderate uploaded objects, then publish. Per item: GCS object attrs + 512-byte ranged read
  /// (magic bytes) -> SafeSearch on every image, always (the full image, plus the thumbnail when VISION_SCREEN_THUMB
  /// is on, the default) -> copy full+thumb to the public bucket -> READY; or REJECTED (objects deleted). Nothing is
  /// published unscreened: when screening cannot be done (Vision quota or outage, timeout) the call answers the
  /// retryable UNAVAILABLE and the image stays PENDING, and it is REJECTED once its attempts are used up. AVATAR,
  /// COMMUNITY_AVATAR and GROUP_AVATAR use the stricter Racy rule.
  /// Naturally idempotent: items already READY, READY_UNSCREENED or REJECTED are returned as-is.
  /// GCS per image: 2 Class A (copies) + 4 Class B (attrs and a ranged read of the full image and of the
  /// thumbnail) + 1-2 Vision fetches; deletes are free.
  /// The month's Vision usage counter is only a cost meter; it never limits screening. Per item the call writes one screening claim and one resolve, or a claim and a
  /// release after a failed attempt. One call per image screens at a time: a concurrent call answers MEDIA_NOT_READY (retry) or the winner's result, with no Vision spend.
  /// GIF: Cloud Vision screens only the first frame of an animated GIF, so after the checks above the
  /// server reads the whole uploaded GIF (<= 2 MiB, +1 Class B), refuses it before decoding when it has more than 300
  /// frames, a logical screen above 1,280 on either side or more than 50,000,000 frame pixels in total, samples 4
  /// frames over its display time into one contact sheet and screens the sheet (by bytes) and the thumbnail (by URI):
  /// 2 Vision units, as for a photo. The worse verdict wins. Refused or blocked => REJECTED ("This GIF is too large or
  /// too long" for the limits), objects deleted. One GIF screens at a time per instance: a call that cannot start within 5 s answers
  /// MEDIA_NOT_READY (retry), with no Vision spend. The thumbnail is checked against thumb_content_type and published
  /// with it; the full GIF is published unchanged.
  /// Screening failures (behaviour arrives later): the screening UNAVAILABLE ("image checks
  /// are temporarily unavailable") carries metadata["unavailable"] = "image_checks" and retry_after (5 s); retry the same FinalizeUpload with the same media id, no
  /// re-upload. RESOURCE_EXHAUSTED + RATE_LIMITED with metadata["limit"] = "media_vision_units_daily" is the per-user daily
  /// Vision-units cap (refused before any claim, nothing written, retry_after to IST midnight; do not retry sooner). A
  /// media item is REJECTED with reason "attempts" after 3 attempts that produced a valid assessment, or 8 claims in total;
  /// its objects are deleted. A busy GIF slot consumes no attempt.
  /// For videos the server screens a sheet of 4-15 sampled frames and the still thumbnail before publication.
  /// A video uploaded in parts is first assembled: every part's attrs (1 Class B each) must show its exact size and
  /// declared MD5, then one compose (1 Class A) pinned to those generations builds the full object, whose CRC32C must
  /// equal full_crc32c; the parts are then deleted. A part not stored yet answers MEDIA_NOT_READY ("the upload is not
  /// complete yet"); a part of the wrong size or MD5, or a CRC32C mismatch, is REJECTED ("invalid").
  Future<dzerothmediav1media.FinalizeUploadResponse> finalizeUpload(
    dzerothmediav1media.FinalizeUploadRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.MediaService.finalizeUpload,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Transcribe an explicitly selected clip segment. Only its audio is sent.
  /// A segment is mono Ogg Opus, up to 55 seconds.
  /// The returned times are relative to the start of that audio segment.
  Future<dzerothmediav1media.TranscribeVideoAudioResponse> transcribeVideoAudio(
    dzerothmediav1media.TranscribeVideoAudioRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.MediaService.transcribeVideoAudio,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }
}
