import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/features/media/data/image/image_picker_service.dart';
import 'package:dzeroth/features/media/domain/image_processor.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/chat_media_sends.dart';
import 'package:dzeroth/features/messages/presentation/thread/chat_photo_sender.dart';
import 'package:dzeroth/features/messages/presentation/widgets/chat_image.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _Picker extends Mock implements ImagePickerService {}

class _Processor extends Mock implements ImageProcessor {}

class _Sends extends Mock implements ChatMediaSends {}

class _Processed extends Mock implements ProcessedImage {}

// The photo button of both composers (messages plan P2.1).

void main() {
  const scope = ChatScope.group('g');
  late _Picker picker;
  late _Processor processor;
  late _Sends sends;
  late ChatPhotoSender photo;
  late List<(String, String)> added;
  late List<PhotoWords> taken;

  setUpAll(() {
    registerFallbackValue(Uint8List(0));
    registerFallbackValue(ImagePurpose.chat);
    registerFallbackValue(scope);
    registerFallbackValue(_Processed());
  });

  void picks(int n) => when(() => picker.pickImages(limit: kMaxPhotosAtOnce))
      .thenAnswer((_) async => [for (var i = 0; i < n; i++) Uint8List(i + 1)]);

  setUp(() {
    picker = _Picker();
    processor = _Processor();
    sends = _Sends();
    photo = ChatPhotoSender();
    added = [];
    taken = [];
    picks(1);
    when(() => processor.process(any(), any()))
        .thenAnswer((_) async => _Processed());
    when(
      () => sends.add(
        any(),
        any(),
        caption: any(named: 'caption'),
        replyTo: any(named: 'replyTo'),
      ),
    ).thenAnswer((call) async {
      added.add((
        call.namedArguments[#caption] as String,
        call.namedArguments[#replyTo] as String,
      ));
    });
  });

  Future<BuildContext> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ImagePickerService>.value(value: picker),
          RepositoryProvider<ImageProcessor>.value(value: processor),
          RepositoryProvider<ChatMediaSends>.value(value: sends),
        ],
        child: const SizedBox(),
      ),
    );
    return tester.element(find.byType(SizedBox));
  }

  Future<void> pick(BuildContext context) => photo.pick(
    context,
    scope,
    words: () => (caption: 'look', replyTo: 'r'),
    taken: taken.add,
  );

  testWidgets('several at once: the first has the caption and the reply; one '
      'pick at a time', (tester) async {
    final context = await pump(tester);
    picks(3);
    final first = pick(context);
    expect(photo.busy, isTrue);
    await pick(context);
    await first;
    verify(() => picker.pickImages(limit: kMaxPhotosAtOnce)).called(1);
    expect(added, [('look', 'r'), ('', ''), ('', '')]);
    expect(taken, [(caption: 'look', replyTo: 'r')]);
    expect(photo.busy, isFalse);
    expect(photo.error, isNull);
    photo.dispose();
  });

  testWidgets('none picked: nothing is sent, nothing is said', (tester) async {
    final context = await pump(tester);
    picks(0);
    await pick(context);
    expect(added, isEmpty);
    expect(taken, isEmpty);
    expect(photo.error, isNull);
    photo.dispose();
  });

  testWidgets('one that cannot be used is said and the others go, with the '
      'caption', (tester) async {
    final context = await pump(tester);
    picks(2);
    when(() => processor.process(any(), any())).thenAnswer((call) async {
      if ((call.positionalArguments.first as Uint8List).length == 1) {
        throw StateError('x');
      }
      return _Processed();
    });
    await pick(context);
    expect(added, [('look', 'r')]);
    expect(photo.error, ChatImageCopy.unsupported);
    photo.dispose();
  });

  testWidgets('one that cannot be saved says so and leaves the text; the next '
      'try clears it', (tester) async {
    final context = await pump(tester);
    when(
      () => sends.add(
        any(),
        any(),
        caption: any(named: 'caption'),
        replyTo: any(named: 'replyTo'),
      ),
    ).thenThrow(StateError('no vault'));
    await pick(context);
    expect(photo.error, ChatImageCopy.failed);
    expect(taken, isEmpty);
    final again = pick(context);
    expect(photo.error, isNull);
    await again;
    photo.dispose();
  });

  testWidgets('the screen closes meanwhile: the photo still goes, without the '
      'words of a composer that is gone', (tester) async {
    final context = await pump(tester);
    final preparing = Completer<ProcessedImage>();
    when(() => processor.process(any(), any()))
        .thenAnswer((_) => preparing.future);
    final result = pick(context);
    await tester.pumpWidget(const SizedBox());
    photo.dispose();
    preparing.complete(_Processed());
    await result;
    expect(added, [('', '')]);
    expect(taken, isEmpty);
  });
}
