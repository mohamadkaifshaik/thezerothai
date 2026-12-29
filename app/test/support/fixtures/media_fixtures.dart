import 'dart:async';
import 'dart:convert';

import 'package:dzeroth/features/media/data/image/gif_source.dart';
import 'package:dzeroth/features/media/data/image/image_picker_service.dart';
import 'package:dzeroth/features/media/data/upload/media_repository.dart';
import 'package:dzeroth/features/media/domain/image_processor.dart';
import 'package:dzeroth/features/media/domain/image_size_plan.dart';
import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:dzeroth/features/media/domain/processing_cancellation.dart';
import 'package:dzeroth/features/media/presentation/widgets/attachment_grid.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/media/v1/media.pb.dart' as pb;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../helpers/composer_tools.dart';

/// A real 1x1 PNG so previews decode in widget tests.
final Uint8List _tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

/// A tiny valid-looking upload set (the bytes are never decoded in tests
/// that use [FakeImageProcessor]).
ProcessedImage fakeProcessed([
  String tag = 'a',
  int width = 800,
  int height = 600,
]) => ProcessedImage(
  fullBytes: Uint8List.fromList(List.filled(40, tag.codeUnitAt(0))),
  thumbBytes: _tinyPng,
  width: width,
  height: height,
  fullMd5: 'full-$tag',
  thumbMd5: 'thumb-$tag',
  blurhash: 'LEHV6nWB2yk8pyo0adR*.7kCMdnj',
);

pb.UploadTarget uploadTarget(String mediaId, {DateTime? expiresAt}) {
  final expires = expiresAt == null
      ? null
      : Timestamp.fromDateTime(expiresAt.toUtc());
  pb.SignedUpload signed(String path) => pb.SignedUpload(
    url: 'https://storage.example/upload/$mediaId$path',
    method: 'PUT',
    headers: {
      'Content-Type': 'image/jpeg',
      'Content-MD5': 'md5-$mediaId$path',
      'x-goog-content-length-range': '0,2097152',
      'x-goog-if-generation-match': '0',
    }.entries,
    expiresAt: expires,
  );
  return pb.UploadTarget(
    mediaId: mediaId,
    full: signed(''),
    thumb: signed('_t'),
  );
}

pb.MediaResult readyResult(String mediaId) => pb.MediaResult(
  mediaId: mediaId,
  status: pb.MediaStatus.MEDIA_STATUS_READY,
  media: common.MediaRef(
    url: 'https://cdn.example/m/$mediaId.jpg',
    thumbUrl: 'https://cdn.example/m/${mediaId}_t.jpg',
  ),
);

pb.MediaResult rejectedResult(String mediaId, [String reason = '']) =>
    pb.MediaResult(
      mediaId: mediaId,
      status: pb.MediaStatus.MEDIA_STATUS_REJECTED,
      rejectionReason: reason,
    );

/// Picker that returns scripted bytes without a platform channel.
class FakeImagePicker implements ImagePickerService {
  List<Uint8List> next = [];
  Uint8List? nextAvatar;
  int calls = 0;
  int? lastLimit;

  /// When set, the next pick throws it (permission denied, picker crash).
  Object? failWith;

  @override
  Future<List<Uint8List>> pickImages({required int limit}) async {
    calls++;
    final failure = failWith;
    if (failure != null) {
      failWith = null;
      throw failure;
    }
    lastLimit = limit;
    final out = next.take(limit).toList();
    next = [];
    return out;
  }

  @override
  Future<Uint8List?> pickAvatar() async {
    calls++;
    final failure = failWith;
    if (failure != null) {
      failWith = null;
      throw failure;
    }
    return nextAvatar;
  }
}

