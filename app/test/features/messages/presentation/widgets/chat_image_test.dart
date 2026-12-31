import 'dart:async';

import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_attachment.dart';
import 'package:dzeroth/features/messages/presentation/widgets/chat_image.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_input_bar.dart';
import 'package:dzeroth/features/posts/domain/post_text_rules.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/overlays/app_image_viewer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_chat_media.dart' show allBytes;
import '../../../../support/fakes/fake_crypto_engine.dart';
import '../../../../support/rigs/theme_harness.dart';

class _Api implements ChatImagesApi {
  final objects = <String, Uint8List>{};
  var downloads = 0;

  /// The next downloads that fail (a dropped connection).
  var failures = 0;

  /// Thrown by every download while set.
  ChatImageException? refusal;

  /// Downloads of an object listed here wait for its completer.
  final held = <String, Completer<void>>{};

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
    final refused = refusal;
    if (refused != null) throw refused;
    if (failures > 0) {
      failures--;
      throw Exception('offline');
    }
    await held[request.objectId]?.future;
    return request.objectId;
  }

  @override
  Future<void> put(
    String url,
    Map<String, String> headers,
    Stream<Uint8List> body,
    int length, {
    void Function(double sent)? onProgress,
  }) async {
    objects['c/conv1/o${objects.length}'] = await allBytes(body, length);
  }

  @override
  Future<Uint8List> get(String url, {required int maxBytes, int? from}) async =>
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
    uploader = ChatImages(api: api, engine: () => engine);
    viewer = ChatImages(api: api, engine: () => engine);
    final sealed = await uploader.seal(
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
    final id = await uploader.upload(
      const ChatScope.conversation('conv1'),
      sealed.media.sizeBytes.toInt(),
      (i) async => sealed.pieces[i],
      idempotencyKey: 'k',
    );
    uploader.remember(id, png);
    media = sealed.media.deepCopy()..objectId = id;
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

  testWidgets('a bubble unpacks a photo at the size it shows it', (
    tester,
  ) async {
    media
      ..width = 1600
      ..height = 1200;
    await tester.runAsync(
      () => pumpThemed(
        tester,
        MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 2),
          child: scoped(
            ChatImageView(
              scope: const ChatScope.conversation('conv1'),
              media: media,
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    final image = tester
        .widget<Image>(find.byKey(ChatImageView.imageKey))
        .image;
    // 260 logical pixels wide, two to a pixel: not the 1600 it was sent at.
    expect(image, isA<ResizeImage>().having((i) => i.width, 'width', 520));
    expect((image as ResizeImage).height, isNull, reason: 'keeps its shape');
  });

  testWidgets('a very tall photo still fills its bubble', (tester) async {
    media
      ..width = 100
      ..height = 1600;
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
    final image = tester
        .widget<Image>(find.byKey(ChatImageView.imageKey))
        .image;
    // Its bubble is 96 wide (the least), so 96 across are needed, not the 20
    // that fit the height.
    expect(image, isA<ResizeImage>().having((i) => i.width, 'width', 96));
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

  Widget view(pb.MessageMedia media, {bool autoLoad = true}) => scoped(
    ChatImageView(
      scope: const ChatScope.conversation('conv1'),
      media: media,
      autoLoad: autoLoad,
    ),
  );

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }

  testWidgets('Tab reaches a photo and Enter opens it', (tester) async {
    await tester.runAsync(() => pumpThemed(tester, view(media)));
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(AppImageViewer), findsOneWidget);
  });

  testWidgets('in a bubble with a menu, Enter on the photo opens the photo '
      'and Enter on the bubble the menu', (tester) async {
    var menus = 0;
    Widget bubble() => scoped(
      MessageBubble.group(
        id: 'm1',
        own: false,
        text: '',
        at: null,
        peerName: 'Sam',
        now: DateTime.now(),
        firstOfGroup: true,
        lastOfGroup: true,
        onOpenLink: (_) {},
        onActions: (_) => menus++,
        attachment: BubbleAttachment(
          said: 'a photo',
          framed: true,
          child: ChatImageView(
            scope: const ChatScope.conversation('conv1'),
            media: media,
          ),
        ),
      ),
    );
    await tester.runAsync(() => pumpThemed(tester, bubble()));
    await settle(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect((menus, find.byType(AppImageViewer).evaluate().length), (1, 0));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect((menus, find.byType(AppImageViewer).evaluate().length), (1, 1));
  });

  testWidgets('a photo that failed to load loads on a tap', (tester) async {
    api.failures = 2;
    await tester.runAsync(() => pumpThemed(tester, view(media)));
    await settle(tester);
    expect(find.text(ChatImageCopy.damaged), findsOneWidget);
    expect(api.downloads, 1);

    // Still offline: the retry runs, fails, and can be tried again.
    await tester.tap(find.byType(ChatImageView));
    await settle(tester);
    expect(api.downloads, 2);
    expect(find.text(ChatImageCopy.damaged), findsOneWidget);

    await tester.tap(find.byType(ChatImageView));
    await settle(tester);
    expect(api.downloads, 3);
    expect(find.byKey(ChatImageView.imageKey), findsOneWidget);
    expect(find.text(ChatImageCopy.damaged), findsNothing);
  });

  testWidgets('a failed photo is a button; an expired one is not and is not '
      'asked for again', (tester) async {
    final handle = tester.ensureSemantics();
    api.failures = 1;
    await tester.runAsync(() => pumpThemed(tester, view(media)));
    await settle(tester);
    bool isButton() => tester
        .getSemantics(find.byType(ChatImageView))
        .flagsCollection
        .isButton;
    expect(isButton(), isTrue);

    api.refusal = const ChatImageException('This photo has expired.');
    await tester.tap(find.byType(ChatImageView));
    await settle(tester);
    expect(find.text(ChatImageCopy.expired), findsOneWidget);
    expect(isButton(), isFalse);
    expect(api.downloads, 2);
    await tester.tap(find.byType(ChatImageView));
    await settle(tester);
    expect(api.downloads, 2);
    handle.dispose();
  });

  testWidgets('a slow answer for the previous photo never shows on the next', (
    tester,
  ) async {
    final first = media;
    final second = first.deepCopy()..objectId = 'c/conv1/missing';
    final hold = api.held[first.objectId] = Completer<void>();
    // The spinner never settles while the first download waits.
    Widget app(pb.MessageMedia m) => MaterialApp(home: view(m));
    await tester.pumpWidget(app(first));
    await tester.pumpWidget(app(second));
    await settle(tester);
    expect(find.text(ChatImageCopy.damaged), findsOneWidget);

    hold.complete();
    await settle(tester);
    expect(find.byKey(ChatImageView.imageKey), findsNothing);
    expect(find.text(ChatImageCopy.damaged), findsOneWidget);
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
            attachment: imageAttachment(media),
          ),
          peerName: 'Sam',
          now: now,
          firstOfGroup: true,
          lastOfGroup: true,
          onOpenLink: (_) {},
          attachment: BubbleAttachment(
            said: 'a photo',
            framed: true,
            child: ChatImageView(
              scope: const ChatScope.conversation('conv1'),
              media: media,
              autoLoad: false,
            ),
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
