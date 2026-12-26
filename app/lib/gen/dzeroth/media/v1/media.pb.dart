// This is a generated file - do not edit.
//
// Generated from dzeroth/media/v1/media.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as $0;

import '../../common/v1/common.pb.dart' as $1;
import 'media.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'media.pbenum.dart';

class TranscribeVideoAudioRequest extends $pb.GeneratedMessage {
  factory TranscribeVideoAudioRequest({
    $core.List<$core.int>? oggOpus,
    $core.String? languageCode,
  }) {
    final result = TranscribeVideoAudioRequest._();
    if (oggOpus != null) result.oggOpus = oggOpus;
    if (languageCode != null) result.languageCode = languageCode;
    return result;
  }

  TranscribeVideoAudioRequest._();

  factory TranscribeVideoAudioRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TranscribeVideoAudioRequest()..mergeFromBuffer(data, registry);
  factory TranscribeVideoAudioRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TranscribeVideoAudioRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TranscribeVideoAudioRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.media.v1'),
      createEmptyInstance: TranscribeVideoAudioRequest.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'oggOpus', $pb.PbFieldType.OY)
    ..aOS(2, _omitFieldNames ? '' : 'languageCode')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TranscribeVideoAudioRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TranscribeVideoAudioRequest copyWith(
          void Function(TranscribeVideoAudioRequest) updates) =>
      super.copyWith(
              (message) => updates(message as TranscribeVideoAudioRequest))
          as TranscribeVideoAudioRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use TranscribeVideoAudioRequest() / TranscribeVideoAudioRequest.new instead')
  static TranscribeVideoAudioRequest create() =>
      TranscribeVideoAudioRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      TranscribeVideoAudioRequest._();
  @$core.override
  TranscribeVideoAudioRequest createEmptyInstance() =>
      TranscribeVideoAudioRequest._();
  @$core.pragma('dart2js:noInline')
  static TranscribeVideoAudioRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TranscribeVideoAudioRequest>(
          TranscribeVideoAudioRequest.$_createMessage);
  static TranscribeVideoAudioRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get oggOpus => $_getN(0);
  @$pb.TagNumber(1)
  set oggOpus($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasOggOpus() => $_has(0);
  @$pb.TagNumber(1)
  void clearOggOpus() => $_clearField(1);

  /// BCP 47 recognition language, e.g. en-IN or hi-IN.
  @$pb.TagNumber(2)
  $core.String get languageCode => $_getSZ(1);
  @$pb.TagNumber(2)
  set languageCode($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLanguageCode() => $_has(1);
  @$pb.TagNumber(2)
  void clearLanguageCode() => $_clearField(2);
}

class VideoCaptionCue extends $pb.GeneratedMessage {
  factory VideoCaptionCue({
    $core.int? startMs,
    $core.int? endMs,
    $core.String? text,
  }) {
    final result = VideoCaptionCue._();
    if (startMs != null) result.startMs = startMs;
    if (endMs != null) result.endMs = endMs;
    if (text != null) result.text = text;
    return result;
  }

  VideoCaptionCue._();

  factory VideoCaptionCue.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VideoCaptionCue()..mergeFromBuffer(data, registry);
  factory VideoCaptionCue.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VideoCaptionCue()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'VideoCaptionCue',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.media.v1'),
      createEmptyInstance: VideoCaptionCue.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'startMs')
    ..aI(2, _omitFieldNames ? '' : 'endMs')
    ..aOS(3, _omitFieldNames ? '' : 'text')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VideoCaptionCue clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VideoCaptionCue copyWith(void Function(VideoCaptionCue) updates) =>
      super.copyWith((message) => updates(message as VideoCaptionCue))
          as VideoCaptionCue;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use VideoCaptionCue() / VideoCaptionCue.new instead')
  static VideoCaptionCue create() => VideoCaptionCue._();
  static $pb.GeneratedMessage $_createMessage() => VideoCaptionCue._();
  @$core.override
  VideoCaptionCue createEmptyInstance() => VideoCaptionCue._();
  @$core.pragma('dart2js:noInline')
  static VideoCaptionCue getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<VideoCaptionCue>(
          VideoCaptionCue.$_createMessage);
  static VideoCaptionCue? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get startMs => $_getIZ(0);
  @$pb.TagNumber(1)
  set startMs($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasStartMs() => $_has(0);
  @$pb.TagNumber(1)
  void clearStartMs() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get endMs => $_getIZ(1);
  @$pb.TagNumber(2)
  set endMs($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasEndMs() => $_has(1);
  @$pb.TagNumber(2)
  void clearEndMs() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get text => $_getSZ(2);
  @$pb.TagNumber(3)
  set text($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasText() => $_has(2);
  @$pb.TagNumber(3)
  void clearText() => $_clearField(3);
}

class TranscribeVideoAudioResponse extends $pb.GeneratedMessage {
  factory TranscribeVideoAudioResponse({
    $core.Iterable<VideoCaptionCue>? cues,
  }) {
    final result = TranscribeVideoAudioResponse._();
    if (cues != null) result.cues.addAll(cues);
    return result;
  }

  TranscribeVideoAudioResponse._();

  factory TranscribeVideoAudioResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TranscribeVideoAudioResponse()..mergeFromBuffer(data, registry);
  factory TranscribeVideoAudioResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TranscribeVideoAudioResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TranscribeVideoAudioResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.media.v1'),
      createEmptyInstance: TranscribeVideoAudioResponse.$_createMessage)
    ..pPM<VideoCaptionCue>(1, _omitFieldNames ? '' : 'cues',
        subBuilder: VideoCaptionCue.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TranscribeVideoAudioResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TranscribeVideoAudioResponse copyWith(
          void Function(TranscribeVideoAudioResponse) updates) =>
      super.copyWith(
              (message) => updates(message as TranscribeVideoAudioResponse))
          as TranscribeVideoAudioResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use TranscribeVideoAudioResponse() / TranscribeVideoAudioResponse.new instead')
  static TranscribeVideoAudioResponse create() =>
      TranscribeVideoAudioResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      TranscribeVideoAudioResponse._();
  @$core.override
  TranscribeVideoAudioResponse createEmptyInstance() =>
      TranscribeVideoAudioResponse._();
  @$core.pragma('dart2js:noInline')
  static TranscribeVideoAudioResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TranscribeVideoAudioResponse>(
          TranscribeVideoAudioResponse.$_createMessage);
  static TranscribeVideoAudioResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<VideoCaptionCue> get cues => $_getList(0);
}

class UploadItem extends $pb.GeneratedMessage {
  factory UploadItem({
    $core.String? contentType,
    $fixnum.Int64? fullSizeBytes,
    $fixnum.Int64? thumbSizeBytes,
    $core.int? width,
    $core.int? height,
    $core.String? fullMd5,
    $core.String? thumbMd5,
    $core.String? thumbContentType,
    $core.int? videoLabels,
    $core.Iterable<$core.String>? fullPartMd5s,
    $core.String? fullCrc32c,
    $core.bool? isAiGenerated,
  }) {
    final result = UploadItem._();
    if (contentType != null) result.contentType = contentType;
    if (fullSizeBytes != null) result.fullSizeBytes = fullSizeBytes;
    if (thumbSizeBytes != null) result.thumbSizeBytes = thumbSizeBytes;
    if (width != null) result.width = width;
    if (height != null) result.height = height;
    if (fullMd5 != null) result.fullMd5 = fullMd5;
    if (thumbMd5 != null) result.thumbMd5 = thumbMd5;
    if (thumbContentType != null) result.thumbContentType = thumbContentType;
    if (videoLabels != null) result.videoLabels = videoLabels;
    if (fullPartMd5s != null) result.fullPartMd5s.addAll(fullPartMd5s);
    if (fullCrc32c != null) result.fullCrc32c = fullCrc32c;
    if (isAiGenerated != null) result.isAiGenerated = isAiGenerated;
    return result;
  }

  UploadItem._();

  factory UploadItem.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UploadItem()..mergeFromBuffer(data, registry);
  factory UploadItem.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UploadItem()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UploadItem',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.media.v1'),
      createEmptyInstance: UploadItem.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'contentType')
    ..aInt64(2, _omitFieldNames ? '' : 'fullSizeBytes')
    ..aInt64(3, _omitFieldNames ? '' : 'thumbSizeBytes')
    ..aI(4, _omitFieldNames ? '' : 'width')
    ..aI(5, _omitFieldNames ? '' : 'height')
    ..aOS(6, _omitFieldNames ? '' : 'fullMd5')
    ..aOS(7, _omitFieldNames ? '' : 'thumbMd5')
    ..aOS(8, _omitFieldNames ? '' : 'thumbContentType')
    ..aI(9, _omitFieldNames ? '' : 'videoLabels',
        fieldType: $pb.PbFieldType.OU3)
    ..pPS(10, _omitFieldNames ? '' : 'fullPartMd5s')
    ..aOS(11, _omitFieldNames ? '' : 'fullCrc32c')
    ..aOB(12, _omitFieldNames ? '' : 'isAiGenerated')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UploadItem clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UploadItem copyWith(void Function(UploadItem) updates) =>
      super.copyWith((message) => updates(message as UploadItem)) as UploadItem;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UploadItem() / UploadItem.new instead')
  static UploadItem create() => UploadItem._();
  static $pb.GeneratedMessage $_createMessage() => UploadItem._();
  @$core.override
  UploadItem createEmptyInstance() => UploadItem._();
  @$core.pragma('dart2js:noInline')
  static UploadItem getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UploadItem>(UploadItem.$_createMessage);
  static UploadItem? _defaultInstance;

  /// image/webp or image/jpeg (client re-encodes everything else on device); or image/gif for MEDIA_PURPOSE_POST behind
  /// FEATURE_GIF, or video/mp4 for a post clip.
  @$pb.TagNumber(1)
  $core.String get contentType => $_getSZ(0);
  @$pb.TagNumber(1)
  set contentType($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasContentType() => $_has(0);
  @$pb.TagNumber(1)
  void clearContentType() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get fullSizeBytes => $_getI64(1);
  @$pb.TagNumber(2)
  set fullSizeBytes($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasFullSizeBytes() => $_has(1);
  @$pb.TagNumber(2)
  void clearFullSizeBytes() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get thumbSizeBytes => $_getI64(2);
  @$pb.TagNumber(3)
  set thumbSizeBytes($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasThumbSizeBytes() => $_has(2);
  @$pb.TagNumber(3)
  void clearThumbSizeBytes() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get width => $_getIZ(3);
  @$pb.TagNumber(4)
  set width($core.int value) => $_setSignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasWidth() => $_has(3);
  @$pb.TagNumber(4)
  void clearWidth() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.int get height => $_getIZ(4);
  @$pb.TagNumber(5)
  set height($core.int value) => $_setSignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasHeight() => $_has(4);
  @$pb.TagNumber(5)
  void clearHeight() => $_clearField(5);

  /// Base64 MD5 of each file; bound into the signed URL so GCS rejects altered bytes.
  @$pb.TagNumber(6)
  $core.String get fullMd5 => $_getSZ(5);
  @$pb.TagNumber(6)
  set fullMd5($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasFullMd5() => $_has(5);
  @$pb.TagNumber(6)
  void clearFullMd5() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get thumbMd5 => $_getSZ(6);
  @$pb.TagNumber(7)
  set thumbMd5($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasThumbMd5() => $_has(6);
  @$pb.TagNumber(7)
  void clearThumbMd5() => $_clearField(7);

  /// The thumbnail's content type. Empty => the same as content_type (the behaviour before W6, so an
  /// older client is unchanged). For content_type image/gif it is required and must be "image/jpeg" or "image/webp"
  /// (a still first frame); for image/jpeg and image/webp it must be empty or equal to content_type. Bound into the
  /// thumbnail's signed URL like content_type is for the full image.
  @$pb.TagNumber(8)
  $core.String get thumbContentType => $_getSZ(7);
  @$pb.TagNumber(8)
  set thumbContentType($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasThumbContentType() => $_has(7);
  @$pb.TagNumber(8)
  void clearThumbContentType() => $_clearField(8);

  /// Only for video/mp4. Uses the same flags as MediaRef.video_labels.
  @$pb.TagNumber(9)
  $core.int get videoLabels => $_getIZ(8);
  @$pb.TagNumber(9)
  set videoLabels($core.int value) => $_setUnsignedInt32(8, value);
  @$pb.TagNumber(9)
  $core.bool hasVideoLabels() => $_has(8);
  @$pb.TagNumber(9)
  void clearVideoLabels() => $_clearField(9);

  /// Only for video/mp4, optional: the base64 MD5 of each consecutive 8 MiB (8,388,608-byte) part of the full file, the
  /// last part holding the rest, so exactly ceil(full_size_bytes / 8 MiB) entries (at most 12). When set, full_md5 must be
  /// empty (GCS keeps no MD5 for a composed object), full_crc32c is required, and the response carries
  /// UploadTarget.full_parts instead of UploadTarget.full. Empty = one PUT of the whole file, as before.
  @$pb.TagNumber(10)
  $pb.PbList<$core.String> get fullPartMd5s => $_getList(9);

  /// Base64 of the big-endian CRC32C (Castagnoli) of the whole full file. Required with full_part_md5s, otherwise empty.
  @$pb.TagNumber(11)
  $core.String get fullCrc32c => $_getSZ(10);
  @$pb.TagNumber(11)
  set fullCrc32c($core.String value) => $_setString(10, value);
  @$pb.TagNumber(11)
  $core.bool hasFullCrc32c() => $_has(10);
  @$pb.TagNumber(11)
  void clearFullCrc32c() => $_clearField(11);

  /// Uploader-disclosed AI-generated media flag (FEATURE_CONTENT_DISCLOSURE). For videos, synced with bit 8 of video_labels.
  @$pb.TagNumber(12)
  $core.bool get isAiGenerated => $_getBF(11);
  @$pb.TagNumber(12)
  set isAiGenerated($core.bool value) => $_setBool(11, value);
  @$pb.TagNumber(12)
  $core.bool hasIsAiGenerated() => $_has(11);
  @$pb.TagNumber(12)
  void clearIsAiGenerated() => $_clearField(12);
}

class SignedUpload extends $pb.GeneratedMessage {
  factory SignedUpload({
    $core.String? url,
    $core.String? method,
    $core.Iterable<$core.MapEntry<$core.String, $core.String>>? headers,
    $0.Timestamp? expiresAt,
  }) {
    final result = SignedUpload._();
    if (url != null) result.url = url;
    if (method != null) result.method = method;
    if (headers != null) result.headers.addEntries(headers);
    if (expiresAt != null) result.expiresAt = expiresAt;
    return result;
  }

  SignedUpload._();

  factory SignedUpload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SignedUpload()..mergeFromBuffer(data, registry);
  factory SignedUpload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SignedUpload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SignedUpload',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.media.v1'),
      createEmptyInstance: SignedUpload.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'url')
    ..aOS(2, _omitFieldNames ? '' : 'method')
    ..m<$core.String, $core.String>(3, _omitFieldNames ? '' : 'headers',
        entryClassName: 'SignedUpload.HeadersEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OS,
        packageName: const $pb.PackageName('dzeroth.media.v1'))
    ..aOM<$0.Timestamp>(4, _omitFieldNames ? '' : 'expiresAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SignedUpload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SignedUpload copyWith(void Function(SignedUpload) updates) =>
      super.copyWith((message) => updates(message as SignedUpload))
          as SignedUpload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SignedUpload() / SignedUpload.new instead')
  static SignedUpload create() => SignedUpload._();
  static $pb.GeneratedMessage $_createMessage() => SignedUpload._();
  @$core.override
  SignedUpload createEmptyInstance() => SignedUpload._();
  @$core.pragma('dart2js:noInline')
  static SignedUpload getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SignedUpload>(
          SignedUpload.$_createMessage);
  static SignedUpload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get url => $_getSZ(0);
  @$pb.TagNumber(1)
  set url($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUrl() => $_has(0);
  @$pb.TagNumber(1)
  void clearUrl() => $_clearField(1);

  /// Always "PUT".
  @$pb.TagNumber(2)
  $core.String get method => $_getSZ(1);
  @$pb.TagNumber(2)
  set method($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMethod() => $_has(1);
  @$pb.TagNumber(2)
  void clearMethod() => $_clearField(2);

  /// Headers the client MUST send exactly (Content-Type, Content-MD5, x-goog-content-length-range).
  @$pb.TagNumber(3)
  $pb.PbMap<$core.String, $core.String> get headers => $_getMap(2);

  @$pb.TagNumber(4)
  $0.Timestamp get expiresAt => $_getN(3);
  @$pb.TagNumber(4)
  set expiresAt($0.Timestamp value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasExpiresAt() => $_has(3);
  @$pb.TagNumber(4)
  void clearExpiresAt() => $_clearField(4);
  @$pb.TagNumber(4)
  $0.Timestamp ensureExpiresAt() => $_ensure(3);
}

class UploadTarget extends $pb.GeneratedMessage {
  factory UploadTarget({
    $core.String? mediaId,
    SignedUpload? full,
    SignedUpload? thumb,
    $core.Iterable<SignedUpload>? fullParts,
  }) {
    final result = UploadTarget._();
    if (mediaId != null) result.mediaId = mediaId;
    if (full != null) result.full = full;
    if (thumb != null) result.thumb = thumb;
    if (fullParts != null) result.fullParts.addAll(fullParts);
    return result;
  }

  UploadTarget._();

  factory UploadTarget.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UploadTarget()..mergeFromBuffer(data, registry);
  factory UploadTarget.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UploadTarget()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UploadTarget',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.media.v1'),
      createEmptyInstance: UploadTarget.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'mediaId')
    ..aOM<SignedUpload>(2, _omitFieldNames ? '' : 'full',
        subBuilder: SignedUpload.$_createMessage)
    ..aOM<SignedUpload>(3, _omitFieldNames ? '' : 'thumb',
        subBuilder: SignedUpload.$_createMessage)
    ..pPM<SignedUpload>(4, _omitFieldNames ? '' : 'fullParts',
        subBuilder: SignedUpload.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UploadTarget clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UploadTarget copyWith(void Function(UploadTarget) updates) =>
      super.copyWith((message) => updates(message as UploadTarget))
          as UploadTarget;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UploadTarget() / UploadTarget.new instead')
  static UploadTarget create() => UploadTarget._();
  static $pb.GeneratedMessage $_createMessage() => UploadTarget._();
  @$core.override
  UploadTarget createEmptyInstance() => UploadTarget._();
  @$core.pragma('dart2js:noInline')
  static UploadTarget getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<UploadTarget>(
          UploadTarget.$_createMessage);
  static UploadTarget? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get mediaId => $_getSZ(0);
  @$pb.TagNumber(1)
  set mediaId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMediaId() => $_has(0);
  @$pb.TagNumber(1)
  void clearMediaId() => $_clearField(1);

  @$pb.TagNumber(2)
  SignedUpload get full => $_getN(1);
  @$pb.TagNumber(2)
  set full(SignedUpload value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasFull() => $_has(1);
  @$pb.TagNumber(2)
  void clearFull() => $_clearField(2);
  @$pb.TagNumber(2)
  SignedUpload ensureFull() => $_ensure(1);

  @$pb.TagNumber(3)
  SignedUpload get thumb => $_getN(2);
  @$pb.TagNumber(3)
  set thumb(SignedUpload value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasThumb() => $_has(2);
  @$pb.TagNumber(3)
  void clearThumb() => $_clearField(3);
  @$pb.TagNumber(3)
  SignedUpload ensureThumb() => $_ensure(2);

  /// Set instead of full when the item declared full_part_md5s: one URL per part, in part order. PUT part i as bytes
  /// [i * 8 MiB, min((i + 1) * 8 MiB, full_size_bytes)). A 412 answer means that part is already stored.
  @$pb.TagNumber(4)
  $pb.PbList<SignedUpload> get fullParts => $_getList(3);
}

class CreateUploadRequest extends $pb.GeneratedMessage {
  factory CreateUploadRequest({
    $core.String? idempotencyKey,
    MediaPurpose? purpose,
    $core.Iterable<UploadItem>? items,
  }) {
    final result = CreateUploadRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (purpose != null) result.purpose = purpose;
    if (items != null) result.items.addAll(items);
    return result;
  }

  CreateUploadRequest._();

  factory CreateUploadRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateUploadRequest()..mergeFromBuffer(data, registry);
  factory CreateUploadRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateUploadRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateUploadRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.media.v1'),
      createEmptyInstance: CreateUploadRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aE<MediaPurpose>(2, _omitFieldNames ? '' : 'purpose',
        enumValues: MediaPurpose.values)
    ..pPM<UploadItem>(3, _omitFieldNames ? '' : 'items',
        subBuilder: UploadItem.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateUploadRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateUploadRequest copyWith(void Function(CreateUploadRequest) updates) =>
      super.copyWith((message) => updates(message as CreateUploadRequest))
          as CreateUploadRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use CreateUploadRequest() / CreateUploadRequest.new instead')
  static CreateUploadRequest create() => CreateUploadRequest._();
  static $pb.GeneratedMessage $_createMessage() => CreateUploadRequest._();
  @$core.override
  CreateUploadRequest createEmptyInstance() => CreateUploadRequest._();
  @$core.pragma('dart2js:noInline')
  static CreateUploadRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateUploadRequest>(
          CreateUploadRequest.$_createMessage);
  static CreateUploadRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  MediaPurpose get purpose => $_getN(1);
  @$pb.TagNumber(2)
  set purpose(MediaPurpose value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasPurpose() => $_has(1);
  @$pb.TagNumber(2)
  void clearPurpose() => $_clearField(2);

  /// 1-4 items (exactly 1 for the avatar purposes).
  @$pb.TagNumber(3)
  $pb.PbList<UploadItem> get items => $_getList(2);
}

class CreateUploadResponse extends $pb.GeneratedMessage {
  factory CreateUploadResponse({
    $core.Iterable<UploadTarget>? targets,
  }) {
    final result = CreateUploadResponse._();
    if (targets != null) result.targets.addAll(targets);
    return result;
  }

  CreateUploadResponse._();

  factory CreateUploadResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateUploadResponse()..mergeFromBuffer(data, registry);
  factory CreateUploadResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateUploadResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateUploadResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.media.v1'),
      createEmptyInstance: CreateUploadResponse.$_createMessage)
    ..pPM<UploadTarget>(1, _omitFieldNames ? '' : 'targets',
        subBuilder: UploadTarget.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateUploadResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateUploadResponse copyWith(void Function(CreateUploadResponse) updates) =>
      super.copyWith((message) => updates(message as CreateUploadResponse))
          as CreateUploadResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CreateUploadResponse() / CreateUploadResponse.new instead')
  static CreateUploadResponse create() => CreateUploadResponse._();
  static $pb.GeneratedMessage $_createMessage() => CreateUploadResponse._();
  @$core.override
  CreateUploadResponse createEmptyInstance() => CreateUploadResponse._();
  @$core.pragma('dart2js:noInline')
  static CreateUploadResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateUploadResponse>(
          CreateUploadResponse.$_createMessage);
  static CreateUploadResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<UploadTarget> get targets => $_getList(0);
}

class FinalizeItem extends $pb.GeneratedMessage {
  factory FinalizeItem({
    $core.String? mediaId,
    $core.String? blurhash,
  }) {
    final result = FinalizeItem._();
    if (mediaId != null) result.mediaId = mediaId;
    if (blurhash != null) result.blurhash = blurhash;
    return result;
  }

  FinalizeItem._();

  factory FinalizeItem.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      FinalizeItem()..mergeFromBuffer(data, registry);
  factory FinalizeItem.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      FinalizeItem()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'FinalizeItem',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.media.v1'),
      createEmptyInstance: FinalizeItem.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'mediaId')
    ..aOS(2, _omitFieldNames ? '' : 'blurhash')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  FinalizeItem clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  FinalizeItem copyWith(void Function(FinalizeItem) updates) =>
      super.copyWith((message) => updates(message as FinalizeItem))
          as FinalizeItem;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use FinalizeItem() / FinalizeItem.new instead')
  static FinalizeItem create() => FinalizeItem._();
  static $pb.GeneratedMessage $_createMessage() => FinalizeItem._();
  @$core.override
  FinalizeItem createEmptyInstance() => FinalizeItem._();
  @$core.pragma('dart2js:noInline')
  static FinalizeItem getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<FinalizeItem>(
          FinalizeItem.$_createMessage);
  static FinalizeItem? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get mediaId => $_getSZ(0);
  @$pb.TagNumber(1)
  set mediaId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMediaId() => $_has(0);
  @$pb.TagNumber(1)
  void clearMediaId() => $_clearField(1);

  /// BlurHash computed on device; <= 64 chars, base83 charset.
  @$pb.TagNumber(2)
  $core.String get blurhash => $_getSZ(1);
  @$pb.TagNumber(2)
  set blurhash($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasBlurhash() => $_has(1);
  @$pb.TagNumber(2)
  void clearBlurhash() => $_clearField(2);
}

class FinalizeUploadRequest extends $pb.GeneratedMessage {
  factory FinalizeUploadRequest({
    $core.String? idempotencyKey,
    $core.Iterable<FinalizeItem>? items,
  }) {
    final result = FinalizeUploadRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (items != null) result.items.addAll(items);
    return result;
  }

  FinalizeUploadRequest._();

  factory FinalizeUploadRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      FinalizeUploadRequest()..mergeFromBuffer(data, registry);
  factory FinalizeUploadRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      FinalizeUploadRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'FinalizeUploadRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.media.v1'),
      createEmptyInstance: FinalizeUploadRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..pPM<FinalizeItem>(2, _omitFieldNames ? '' : 'items',
        subBuilder: FinalizeItem.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  FinalizeUploadRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  FinalizeUploadRequest copyWith(
          void Function(FinalizeUploadRequest) updates) =>
      super.copyWith((message) => updates(message as FinalizeUploadRequest))
          as FinalizeUploadRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use FinalizeUploadRequest() / FinalizeUploadRequest.new instead')
  static FinalizeUploadRequest create() => FinalizeUploadRequest._();
  static $pb.GeneratedMessage $_createMessage() => FinalizeUploadRequest._();
  @$core.override
  FinalizeUploadRequest createEmptyInstance() => FinalizeUploadRequest._();
  @$core.pragma('dart2js:noInline')
  static FinalizeUploadRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<FinalizeUploadRequest>(
          FinalizeUploadRequest.$_createMessage);
  static FinalizeUploadRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  /// 1-4 items from the same CreateUpload.
  @$pb.TagNumber(2)
  $pb.PbList<FinalizeItem> get items => $_getList(1);
}

class MediaResult extends $pb.GeneratedMessage {
  factory MediaResult({
    $core.String? mediaId,
    MediaStatus? status,
    $1.MediaRef? media,
    $core.String? rejectionReason,
  }) {
    final result = MediaResult._();
    if (mediaId != null) result.mediaId = mediaId;
    if (status != null) result.status = status;
    if (media != null) result.media = media;
    if (rejectionReason != null) result.rejectionReason = rejectionReason;
    return result;
  }

  MediaResult._();

  factory MediaResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MediaResult()..mergeFromBuffer(data, registry);
  factory MediaResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MediaResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MediaResult',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.media.v1'),
      createEmptyInstance: MediaResult.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'mediaId')
    ..aE<MediaStatus>(2, _omitFieldNames ? '' : 'status',
        enumValues: MediaStatus.values)
    ..aOM<$1.MediaRef>(3, _omitFieldNames ? '' : 'media',
        subBuilder: $1.MediaRef.$_createMessage)
    ..aOS(4, _omitFieldNames ? '' : 'rejectionReason')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MediaResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MediaResult copyWith(void Function(MediaResult) updates) =>
      super.copyWith((message) => updates(message as MediaResult))
          as MediaResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MediaResult() / MediaResult.new instead')
  static MediaResult create() => MediaResult._();
  static $pb.GeneratedMessage $_createMessage() => MediaResult._();
  @$core.override
  MediaResult createEmptyInstance() => MediaResult._();
  @$core.pragma('dart2js:noInline')
  static MediaResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MediaResult>(
          MediaResult.$_createMessage);
  static MediaResult? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get mediaId => $_getSZ(0);
  @$pb.TagNumber(1)
  set mediaId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMediaId() => $_has(0);
  @$pb.TagNumber(1)
  void clearMediaId() => $_clearField(1);

  @$pb.TagNumber(2)
  MediaStatus get status => $_getN(1);
  @$pb.TagNumber(2)
  set status(MediaStatus value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasStatus() => $_has(1);
  @$pb.TagNumber(2)
  void clearStatus() => $_clearField(2);

  /// Set when READY or READY_UNSCREENED.
  @$pb.TagNumber(3)
  $1.MediaRef get media => $_getN(2);
  @$pb.TagNumber(3)
  set media($1.MediaRef value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasMedia() => $_has(2);
  @$pb.TagNumber(3)
  void clearMedia() => $_clearField(3);
  @$pb.TagNumber(3)
  $1.MediaRef ensureMedia() => $_ensure(2);

  /// Set when REJECTED; safe to show.
  @$pb.TagNumber(4)
  $core.String get rejectionReason => $_getSZ(3);
  @$pb.TagNumber(4)
  set rejectionReason($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRejectionReason() => $_has(3);
  @$pb.TagNumber(4)
  void clearRejectionReason() => $_clearField(4);
}

class FinalizeUploadResponse extends $pb.GeneratedMessage {
  factory FinalizeUploadResponse({
    $core.Iterable<MediaResult>? results,
  }) {
    final result = FinalizeUploadResponse._();
    if (results != null) result.results.addAll(results);
    return result;
  }

  FinalizeUploadResponse._();

  factory FinalizeUploadResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      FinalizeUploadResponse()..mergeFromBuffer(data, registry);
  factory FinalizeUploadResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      FinalizeUploadResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'FinalizeUploadResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.media.v1'),
      createEmptyInstance: FinalizeUploadResponse.$_createMessage)
    ..pPM<MediaResult>(1, _omitFieldNames ? '' : 'results',
        subBuilder: MediaResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  FinalizeUploadResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  FinalizeUploadResponse copyWith(
          void Function(FinalizeUploadResponse) updates) =>
      super.copyWith((message) => updates(message as FinalizeUploadResponse))
          as FinalizeUploadResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use FinalizeUploadResponse() / FinalizeUploadResponse.new instead')
  static FinalizeUploadResponse create() => FinalizeUploadResponse._();
  static $pb.GeneratedMessage $_createMessage() => FinalizeUploadResponse._();
  @$core.override
  FinalizeUploadResponse createEmptyInstance() => FinalizeUploadResponse._();
  @$core.pragma('dart2js:noInline')
  static FinalizeUploadResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<FinalizeUploadResponse>(
          FinalizeUploadResponse.$_createMessage);
  static FinalizeUploadResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<MediaResult> get results => $_getList(0);
}

class MediaServiceApi {
  final $pb.RpcClient _client;

  MediaServiceApi(this._client);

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
  $async.Future<CreateUploadResponse> createUpload(
          $pb.ClientContext? ctx, CreateUploadRequest request) =>
      _client.invoke<CreateUploadResponse>(
          ctx, 'MediaService', 'CreateUpload', request, CreateUploadResponse());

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
  $async.Future<FinalizeUploadResponse> finalizeUpload(
          $pb.ClientContext? ctx, FinalizeUploadRequest request) =>
      _client.invoke<FinalizeUploadResponse>(ctx, 'MediaService',
          'FinalizeUpload', request, FinalizeUploadResponse());

  /// Transcribe an explicitly selected clip segment. Only its audio is sent.
  /// A segment is mono Ogg Opus, up to 55 seconds.
  /// The returned times are relative to the start of that audio segment.
  $async.Future<TranscribeVideoAudioResponse> transcribeVideoAudio(
          $pb.ClientContext? ctx, TranscribeVideoAudioRequest request) =>
      _client.invoke<TranscribeVideoAudioResponse>(ctx, 'MediaService',
          'TranscribeVideoAudio', request, TranscribeVideoAudioResponse());
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