/// Processor that "processes" instantly. Bytes starting with `bad` fail the
/// way a non-image would; the byte after the prefix becomes the md5 tag.
///
/// With [gated] each call waits for [release] (in call order), so a test can
/// remove a photo or close the cubit mid-processing; [cancellations] records
/// what each call was handed and a cancelled call throws
/// [ImageProcessingCancelled] right away, like the real processors.
class FakeImageProcessor implements ImageProcessor {
  FakeImageProcessor({this.gated = false, this.sizes = const {}});

  /// Pixel size by the first byte's tag (default 800 x 600).
  final Map<String, ({int width, int height})> sizes;

  final bool gated;
  final List<ImagePurpose> purposes = [];
  final List<ImageQuality?> qualities = [];
  final List<PhotoEdit?> edits = [];
  final List<Uint8List> inputs = [];
  final List<ProcessingCancellation?> cancellations = [];
  final List<Completer<void>> _gates = [];

  /// Lets the oldest waiting call finish.
  void release() => _gates.removeAt(0).complete();

  /// Calls still waiting for [release].
  int get waiting => _gates.length;

  @override
  Future<ProcessedImage> process(
    Uint8List bytes,
    ImagePurpose purpose, {
    ProcessingCancellation? cancellation,
    ImageQuality? quality,
    PhotoEdit? edit,
  }) async {
    edits.add(edit);
    qualities.add(quality);
    purposes.add(purpose);
    inputs.add(bytes);
    cancellations.add(cancellation);
    if (gated) {
      final gate = Completer<void>();
      _gates.add(gate);
      final work = gate.future;
      try {
        await (cancellation == null ? work : cancellation.guard(work));
      } finally {
        _gates.remove(gate); // a cancelled call no longer waits
      }
    }
    if (bytes.isNotEmpty && bytes.first == 0) {
      throw const UnsupportedImageException();
    }
    final tag = String.fromCharCode(bytes.first);
    final size = sizes[tag];
    return fakeProcessed(tag, size?.width ?? 800, size?.height ?? 600);
  }
}

/// Answers the gallery channel the tile asks ([canSavePhotoToGallery]) each
/// time it opens the photo editor: an unanswered platform call never
/// completes in a widget test, so the editor would never open. [available]
/// is whether Save to gallery is offered. Given [hold], each answer waits
/// for it, as a device's slower answer would.
void stubPhotoGallery({bool available = false, Future<void>? hold}) {
  const channel = MethodChannel('dzeroth/photo_gallery');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    if (hold != null) await hold;
    return call.method == 'available' ? available : null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
}

/// Closes the photo editor that a single photo picked into an empty
/// composer opens by itself (as on X), with Next. Needs [stubPhotoGallery].
Future<void> closeAutoOpenedEditor(WidgetTester tester) async {
  expect(find.text('Edit image'), findsOneWidget);
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();
  expect(find.text('Edit image'), findsNothing);
}

/// Picks [tags] through a composer's photo tool. A single photo picked
/// into an empty composer opens the editor, closed here with Next; any other
/// pick must not open it. Needs [stubPhotoGallery].
Future<void> pickPhotos(
  WidgetTester tester,
  FakeImagePicker picker,
  List<String> tags,
) async {
  final wasEmpty = find.byType(AttachmentTile).evaluate().isEmpty;
  picker.next = [for (final t in tags) imageBytes(t)];
  await addMedia(tester, 'Photos');
  if (wasEmpty && tags.length == 1) {
    await closeAutoOpenedEditor(tester);
  } else {
    expect(find.text('Edit image'), findsNothing);
  }
}

Uint8List imageBytes(String tag) => Uint8List.fromList([tag.codeUnitAt(0)]);
final Uint8List badBytes = Uint8List.fromList([0]);

class MockMediaRepository extends Mock implements MediaRepository {}

/// Registers the fallback values mocktail needs for [MockMediaRepository].
void registerMediaFallbacks() {
  registerFallbackValue(pb.MediaPurpose.MEDIA_PURPOSE_POST);
  registerFallbackValue(<ProcessedImage>[]);
  registerFallbackValue(<FinalizeRequestItem>[]);
  registerFallbackValue(pb.SignedUpload());
  registerFallbackValue(Uint8List(0));
}

