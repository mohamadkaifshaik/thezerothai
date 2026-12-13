import 'dart:typed_data';

import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/presentation/widgets/chat_image.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_input_bar.dart';
import 'package:dzeroth/features/posts/domain/post_text_rules.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_crypto_engine.dart';
import '../../../../support/rigs/theme_harness.dart';

class _Api implements ChatImagesApi {
  final objects = <String, Uint8List>{};
  var downloads = 0;

  @override
  Future<pb.CreateChatMediaUploadResponse> createUpload(
    pb.CreateChatMediaUploadRequest request,
  ) async => pb.CreateChatMediaUploadResponse(
    objectId: 'c/${request.conversationId}/o${objects.length}',
    uploadUrl: 'u',
  );

  @override
  Future<String> downloadUrl(pb.GetChatMediaDownloadRequest request) async {
    downloads++;
    return request.objectId;
  }

  @override
  Future<void> put(
    String url,
    Map<String, String> headers,
    Uint8List body,
  ) async {
    objects['c/conv1/o${objects.length}'] = body;
  }

  @override
  Future<Uint8List> get(String url, {required int maxBytes}) async =>
      objects[url]!;
}

void main() {
  final png = Uint8List.fromList(img.encodePng(img.Image(width: 4, height: 3)));
  late _Api api;
  late ChatImages uploader;
  late ChatImages viewer;
  late pb.MessageMedia media;

  setUp(() async {
    api = _Api();
    final engine = FakeCryptoEngine();
    uploader = ChatImages(api: api, engine: () => engine, newKey: () => 'k');
    viewer = ChatImages(api: api, engine: () => engine, newKey: () => 'k');
    media = await uploader.upload(
      const ChatScope.conversation('conv1'),
      ProcessedImage(
        fullBytes: png,
        thumbBytes: Uint8List(0),
        width: 400,
        height: 300,
        fullMd5: '',
        thumbMd5: '',
        blurhash: 'LEHV6nWB2yk8pyo0adR*.7kCMdnj',
        contentType: 'image/png',
      ),
    );
  });

  Widget scoped(Widget child) =>
      RepositoryProvider<ChatImages>.value(value: viewer, child: child);

  testWidgets('a photo opens from the message key and shows', (tester) async {
    await tester.runAsync(
      () => pumpThemed(
        tester,
        scoped(
          ChatImageView(
            scope: const ChatScope.conversation('conv1'),
            media: media,
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(find.byKey(ChatImageView.imageKey), findsOneWidget);
    expect(api.downloads, 1);
    // Its box follows the photo's shape (4:3 within 260 x 320).
    expect(
      tester.getSize(find.byKey(ChatImageView.imageKey)),
      const Size(260, 195),
    );
  });

  testWidgets('a request photo waits for a tap', (tester) async {
    await pumpThemed(
      tester,
      scoped(
        ChatImageView(
          scope: const ChatScope.conversation('conv1'),
          media: media,
          autoLoad: false,
        ),
      ),
    );
    expect(find.text(ChatImageCopy.tapToView), findsOneWidget);
    expect(api.downloads, 0);
    await tester.runAsync(() async {
      await tester.tap(find.text(ChatImageCopy.tapToView));
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pump();
    expect(api.downloads, 1);
    expect(find.byKey(ChatImageView.imageKey), findsOneWidget);
  });

  testWidgets('a bubble with a photo reads as a photo', (tester) async {
    final handle = tester.ensureSemantics();
    final now = DateTime.now().toUtc();
    await pumpThemed(
      tester,
      scoped(
        MessageBubble.encrypted(
          entry: DecryptedMessage(
            id: 'm1',
            at: now,
            mine: false,
            text: 'look',
            media: media,
          ),
          peerName: 'Sam',
          now: now,
          firstOfGroup: true,
          lastOfGroup: true,
          onOpenLink: (_) {},
          photo: ChatImageView(
            scope: const ChatScope.conversation('conv1'),
            media: media,
            autoLoad: false,
          ),
        ),
      ),
    );
    expect(
      find.bySemanticsLabel(RegExp(r'^Sam sent a photo, look')),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('the photo button shows only when offered', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var taps = 0;
    Widget bar({VoidCallback? onAttach}) => MessageInputBar(
      controller: controller,
      draft: analyzePostDraft(''),
      onChanged: (_) {},
      onSubmit: null,
      onAttach: onAttach,
    );
    await pumpThemed(tester, bar());
    expect(find.byKey(MessageInputBar.attachKey), findsNothing);
    await pumpThemed(tester, bar(onAttach: () => taps++));
    await tester.tap(find.byKey(MessageInputBar.attachKey));
    expect(taps, 1);
    expect(
      tester.getSize(find.byKey(MessageInputBar.attachKey)).height,
      greaterThanOrEqualTo(44),
    );
  });

  test('a photo box keeps its shape inside the bubble', () {
    expect(chatImageBox(4000, 3000, 260, 320), const Size(260, 195));
    expect(chatImageBox(1000, 4000, 260, 320), const Size(96, 320));
    expect(chatImageBox(0, 0, 260, 320), const Size(195, 195));
    expect(chatImageBox(8000, 10, 260, 320), const Size(260, 96));
  });
}
