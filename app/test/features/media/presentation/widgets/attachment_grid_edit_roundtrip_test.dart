import 'dart:typed_data';

import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/media/data/upload/media_uploader.dart';
import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/domain/image_processor.dart';
import 'package:dzeroth/features/media/domain/image_size_plan.dart';
import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:dzeroth/features/media/domain/processing_cancellation.dart';
import 'package:dzeroth/features/media/presentation/bloc/attachments_cubit.dart';
import 'package:dzeroth/features/media/presentation/widgets/attachment_grid.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_canvas.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/text_mode.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../../../../support/fixtures/media_fixtures.dart';
import 'photo_editor/editor_harness.dart';

/// An 80 x 60 PNG: the editor decodes the processed preview, so it must be
/// an image.
final Uint8List _photo = Uint8List.fromList(
  img.encodePng(img.Image(width: 80, height: 60)),
);

/// [FakeImageProcessor] whose output is a real image.
class _Processor extends FakeImageProcessor {
  @override
  Future<ProcessedImage> process(
    Uint8List bytes,
    ImagePurpose purpose, {
    ProcessingCancellation? cancellation,
    ImageQuality? quality,
    PhotoEdit? edit,
  }) async {
    final out = await super.process(
      bytes,
      purpose,
      cancellation: cancellation,
      quality: quality,
      edit: edit,
    );
    return ProcessedImage(
      fullBytes: _photo,
      thumbBytes: out.thumbBytes,
      width: 80,
      height: 60,
      fullMd5: out.fullMd5,
      thumbMd5: out.thumbMd5,
      blurhash: out.blurhash,
    );
  }
}

/// Counts what is forgotten (an edit's new pixels forget the old upload).
class _Uploader extends MediaUploader {
  _Uploader() : super(repository: MockMediaRepository());

  final forgotten = <String>[];

  @override
  void forget(String jobId) {
    forgotten.add(jobId);
    super.forget(jobId);
  }
}

/// A photo's whole edit round trip through the composer's grid: pick, the
/// editor that opens by itself, a text and Next (processed once), then the
/// tile's ✎ shows the text still editable, and an unchanged Next processes
/// nothing and keeps the upload.
void main() {
  setUpAll(registerMediaFallbacks);

  testWidgets('pick, text, Next, reopen, unchanged Next', (tester) async {
    stubPhotoGallery();
    final picker = FakeImagePicker();
    final processor = _Processor();
    final uploader = _Uploader();
    final cubit = AttachmentsCubit(
      picker: picker,
      processor: processor,
      uploader: uploader,
    );
    addTearDown(cubit.close);
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: Brightness.light),
        home: Scaffold(
          body: BlocProvider.value(
            value: cubit,
            child: const AttachmentGrid(enabled: true),
          ),
        ),
      ),
    );

    // 1. One photo picked: the editor opens by itself.
    picker.next = [_photo];
    await tester.runAsync(cubit.pick);
    await tester.pump();
    await settleEditor(tester);
    expect(find.text('Edit image'), findsOneWidget);
    final picked = processor.edits.length;
    expect(picked, 1);
    expect(processor.edits.single, isNull);

    // 2. A text, then Next.
    await tapAndSettle(tester, 'Text');
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    await tapAndSettle(tester, 'Done');
    expect(find.text('Edit image'), findsOneWidget);
    await tapAndSettle(tester, 'Next');
    expect(find.text('Edit image'), findsNothing);

    // 3. Processed once more, with the text flattened into the markup.
    expect(processor.edits.length, picked + 1);
    final applied = processor.edits.last!;
    expect(applied.layers.single, isA<TextLayer>());
    expect((applied.layers.single as TextLayer).text, 'Hello');
    expect(applied.markup, isNotNull);
    await settleEditor(tester);
    final id = cubit.state.items.single.id;
    expect(cubit.state.items.single.status, AttachmentStatus.ready);
    expect(cubit.editOf(id), applied);
    expect(uploader.forgotten, [id]);

    // 4. The tile's edit reopens the editor: its `Edit photo` action (what
    // the ✎ does; in the test font the tile's wide `+ ALT` button lies over
    // the ✎ itself).
    final semantics = tester.ensureSemantics();
    tester.semantics.tap(find.semantics.byLabel(RegExp(r'^Photo 1 of 1')));
    semantics.dispose();
    await tester.pump();
    await settleEditor(tester);
    expect(find.text('Edit image'), findsOneWidget);

    // 5. The text is there and editable: a tap on it opens Text mode with
    // its words.
    await tester.tapAt(tester.getCenter(find.byKey(kEditorPhotoKey)));
    await tester.pumpAndSettle();
    expect(find.byType(TextMode), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Hello',
    );
    // System back leaves Text mode without a change.
    await tester.binding.handlePopRoute();
    await settleEditor(tester);
    expect(find.text('Edit image'), findsOneWidget);

    // 6. Next with nothing changed: no processing, the upload is kept.
    await tapAndSettle(tester, 'Next');
    expect(find.text('Edit image'), findsNothing);
    expect(processor.edits.length, picked + 1);
    expect(uploader.forgotten, [id]);
    expect(cubit.editOf(id), applied);
  });
}
