import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/chat_media_sends.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_thread_screen.dart';
import 'package:dzeroth/features/messages/presentation/thread/media_send_rows.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_chat_media.dart';
import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';
import '../../../../support/fixtures/thread_test_support.dart';
import '../../../../support/rigs/messaging_flow_rig.dart';
import '../../groups/fake_group_chats.dart';

/// Photos on their way, in both kinds of chat (messages plan P2.1).
void main() {
  late FakeChatMedia media;
  setUp(() => media = FakeChatMedia());
  tearDown(() => media.sends.clearSession());

  List<RepositoryProvider<dynamic>> providers() => [
    RepositoryProvider<ChatImages>.value(value: media.images),
    RepositoryProvider<ChatMediaSends>.value(value: media.sends),
  ];

  Future<void> oneToOne(WidgetTester tester) async {
    final port = FakeEncryptedMessaging();
    addTearDown(port.dispose);
    // Nothing in it yet: a photo can be the first message shown.
    port.setThread(
      ThreadRef.conversation(kThreadId),
      EncryptedThread(
        conversationId: kThreadId,
        security: const ConversationSecurity(
          state: ConversationEncryptionState.ready,
        ),
        entries: const [],
      ),
    );
    final server = MessagingFlowRig.serverWithConversation();
    server.conversations[kThreadId]!.encryption =
        ConversationEncryption.CONVERSATION_ENCRYPTION_MLS;
    server.messages[kThreadId] = [];
    await MessagingFlowRig(
      server: server,
      flags: {'messaging', 'graph', kFeatureE2eeDm},
    ).pump(
      tester,
      location: AppRouter.messagePath(kThreadId),
      size: const Size(400, 900),
      encrypted: port,
      device: FakeEncryptionDevice(),
      extraProviders: providers(),
    );
  }

  Future<void> group(WidgetTester tester) async {
    final chats = FakeGroupChats()
      ..thread = GroupThread(
        group: aGroup(encrypted: true),
        items: [textItem('m1', 'hi')],
      );
    final cubit = GroupThreadCubit(chats, kGroupId);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: providers(),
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
    );
    await tester.pumpAndSettle();
  }

  // The progress ring turns: no pumpAndSettle while something uploads.
  Future<void> beat(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  void both(
    String name,
    Future<void> Function(WidgetTester) open,
    ChatScope at,
  ) {
    testWidgets('$name: uploading with its progress, then the chat has it', (
      tester,
    ) async {
      await open(tester);
      final upload = Completer<void>();
      media.api.uploads.add((told) {
        told?.call(0.4);
        return upload.future;
      });
      await media.sends.add(at, testPhoto(200), caption: 'look');
      await beat(tester);
      expect(find.byType(MediaSendBubble), findsOneWidget);
      expect(find.text('look'), findsOneWidget);
      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.descendant(
                of: find.byType(MediaSendBubble),
                matching: find.byType(CircularProgressIndicator),
              ),
            )
            .value,
        0.4,
      );
      upload.complete();
      await beat(tester);
      expect(find.byType(MediaSendBubble), findsNothing);
      expect(media.delivered.single.$1, at);
      expect(media.delivered.single.$2.text, 'look');
    });

    testWidgets('$name: refused, tapped to retry, then discarded', (
      tester,
    ) async {
      await open(tester);
      media.api.uploads.addAll([
        (_) => throw const ChatImageException('no'),
        (_) => throw const ValidationException('no'),
      ]);
      await media.sends.add(at, testPhoto(20), caption: 'look');
      await beat(tester);
      expect(find.text('Not sent. Tap to retry'), findsOneWidget);
      await tester.tap(find.text('Not sent. Tap to retry'));
      await beat(tester);
      expect(media.api.asked, 2);
      expect(find.text('Not sent. Tap to retry'), findsNothing);
      await tester.tap(find.text('Discard'));
      await beat(tester);
      expect(find.byType(MediaSendBubble), findsNothing);
      expect(media.store.saved, isEmpty);
      expect(media.delivered, isEmpty);
    });

    testWidgets("$name: another chat's photo is not here", (tester) async {
      await open(tester);
      media.api.uploads.add((_) => Completer<void>().future);
      await media.sends.add(
        const ChatScope.conversation('other'),
        testPhoto(20),
      );
      await beat(tester);
      expect(find.byType(MediaSendBubble), findsNothing);
    });
  }

  both('a chat', oneToOne, ChatScope.conversation(kThreadId));
  both('a group', group, ChatScope.group(kGroupId));

  testWidgets('without a network: tried after 5 seconds, then 10; what comes '
      'back later starts over', (tester) async {
    for (var i = 0; i < 4; i++) {
      media.api.uploads.add((_) => throw const NetworkException('off'));
    }
    await media.sends.add(ChatScope.group(kGroupId), testPhoto(1));
    await tester.pump(const Duration(milliseconds: 1));
    expect(media.api.asked, 1);
    await tester.pump(const Duration(seconds: 4));
    expect(media.api.asked, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(media.api.asked, 2);
    await tester.pump(const Duration(seconds: 9));
    expect(media.api.asked, 2);
    await tester.pump(const Duration(seconds: 1));
    expect(media.api.asked, 3);
    media.sends.wake();
    await tester.pump(const Duration(milliseconds: 1));
    expect(media.api.asked, 4);
    await tester.pump(const Duration(seconds: 5));
    expect(media.delivered, hasLength(1));
  });
}
