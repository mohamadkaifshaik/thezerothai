import 'dart:async';

import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/media/data/upload/media_uploader.dart';
import 'package:dzeroth/features/media/presentation/bloc/attachments_cubit.dart';
import 'package:dzeroth/features/media/presentation/widgets/attachment_grid.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:material_ui/material_ui.dart';

import '../../../../support/fixtures/media_fixtures.dart';

/// One video that is ready, whose original is still being looked up.
class _Cubit extends AttachmentsCubit {
  _Cubit()
    : super(
        picker: FakeImagePicker(),
        processor: FakeImageProcessor(),
        uploader: MediaUploader(repository: MockMediaRepository()),
      ) {
    emit(
      AttachmentsState(
        items: [
          Attachment(
            id: 'v',
            kind: AttachmentKind.video,
            status: AttachmentStatus.ready,
            image: fakeProcessed(),
          ),
        ],
      ),
    );
  }

  int lookups = 0;

  @override
  Future<XFile?> videoOriginalOf(String id) {
    lookups++;
    return Completer<XFile?>().future;
  }
}

void main() {
  setUpAll(registerMediaFallbacks);

  testWidgets('two quick taps on Edit video open one editor', (tester) async {
    final cubit = _Cubit();
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: Brightness.light),
        home: Scaffold(
          body: BlocProvider<AttachmentsCubit>.value(
            value: cubit,
            child: const AttachmentGrid(enabled: true),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Edit video'));
    await tester.tap(find.byTooltip('Edit video'));
    await tester.pump();
    expect(cubit.lookups, 1);
  });
}
