import 'dart:async';

import 'package:dzeroth/core/feature_flags/ui_shell_feature_flag.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/vault/vault_status.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/device/encryption_device.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_status.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_composer.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_copy.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_status_banner.dart';
import 'package:dzeroth/features/messages/presentation/widgets/not_encrypted_note.dart';
import 'package:dzeroth/features/messages/domain/people_source.dart';
import 'package:dzeroth/features/messages/presentation/conversations_screen.dart';
import 'package:dzeroth/features/messages/presentation/recipient_picker_screen.dart';
import 'package:dzeroth/features/messages/presentation/thread_screen.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:dzeroth/features/moderation/domain/reports_feature_flag.dart';
import 'package:dzeroth/features/notifications/domain/notifications_feature_flag.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.connect.spec.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.connect.spec.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/helpers/dz_finders.dart';
import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';
import '../../../../support/rigs/messaging_flow_rig.dart';
import '../../../../support/fixtures/thread_test_support.dart';

/// The five-flag matrix `messaging` x `ui_shell` x `search` x `reports`
/// x `notifications` (32 combinations) on the real router and the real
/// repositories. Each combination checks, in one session, what the flags
/// are documented to decide:
///
/// - `messaging`: the Inbox, a conversation and the picker open, or the route
///   redirects Home with not one messaging RPC.
/// - `ui_shell`: the Messages destination in the shell (F10); it needs
///   `messaging` too. A conversation is never inside the shell.
/// - `reports`: the "Report message" action on a peer's bubble and the "Report
///   @handle" item of the conversation menu.
/// - `notifications`: with push registered on Android the open thread polls
///   every 30 s, otherwise every 15 s.
/// - `search`: today's only people source cannot search the server, so the
///   flag changes nothing in the picker: typing filters the loaded Following
///   rows and sends no request (W4's source plugs in later).
void main() {
  const peerBubble = ValueKey('bubble-00000000000000000000000000000002');
  final combos = <Set<String>>[
    for (var bits = 0; bits < 32; bits++)
      {
        'graph',
        if (bits & 1 != 0) kFeatureMessaging,
        if (bits & 2 != 0) kFeatureUiShell,
        if (bits & 4 != 0) kPickerSearchFlag,
        if (bits & 8 != 0) kFeatureReports,
        if (bits & 16 != 0) kFeatureNotifications,
      },
  ];

  const messagingRpcs = '/${MessagingService.name}/';

  Finder inPicker(String text) => find.descendant(
    of: find.byType(RecipientPicker),
    matching: find.text(text),
  );

  for (final flags in combos) {
    final messaging = flags.contains(kFeatureMessaging);
    final uiShell = flags.contains(kFeatureUiShell);
    final search = flags.contains(kPickerSearchFlag);
    final reports = flags.contains(kFeatureReports);
    final notifications = flags.contains(kFeatureNotifications);
    final name =
        'messaging=$messaging ui_shell=$uiShell search=$search '
        'reports=$reports notifications=$notifications';

    testWidgets(name, (tester) async {
      final server = MessagingFlowRig.serverWithConversation();
      final rig = MessagingFlowRig(server: server, flags: flags);
      await rig.pump(tester);

      // --- the Inbox route -------------------------------------------------
      if (!messaging) {
        expect(rig.path, AppRouter.homePath, reason: 'Inbox redirects Home');
        expect(find.byType(ConversationsScreen), findsNothing);
        for (final location in [
          AppRouter.messageRequestsPath,
          AppRouter.messagePath(kThreadId),
          AppRouter.messageNewPath,
        ]) {
          rig.appRouter.router.go(location);
          await tester.pumpAndSettle();
          expect(rig.path, AppRouter.homePath, reason: '$location redirects');
        }
        expect(find.byIcon(Icons.mail), findsNothing);
        expect(find.byIcon(Icons.mail_outline), findsNothing);
        expect(
          server.calls.where((c) => c.startsWith(messagingRpcs)),
          isEmpty,
          reason: 'no messaging RPC without the flag',
        );
        return;
      }

      expect(rig.path, AppRouter.messagesPath);
      expect(find.byType(ConversationsScreen), findsOneWidget);
      expect(find.text('hello from sam'), findsOneWidget);
      // The Messages destination: selected (filled) in the new shell only.
      expect(
        byNavIcon(Icons.mail),
        uiShell ? findsOneWidget : findsNothing,
        reason: 'Messages destination needs messaging + ui_shell',
      );

      // --- a conversation (never inside the shell) -------------------------
      await rig.start(tester);
      await tester.tap(find.byKey(ValueKey('conversation-$kThreadId')));
      await tester.pumpAndSettle();
      expect(find.byType(ThreadScreen), findsOneWidget);
      expect(find.byIcon(Icons.mail), findsNothing);

      await tester.longPress(find.byKey(peerBubble));
      await tester.pumpAndSettle();
      expect(
        find.text(kReportMessageLabel),
        reports ? findsOneWidget : findsNothing,
        reason: 'the bubble menu needs reports',
      );
      // The message menu (message controls) opens with or without reports.
      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Conversation info'));
      await tester.pumpAndSettle();
      expect(
        find.text('Report @sam'),
        reports ? findsOneWidget : findsNothing,
        reason: 'the conversation menu needs reports',
      );
      expect(find.text('Block @sam'), findsOneWidget, reason: 'graph is on');
      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();

      // Push covers the thread only with the notifications flag (registered):
      // 30 s, else adaptive burst fallback (4 s for 0–30 s). At 5 s the
      // fallback poller has polled once while the 30 s poller has not.
      final polled = server.messageListCalls;
      await tester.pump(const Duration(seconds: 5));
      expect(
        server.messageListCalls - polled,
        notifications ? 0 : greaterThanOrEqualTo(1),
        reason: notifications ? 'hot interval 30 s' : 'adaptive burst 4 s',
      );
      await tester.pump(const Duration(seconds: 26));
      expect(
        server.messageListCalls - polled,
        notifications ? 1 : greaterThanOrEqualTo(2),
        reason: 'by 31 s: 1 poll at 30 s with push, or multiple burst polls without',
      );

      // --- the picker ------------------------------------------------------
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      unawaited(rig.appRouter.router.push(AppRouter.messageNewPath));
      await tester.pumpAndSettle();
      expect(find.byType(RecipientPicker), findsOneWidget);
      expect(inPicker('Sam Rivera'), findsOneWidget);
      await tester.enterText(find.byKey(kRecipientFieldKey), 'sa');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(
        server.count('/${GraphService.name}/ListFollowing'),
        1,
        reason: 'filtering loaded rows asks nothing, search or not',
      );
      expect(inPicker('Sam Rivera'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }

  // The `e2ee_dm` column: flag {on, off, unknown} x a vault on this device
  // {yes, no}, for a plaintext conversation. The thread is today's thread (the
  // texts on screen, the composer) in every cell, except that with the flag on
  // (access full) the not-encrypted note sits above the composer.
  Future<List<String>> threadTexts(
    WidgetTester tester, {
    FakeEncryptedMessaging? port,
    FakeEncryptionDevice? device,
  }) async {
    final server = MessagingFlowRig.serverWithConversation();
    server.conversations[kThreadId]!.encryption =
        ConversationEncryption.CONVERSATION_ENCRYPTION_NONE;
    final rig = MessagingFlowRig(
      server: server,
      flags: {
        'messaging',
        'graph',
        'reports',
        if (port != null && device != null && device.flag == E2eeFlag.on)
          kFeatureE2eeDm,
      },
    );
    final status = device == null
        ? null
        : EncryptionStatusCubit(
            device: device,
            messaging: port,
            flagOn: () => device.flag == E2eeFlag.on,
          );
    await rig.pump(
      tester,
      location: AppRouter.messagePath(kThreadId),
      encrypted: port,
      device: device,
      extraBlocs: [
        if (status != null)
          BlocProvider<EncryptionStatusCubit>.value(value: status),
      ],
    );
    final texts = [
      for (final t in tester.widgetList<Text>(find.byType(Text)))
        t.data ?? t.textSpan?.toPlainText() ?? '',
    ];
    expect(find.byKey(MessageComposer.fieldKey), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await status?.close();
    return texts;
  }

  for (final flag in E2eeFlag.values) {
    for (final vault in [true, false]) {
      testWidgets('e2ee_dm=${flag.name} vault=$vault: a plaintext thread is '
          'today\'s', (tester) async {
        // What a plaintext thread of the fixture draws with no encrypted
        // messaging in the tree at all (the baseline), without the
        // clock-dependent times.
        bool notATime(String t) => !RegExp(r'^\d{1,2}:\d{2}').hasMatch(t);
        final today = (await threadTexts(tester)).where(notATime).toSet();
        expect(today, containsAll(['m1', 'm2']));
        final port = FakeEncryptedMessaging();
        addTearDown(port.dispose);
        final device = FakeEncryptionDevice(
          status: vault ? VaultStatus.ready : VaultStatus.off,
          vaultKnown: vault,
          flag: flag,
        );
        final texts = (await threadTexts(
          tester,
          port: port,
          device: device,
        )).where(notATime).toSet();
        expect(texts, {
          ...today,
          // Only a usable vault can classify the conversation as plaintext.
          if (flag == E2eeFlag.on && vault) kMessagesNotEncryptedText,
        });
        // Only the local "has the vault seen this conversation" check; the
        // thread is never read from the port.
        expect(
          port.calls.where((c) => c != 'hasLocal'),
          isEmpty,
          reason: 'a plaintext thread reads nothing from the port',
        );
      });
    }
  }

  // The encryption flag off and no vault on this device (the encrypted
  // messaging objects may be in the tree): today's inbox, empty state and
  // picker, and not one call into the port.
  for (final empty in [false, true]) {
    testWidgets('e2ee_dm off, no vault: today\'s ${empty ? 'empty ' : ''}inbox '
        'and picker', (tester) async {
      final server = empty
          ? FakeMessagingServer()
          : MessagingFlowRig.serverWithConversation();
      final rig = MessagingFlowRig(
        server: server,
        flags: {'graph', 'messaging'},
      );
      final port = FakeEncryptedMessaging();
      addTearDown(port.dispose);
      await rig.pump(
        tester,
        extraProviders: [
          RepositoryProvider<EncryptionDevice>.value(
            value: FakeEncryptionDevice(flag: E2eeFlag.off, vaultKnown: false),
          ),
          RepositoryProvider<EncryptedMessaging?>.value(value: port),
        ],
      );

      expect(find.byType(ConversationsScreen), findsOneWidget);
      if (empty) {
        expect(find.text('Welcome to your inbox'), findsOneWidget);
        expect(find.byType(NotEncryptedNote), findsOneWidget);
      } else {
        expect(find.text('hello from sam'), findsOneWidget);
        expect(find.text(kEncryptedPlaceholderText), findsNothing);
      }
      expect(find.text(kEncryptionMixedNoteText), findsNothing);
      expect(find.byType(EncryptionStatusBanner), findsNothing);

      unawaited(rig.appRouter.router.push(AppRouter.messageNewPath));
      await tester.pumpAndSettle();
      expect(find.byType(RecipientPicker), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(RecipientPicker),
          matching: find.byType(NotEncryptedNote),
        ),
        findsOneWidget,
      );
      expect(find.text(kEncryptionMixedNoteText), findsNothing);
      expect(port.calls, isEmpty, reason: 'no new call');
      await tester.pumpWidget(const SizedBox());
    });
  }

  // Messaging off for this caller only (the third mode). The reports
  // flag still decides the report actions; ui_shell never adds the bar entry.
  for (final reports in [false, true]) {
    for (final uiShell in [false, true]) {
      testWidgets("messaging=readOnly ui_shell=$uiShell reports=$reports", (
        tester,
      ) async {
        final server = MessagingFlowRig.serverWithConversation();
        final rig = MessagingFlowRig(
          server: server,
          flags: {
            "graph",
            if (uiShell) kFeatureUiShell,
            if (reports) kFeatureReports,
          },
        );
        await rig.primeReadOnly(tester);
        await rig.pump(tester);

        expect(rig.path, AppRouter.messagesPath);
        expect(find.byType(ConversationsScreen), findsOneWidget);
        expect(find.byIcon(Icons.mail), findsNothing, reason: "no bar entry");
        expect(find.byTooltip("New message"), findsNothing);

        rig.appRouter.router.go(AppRouter.messageNewPath);
        await tester.pumpAndSettle();
        expect(rig.path, AppRouter.messagesPath);

        await tester.tap(find.byKey(ValueKey("conversation-$kThreadId")));
        await tester.pumpAndSettle();
        expect(find.byType(ThreadScreen), findsOneWidget);
        await tester.longPress(find.byKey(peerBubble));
        await tester.pumpAndSettle();
        expect(
          find.text(kReportMessageLabel),
          reports ? findsOneWidget : findsNothing,
        );
        // The message menu opens with or without reports.
        await tester.tapAt(const Offset(2, 2));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip("Conversation info"));
        await tester.pumpAndSettle();
        expect(find.text("Block @sam"), findsOneWidget);
        expect(find.text("Delete conversation"), findsOneWidget);
        expect(server.sends, isEmpty);
        await tester.tapAt(const Offset(2, 2));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
