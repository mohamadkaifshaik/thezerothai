import 'dart:typed_data';

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/messages/domain/chat_file_format.dart';
import 'package:dzeroth/features/messages/domain/chat_files.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/chat_media_sends.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_attachment.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_thread_screen.dart';
import 'package:dzeroth/features/messages/presentation/thread/attach_menu.dart';
import 'package:dzeroth/features/messages/presentation/thread/chat_photo_sender.dart';
import 'package:dzeroth/features/messages/presentation/widgets/file_message.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_input_bar.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_chat_files.dart';
import '../../../../support/fakes/fake_chat_media.dart';
import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';
import '../../../../support/fakes/scheduled_flags.dart';
import '../../../../support/fixtures/thread_test_support.dart';
import '../../../../support/rigs/messaging_flow_rig.dart';
import '../../groups/fake_group_chats.dart';

/// Files in both kinds of chat (messages plan P2.3).
void main() {
  late FakeChatMedia media;
  late FakeFilePicker picker;
  late FakeFileSaver saver;
  setUp(() {
    media = FakeChatMedia();
    picker = FakeFilePicker();
    saver = FakeFileSaver();
  });
  tearDown(() => media.sends.clearSession());

  const flags = {
    'messaging',
    'graph',
    kFeatureE2eeDm,
    kFeatureChatMedia,
    kFeatureChatFiles,
  };

  List<RepositoryProvider<dynamic>> providers() => [
    RepositoryProvider<ChatImages>.value(value: media.images),
    RepositoryProvider<ChatMediaSends>.value(value: media.sends),
    RepositoryProvider<ChatFilePicker>.value(value: picker),
    RepositoryProvider<ChatFileSaver>.value(value: saver),
  ];

  Future<void> oneToOne(
    WidgetTester tester, {
    Set<String> on = flags,
    pb.MessageAttachment? theirs,
  }) async {
    final port = FakeEncryptedMessaging();
    addTearDown(port.dispose);
    port.setThread(
      ThreadRef.conversation(kThreadId),
      EncryptedThread(
        conversationId: kThreadId,
        security: const ConversationSecurity(
          state: ConversationEncryptionState.ready,
        ),
        entries: [
          if (theirs != null)
            DecryptedMessage(
              id: 'a' * 32,
              at: DateTime.now().subtract(const Duration(minutes: 1)),
              mine: false,
              text: '',
              attachment: theirs,
            ),
        ],
      ),
    );
    final server = MessagingFlowRig.serverWithConversation();
    server.conversations[kThreadId]!.encryption =
        ConversationEncryption.CONVERSATION_ENCRYPTION_MLS;
    server.messages[kThreadId] = [];
    await MessagingFlowRig(server: server, flags: on).pump(
      tester,
      location: AppRouter.messagePath(kThreadId),
      size: const Size(400, 900),
      encrypted: port,
      device: FakeEncryptionDevice(),
      extraProviders: providers(),
    );
  }

  Future<void> group(
    WidgetTester tester, {
    Set<String> on = flags,
    pb.MessageAttachment? theirs,
  }) async {
    final chats = FakeGroupChats()
      ..thread = GroupThread(
        group: aGroup(encrypted: true),
        items: [
          textItem('m1', 'hi'),
          if (theirs != null)
            GroupThreadItem(
              message: textItem('m2', '').message,
              kind: GroupItemKind.text,
              attachment: theirs,
            ),
        ],
      );
    final cubit = GroupThreadCubit(chats, kGroupId);
    addTearDown(cubit.close);
    final onboarding = onboardingWithFlags(on);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: providers(),
        child: BlocProvider<OnboardingBloc>.value(
          value: onboarding,
          child: MaterialApp(
            theme: buildAppTheme(brightness: Brightness.light),
            home: BlocProvider.value(
              value: cubit..load(),
              child: GroupThreadScreen(
                ownUserId: kOwnId,
                onOpenInfo: () {},
                onBack: () {},
                now: DateTime.now,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> beat(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  final attach = find.byKey(MessageInputBar.attachKey);
  final field = find.byKey(MessageInputBar.fieldKey);
  final save = find.byKey(FileMessageView.saveKey);
  final big = Uint8List.fromList(
    List.generate(kChatFilePart + 1000, (i) => i % 253),
  );

  Future<void> pickFile(WidgetTester tester) async {
    await tester.tap(attach);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ChatAttachChoice.file.key));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  }

  Future<pb.MessageAttachment> received() async {
    final sealed = await media.images.sealParts(
      'application/pdf',
      big.length,
      (from, to) async => Uint8List.sublistView(big, from, to),
    );
    media.api.objects['c/x/file'] = Uint8List.fromList([
      for (final p in sealed.pieces) ...p,
    ]);
    return pb.MessageAttachment(
      kind: kFileAttachment,
      media: sealed.media..objectId = 'c/x/file',
      fileName: 'a/b/plan\u202E.pdf',
    );
  }

  void both(
    String name,
    ChatScope scope,
    Future<void> Function(
      WidgetTester, {
      Set<String> on,
      pb.MessageAttachment? theirs,
    })
    open,
  ) {
    testWidgets('$name: a file is sent with the text as its caption; the copy '
        'the picker made is gone', (tester) async {
      await open(tester);
      final file = picker.next = FakePickedFile('plan.pdf', big);
      await tester.enterText(field, 'see page 3');
      await tester.pump();
      await pickFile(tester);
      await beat(tester);
      expect(file.disposed, isTrue);
      final (to, content) = media.delivered.single;
      expect(to, scope);
      expect(content.text, 'see page 3');
      final a = content.attachments.single;
      expect((a.kind, a.fileName), (kFileAttachment, 'plan.pdf'));
      expect(chatFileSizeOf(a.media.sizeBytes.toInt()), big.length);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    });

    testWidgets('$name: too large, empty, or nothing picked', (tester) async {
      await open(tester);
      final large = picker.next = FakePickedFile(
        'film.mov',
        Uint8List(1),
        length: kMaxChatFileBytes + 1,
      );
      await pickFile(tester);
      expect(find.text(ChatFileCopy.tooLarge), findsOneWidget);
      expect(large.disposed, isTrue);
      picker.next = FakePickedFile('x', Uint8List(0));
      await pickFile(tester);
      expect(find.text(ChatFileCopy.empty), findsOneWidget);
      picker.next = null;
      await pickFile(tester);
      expect(find.text(ChatFileCopy.empty), findsNothing);
      expect(media.api.asked, 0);
    });

    testWidgets('$name: a received one shows its name and size and is loaded '
        'only to be saved, with the flag off too', (tester) async {
      await open(
        tester,
        on: {...flags}..remove(kFeatureChatFiles),
        theirs: await received(),
      );
      // Photos only: no menu, the photo picker itself.
      expect(find.byTooltip('Send a photo'), findsOneWidget);
      expect(find.text('plan.pdf'), findsOneWidget);
      expect(find.text('PDF · 1.0 MB'), findsOneWidget);
      expect(media.api.ranges, isEmpty);

      saver.refused = true;
      await tester.tap(save);
      await beat(tester);
      expect(media.api.ranges, isEmpty);
      expect(find.text('PDF · 1.0 MB'), findsOneWidget);

      saver.refused = false;
      await tester.tap(save);
      await beat(tester);
      expect(saver.saved, {'plan.pdf': big});
      expect(find.text('PDF · 1.0 MB · Saved'), findsOneWidget);
    });

    testWidgets('$name: one that is gone leaves nothing half-written', (
      tester,
    ) async {
      final theirs = await received();
      media.api.objects.clear();
      await open(tester, theirs: theirs);
      await tester.tap(save);
      await beat(tester);
      expect(find.text('PDF · 1.0 MB · ${FileCopy.expired}'), findsOneWidget);
      expect(saver.saved, isEmpty);
      expect(saver.abandoned, ['plan.pdf']);
    });
  }

  both('a chat', ChatScope.conversation(kThreadId), oneToOne);
  both('a group', ChatScope.group(kGroupId), group);

  testWidgets('a mouse gets a menu at the button', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 900);
    addTearDown(tester.view.reset);
    await group(tester);
    picker.next = FakePickedFile('plan.pdf', big);
    await pickFile(tester);
    await beat(tester);
    expect(media.delivered, hasLength(1));
  });
}