/// Scripts [repo] so every image uploads and publishes: media ids are
/// `m<n>` in reservation order; [onPut] observes each PUT (to fail one).
void stubHappyUpload(
  MockMediaRepository repo, {
  Future<void> Function(pb.SignedUpload target)? onPut,
  pb.MediaResult Function(String mediaId)? result,
}) {
  var next = 0;
  when(
    () => repo.createUpload(
      idempotencyKey: any(named: 'idempotencyKey'),
      purpose: any(named: 'purpose'),
      scheduled: any(named: 'scheduled'),
      images: any(named: 'images'),
    ),
  ).thenAnswer((invocation) async {
    final images = invocation.namedArguments[#images] as List<ProcessedImage>;
    return [
      for (final _ in images)
        uploadTarget(
          'm${++next}',
          expiresAt: DateTime.now().add(const Duration(minutes: 10)),
        ),
    ];
  });
  when(() => repo.putObject(any(), any())).thenAnswer((invocation) async {
    await onPut?.call(invocation.positionalArguments.first as pb.SignedUpload);
  });
  when(
    () => repo.finalizeUpload(
      idempotencyKey: any(named: 'idempotencyKey'),
      items: any(named: 'items'),
    ),
  ).thenAnswer((invocation) async {
    final items =
        invocation.namedArguments[#items] as List<FinalizeRequestItem>;
    return [for (final i in items) (result ?? readyResult)(i.mediaId)];
  });
}

/// What [FakeGifPreparer] makes of a GIF: the picked bytes unchanged, a JPEG
/// thumbnail type, `image/gif`.
ProcessedImage fakeGifProcessed([String tag = 'g']) => ProcessedImage(
  fullBytes: Uint8List.fromList(List.filled(40, tag.codeUnitAt(0))),
  thumbBytes: _tinyPng,
  width: 320,
  height: 240,
  fullMd5: 'gif-$tag',
  thumbMd5: 'gif-thumb-$tag',
  blurhash: 'LEHV6nWB2yk8pyo0adR*.7kCMdnj',
  contentType: kGifContentType,
  thumbContentType: 'image/jpeg',
);

/// A GIF source that returns scripted bytes without a platform channel.
class FakeGifSource implements GifSource {
  Uint8List? next;
  int calls = 0;

  /// When set, the next pick throws it.
  Object? failWith;

  @override
  Future<Uint8List?> pick() async {
    calls++;
    final failure = failWith;
    if (failure != null) {
      failWith = null;
      throw failure;
    }
    final out = next;
    next = null;
    return out;
  }
}

/// Prepares instantly: the first byte becomes the tag. A first byte of 0
/// makes it refuse with [refusal].
class FakeGifPreparer implements GifPreparer {
  GifRefusedException refusal = GifRefusedException.tooBig;
  final List<Uint8List> prepared = [];

  @override
  Future<ProcessedImage> prepare(Uint8List bytes) async {
    prepared.add(bytes);
    if (bytes.isNotEmpty && bytes.first == 0) throw refusal;
    return fakeGifProcessed(String.fromCharCode(bytes.first));
  }
}

/// A real animated GIF ([frames] solid frames of [width] x [height]) for the
/// checks that read a GIF's headers.
Uint8List realGifBytes({int width = 8, int height = 6, int frames = 2}) {
  final first = img.Image(width: width, height: height);
  img.fill(first, color: img.ColorRgb8(200, 30, 30));
  for (var i = 1; i < frames; i++) {
    final next = img.Image(width: width, height: height);
    img.fill(next, color: img.ColorRgb8(30, 30, 200));
    first.addFrame(next);
  }
  return Uint8List.fromList(img.encodeGif(first));
}

pb.MediaResult rejectedGif(String mediaId, [String? reason]) =>
    rejectedResult(mediaId, reason ?? 'This GIF is too large or too long.');
