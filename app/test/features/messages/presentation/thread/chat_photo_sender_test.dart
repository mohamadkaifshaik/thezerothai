import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/features/media/data/image/image_picker_service.dart';
import 'package:dzeroth/features/media/domain/image_processor.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/presentation/thread/chat_photo_sender.dart';
import 'package:dzeroth/features/messages/presentation/widgets/chat_image.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _Picker extends Mock implements ImagePickerService {}

class _Processor extends Mock implements ImageProcessor {}

class _Images extends Mock implements ChatImages {}

class _Processed extends Mock implements ProcessedImage {}

// The photo button of both composers (messages plan P1.1b).

void main() {
  const scope = ChatScope.group('g');
  final media = pb.MessageMedia(objectId: 'o');
  late _Picker picker;
  late _Processor processor;
  late _Images images;
  late ChatPhotoSender photo;
  late List<String> sent;

  setUpAll(() {
    registerFallbackValue(Uint8List(0));
    registerFallbackValue(ImagePurpose.chat);
    registerFallbackValue(scope);
    registerFallbackValue(_Processed());
  });

  setUp(() {
    picker = _Picker();
    processor = _Processor();
    images = _Images();
    photo = ChatPhotoSender();
    sent = [];
    when(() => picker.pickImages(limit: 1))
        .thenAnswer((_) async => [Uint8List(1)]);
    when(() => processor.process(any(), any()))
        .thenAnswer((_) async => _Processed());
    when(() => images.upload(any(), any())).thenAnswer((_) async => media);
  });

  Future<BuildContext> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ImagePickerService>.value(value: picker),
          RepositoryProvider<ImageProcessor>.value(value: processor),
          RepositoryProvider<ChatImages>.value(value: images),
        ],
        child: const SizedBox(),
      ),
    );
    return tester.element(find.byType(SizedBox));
  }

  Future<void> send(pb.MessageMedia m) async => sent.add(m.objectId);

  testWidgets('sent: busy until the chat has it, one photo at a time', (
    tester,
  ) async {
    final context = await pump(tester);
    final sending = Completer<void>();
    final first = photo.pick(context, scope, (m) async {
      await send(m);
      await sending.future;
    });
    expect(photo.busy, isTrue);
    await tester.pump();
    expect(sent, ['o']);
    await photo.pick(context, scope, send);
    expect(sent, ['o']);
    verify(() => picker.pickImages(limit: 1)).called(1);

    sending.complete();
    await first;
    expect(photo.busy, isFalse);
    expect(photo.error, isNull);
    photo.dispose();
  });

  testWidgets('none picked: nothing is sent, nothing is said', (tester) async {
    final context = await pump(tester);
    when(() => picker.pickImages(limit: 1)).thenAnswer((_) async => []);
    await photo.pick(context, scope, send);
    expect(sent, isEmpty);
    expect(photo.busy, isFalse);
    expect(photo.error, isNull);
    photo.dispose();
  });

  testWidgets('a failure says why until the next try', (tester) async {
    final context = await pump(tester);
    when(() => processor.process(any(), any())).thenThrow(StateError('x'));
    await photo.pick(context, scope, send);
    expect(photo.error, ChatImageCopy.unsupported);

    when(() => processor.process(any(), any()))
        .thenAnswer((_) async => _Processed());
    when(() => images.upload(any(), any())).thenThrow(StateError('offline'));
    await photo.pick(context, scope, send);
    expect(photo.error, ChatImageCopy.failed);

    when(() => images.upload(any(), any())).thenAnswer((_) async => media);
    await photo.pick(context, scope, (_) => throw StateError('refused'));
    expect(photo.error, ChatImageCopy.failed);
    expect(photo.busy, isFalse);

    final again = photo.pick(context, scope, send);
    expect(photo.error, isNull);
    await again;
    expect(sent, ['o']);
    photo.dispose();
  });

  testWidgets('the screen closes while it uploads: not sent, no error', (
    tester,
  ) async {
    final context = await pump(tester);
    final upload = Completer<pb.MessageMedia>();
    when(() => images.upload(any(), any())).thenAnswer((_) => upload.future);
    final result = photo.pick(context, scope, send);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    photo.dispose();
    upload.complete(media);
    await result;
    expect(sent, isEmpty);
  });
}
