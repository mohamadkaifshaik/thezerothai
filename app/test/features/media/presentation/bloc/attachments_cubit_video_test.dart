import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/features/media/data/upload/media_uploader.dart';
import 'package:dzeroth/features/media/data/video/video_conversion.dart';
import 'package:dzeroth/features/media/data/video/video_source.dart';
import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/domain/image_processor.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:dzeroth/features/media/domain/processing_cancellation.dart';
import 'package:dzeroth/features/media/domain/video_edit.dart';
import 'package:dzeroth/features/media/presentation/bloc/attachments_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../support/fixtures/media_fixtures.dart';

/// A pipeline that records what the cubit asks of the platform.
class FakeVideoPipeline extends PostVideoPipeline {
  Completer<void>? keepGate;
  XFile? next;
  bool present = true;
  Object? renderError;
  final kept = <String>[];
  final released = <String>[];
  final renders = <({String path, VideoProject? project})>[];
  final edits = <VideoProject>[];
  var _count = 0;

  @override
  Future<XFile?> choose({required bool fromFiles}) async => next;

  @override
  Future<XFile> keep(XFile picked) async {
    final path = 'kept-${_count++}.mp4';
    kept.add(path);
    await keepGate?.future;
    return XFile.fromData(Uint8List(8), path: path);
  }

  @override
  Future<void> release(XFile kept) async => released.add(kept.path);

  @override
  Future<bool> exists(XFile file) async => present;

  @override
  Future<ProcessedImage> render(
    XFile file,
    VideoProject? project,
    ImageProcessor processor,
    ProcessingCancellation cancellation,
  ) async {
    renders.add((path: file.path, project: project));
    if (renderError case final error?) throw error;
    return fakeProcessed('r${renders.length}');
  }

  @override
  Future<ProcessedImage> edit(
    ProcessedImage source,
    VideoProject project,
    ImageProcessor processor,
    ProcessingCancellation cancellation,
  ) async {
    edits.add(project);
    return fakeProcessed('e${edits.length}');
  }
}

XFile _picked([int bytes = 1024]) =>
    XFile.fromData(Uint8List(bytes), path: 'picked.mp4', name: 'picked.mp4');

const _project = VideoProject(
  range: (start: Duration.zero, end: Duration(seconds: 4), muted: true),
  overlay: TextLayer('Hi'),
);

void main() {
  setUpAll(registerMediaFallbacks);

  late FakeVideoPipeline videos;
  late AttachmentsCubit cubit;

  setUp(() {
    videos = FakeVideoPipeline();
    cubit = AttachmentsCubit(
      picker: FakeImagePicker(),
      processor: FakeImageProcessor(),
      uploader: MediaUploader(repository: MockMediaRepository()),
      videos: videos,
    );
  });

  tearDown(() => cubit.close());

  Future<void> pick(Future<VideoProject?> Function(String) editor) async {
    videos.next = _picked();
    await cubit.pickVideo(chooseProject: editor);
  }

  test('removal during retention skips the editor and releases once', () async {
    videos.keepGate = Completer<void>();
    var opened = false;
    final pending = pick((_) async {
      opened = true;
      return _project;
    });
    await pumpEventQueue();
    expect(videos.kept, hasLength(1));
    cubit.remove(cubit.state.items.single.id);
    videos.keepGate!.complete();
    await pending;
    expect(opened, isFalse);
    expect(videos.renders, isEmpty);
    expect(videos.released, videos.kept);
    expect(cubit.state.refusal, isNull);
  });

  for (final fails in [false, true]) {
    test(
      'a replaced editor cannot render or report errors (fails=$fails)',
      () async {
        final editor = Completer<VideoProject?>();
        final opened = Completer<void>();
        final pending = pick((_) {
          opened.complete();
          return editor.future;
        });
        await opened.future;
        cubit.remove(cubit.state.items.single.id);
        cubit.restore([
          (image: fakeProcessed('new'), altText: '', mediaId: 'new'),
        ]);
        if (fails) {
          editor.completeError(const FormatException('old'));
        } else {
          editor.complete(_project);
        }
        await pending;
        expect(cubit.state.items.single.mediaId, 'new');
        expect(cubit.state.refusal, isNull);
        expect(videos.renders, isEmpty);
        expect(videos.released, ['kept-0.mp4']);
      },
    );
  }

  test(
    'opens the editor on the kept copy and encodes once with the edit',
    () async {
      String? opened;
      await pick((path) async {
        opened = path;
        // While the editor is open the video shows as being prepared.
        expect(cubit.state.items.single.status, AttachmentStatus.processing);
        return _project;
      });
      expect(opened, 'kept-0.mp4');
      expect(videos.renders, [(path: 'kept-0.mp4', project: _project)]);
      final video = cubit.state.items.single;
      expect(video.status, AttachmentStatus.ready);
      expect(video.image!.fullMd5, 'full-r1');
      expect(cubit.videoEditOf(video.id), _project);
      expect(videos.released, isEmpty);
    },
  );

  test('✕ in the editor attaches the clip unedited', () async {
    await pick((_) async => uneditedVideo);
    expect(videos.renders.single.project, isNull);
    final video = cubit.state.items.single;
    expect(video.status, AttachmentStatus.ready);
    expect(cubit.videoEditOf(video.id), isNull);
  });

  test('cancelling the editor drops the pick and its copy', () async {
    await pick((_) async => null);
    expect(cubit.state.items, isEmpty);
    expect(videos.renders, isEmpty);
    expect(videos.released, ['kept-0.mp4']);
  });

  test('choosing nothing adds nothing', () async {
    videos.next = null;
    await cubit.pickVideo(chooseProject: (_) async => _project);
    expect(cubit.state.items, isEmpty);
    expect(videos.kept, isEmpty);
  });

  test(
    'a source over 96 MiB opens the editor on native (the output is checked)',
    () async {
      // Native transcodes the file from disk, so the source length is no limit.
      videos.next = _picked(maxClipBytes + 1);
      var opened = false;
      await cubit.pickVideo(
        chooseProject: (_) async {
          opened = true;
          return _project;
        },
      );
      expect(opened, isTrue);
      expect(cubit.state.refusal, isNull);
      expect(cubit.state.items.single.status, AttachmentStatus.ready);
    },
  );

  test(
    'an encoded clip over 96 MiB is refused with the trim message',
    () async {
      videos.renderError = const FormatException(clipTooLargeMessage);
      await pick((_) async => _project);
      expect(cubit.state.items, isEmpty);
      expect(cubit.state.refusal, clipTooLargeMessage);
      expect(videos.released, ['kept-0.mp4']);
    },
  );

  test('a failed encode is refused and its copy deleted', () async {
    videos.renderError = const FormatException(
      'Choose a clip up to 5 minutes.',
    );
    await pick((_) async => _project);
    expect(cubit.state.items, isEmpty);
    expect(cubit.state.refusal, 'Choose a clip up to 5 minutes.');
    expect(videos.released, ['kept-0.mp4']);
  });

  test('a re-edit encodes the original again, never the posted clip', () async {
    await pick((_) async => _project);
    final id = cubit.state.items.single.id;
    expect((await cubit.videoOriginalOf(id))!.path, 'kept-0.mp4');
    final next = _project.copyWith(overlay: () => const TextLayer('Bye'));
    await cubit.applyVideoEdit(id, next);
    expect(videos.renders.last, (path: 'kept-0.mp4', project: next));
    expect(videos.edits, isEmpty);
    expect(cubit.videoEditOf(id), next);
    expect(cubit.state.items.single.image!.fullMd5, 'full-r2');
  });

  test(
    'when the original has gone, the posted clip is edited from scratch',
    () async {
      await pick((_) async => _project);
      final id = cubit.state.items.single.id;
      videos.present = false;
      expect(await cubit.videoOriginalOf(id), isNull);
      // Its times referred to the original.
      expect(cubit.videoEditOf(id), isNull);
      await cubit.applyVideoEdit(id, _project);
      expect(videos.edits, [_project]);
      expect(videos.renders, hasLength(1));
    },
  );

  test('removing the video, or clearing, deletes its copy', () async {
    await pick((_) async => _project);
    cubit.remove(cubit.state.items.single.id);
    expect(videos.released, ['kept-0.mp4']);

    await pick((_) async => _project);
    cubit.clear();
    expect(videos.released, ['kept-0.mp4', 'kept-1.mp4']);
  });

  test('closing the composer deletes the copy', () async {
    await pick((_) async => _project);
    await cubit.close();
    await Future<void>.delayed(Duration.zero);
    expect(videos.released, ['kept-0.mp4']);
  });
}
