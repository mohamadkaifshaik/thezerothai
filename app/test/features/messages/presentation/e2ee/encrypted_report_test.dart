import 'dart:typed_data';

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/vault/vault_status.dart';
import 'package:dzeroth/features/messages/domain/message_disclosure.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_content_codec.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_copy.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/widgets/system_line_row.dart';
import 'package:dzeroth/features/messages/presentation/report_conversation.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:dzeroth/gen/dzeroth/moderation/v1/moderation.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';
import '../../../../support/rigs/messaging_flow_rig.dart';
import '../../../../support/rigs/theme_harness.dart';
import '../../../../support/fixtures/thread_test_support.dart';

const _peerMsg = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _peerMsg2 = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const _ownMsg = 'cccccccccccccccccccccccccccccccc';
const _lostMsg = 'dddddddddddddddddddddddddddddddd';
const _goneMsg = 'eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee';
const _lineId = 'ffffffffffffffffffffffffffffffff';

void main() {
  final ref = ThreadRef.conversation(kThreadId);
  final base = DateTime.now().toUtc().add(const Duration(hours: 1));

  DecryptedMessage entry(
    String id, {
    bool mine = false,
    int minutes = 0,
    EncryptedMessageState state = EncryptedMessageState.visible,
    MessageCheck check = MessageCheck.ok,
    bool canReport = true,
    MessageCheckDetail? detail,
  }) => DecryptedMessage(
    id: id,
    at: base.add(Duration(minutes: minutes)),
    mine: mine,
    state: state,
    check: check,
    checkDetail: detail,
    text: state == EncryptedMessageState.visible && check == MessageCheck.ok
        ? 'secret $id'
        : '',
    canReport: canReport,
  );

  Future<({FakeEncryptedMessaging port, MessagingFlowRig rig})> open(
    WidgetTester tester, {
    List<ThreadEntry>? entries,
    Set<String> flags = const {'messaging', 'graph', 'reports'},
    Uint8List? payload,
    // false: the e2ee_dm flag is off with a vault on the device (`manage`).
    bool flagOn = true,
    Size size = const Size(390, 844),
  }) async {
    final server = MessagingFlowRig.serverWithConversation();
    server.conversations[kThreadId]!.encryption =
        ConversationEncryption.CONVERSATION_ENCRYPTION_MLS;
    final port = FakeEncryptedMessaging();
    addTearDown(port.dispose);
    port.setThread(
      ref,
      EncryptedThread(
        conversationId: kThreadId,
        entries:
            entries ??
            [
              entry(_peerMsg),
              entry(_peerMsg2, minutes: 1, check: MessageCheck.unverified),
              entry(_ownMsg, mine: true, minutes: 2, canReport: false),
            ],
        hasMore: false,
        security: const ConversationSecurity(
          state: ConversationEncryptionState.ready,
        ),
      ),
    );
    port.setReportPayload(kThreadId, _peerMsg, payload);
    port.setReportPayload(kThreadId, _peerMsg2, payload);
    final rig = MessagingFlowRig(
      server: server,
      flags: {...flags, if (flagOn) kFeatureE2eeDm},
    );
    await rig.pump(
      tester,
      location: AppRouter.messagePath(kThreadId),
      size: size,
      encrypted: port,
      device: FakeEncryptionDevice(status: VaultStatus.ready, vaultKnown: true),
    );
    return (port: port, rig: rig);
  }

  Finder bubble(String id) => find.byKey(ValueKey('bubble-$id'));

  Future<void> choose(WidgetTester tester, String id) async {
    await tester.longPress(bubble(id));
    await tester.pumpAndSettle();
    await tester.tap(find.text(kReportMessageLabel));
    await tester.pumpAndSettle();
  }

  Uint8List bytes(int n) => Uint8List.fromList(List.filled(n, 7));

  group('encrypted message reports', () {
    testWidgets('Report on a peer message reads the payload once and opens '
        'the sheet with the encrypted detail', (tester) async {
      final r = await open(tester, payload: bytes(40));
      r.port.payloadEdits = [
        DisclosedEdit('e1' * 16, bytes(20)),
        // Over the limit of a report: left out, the rest still goes.
        DisclosedEdit('e2' * 16, bytes(8193)),
      ];

      await tester.longPress(bubble(_peerMsg));
      await tester.pumpAndSettle();
      expect(
        r.port.calls.where((c) => c == 'reportPayload'),
        isEmpty,
        reason: 'the payload is read only after Report message is chosen',
      );
      await tester.tap(find.text(kReportMessageLabel));
      await tester.pumpAndSettle();

      expect(r.port.calls.where((c) => c == 'reportPayload'), hasLength(1));
      expect(find.textContaining(kReportEncryptedDetail), findsOneWidget);
      expect(find.textContaining(kReportUnverifiedDetail), findsNothing);
      expect(r.rig.server.reports, isEmpty, reason: 'nothing sent yet');

      await tester.tap(find.text("It's spam"));
      await tester.pump();
      final send = find.widgetWithText(AppPillButton, 'Send report');
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();

      expect(r.rig.server.reports, hasLength(1));
      final sent = r.rig.server.reports.single;
      expect(sent.targetType, ReportTargetType.REPORT_TARGET_TYPE_MESSAGE);
      expect(sent.targetId, '$kThreadId:$_peerMsg');
      expect(sent.messagePayload, bytes(40));
      final edit = sent.messageEdits.single;
      expect(edit.messageId, 'e1' * 16);
      expect(edit.payload, bytes(20));
      expect(sent.reason, ReportReason.REPORT_REASON_SPAM);
      expect(sent.note, '');
      expect(sent.idempotencyKey, isNotEmpty);
      expect(
        r.port.calls.where((c) => c == 'reportPayload'),
        hasLength(1),
        reason: 'Send does not read the payload again',
      );
    });

    // Plan 5b Task 14 (report review): the flow also works with the flag off
    // and a vault on the device (access `manage`: a user keeps what they
    // have), and at the tablet and desktop widths.
    for (final (name, flagOn, size) in <(String, bool, Size)>[
      ('flag off, a vault here, phone', false, const Size(390, 844)),
      ('flag on, tablet', true, const Size(800, 900)),
      ('flag off, a vault here, desktop', false, const Size(1300, 900)),
    ]) {
      testWidgets('Report works: $name', (tester) async {
        final r = await open(
          tester,
          payload: bytes(40),
          flagOn: flagOn,
          size: size,
        );
        await choose(tester, _peerMsg);
        expect(r.port.calls.where((c) => c == 'reportPayload'), hasLength(1));
        expect(find.textContaining(kReportEncryptedDetail), findsOneWidget);
        await tester.tap(find.text("It's spam"));
        await tester.pump();
        final send = find.widgetWithText(AppPillButton, 'Send report');
        await tester.ensureVisible(send);
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(r.rig.server.reports, hasLength(1));
        expect(r.rig.server.reports.single.messagePayload, bytes(40));
      });
    }

    testWidgets('a report payload read that throws sends nothing and reports '
        'no message detail', (tester) async {
      final r = await open(tester, payload: bytes(40));
      final reported = <Object>[];
      r.rig.onUnexpectedError = (e, _) => reported.add(e);
      r.port.failNextOn(
        'reportPayload',
        StateError('boom $_peerMsg secret $_peerMsg'),
      );

      await choose(tester, _peerMsg);

      expect(find.text(kReportUnavailableText), findsOneWidget);
      expect(find.text('Send report'), findsNothing);
      expect(r.rig.server.reports, isEmpty);
      expect(reported, hasLength(1));
      expect(reported.single, isA<StateError>());
      expect((reported.single as StateError).message, 'reportPayload');
    });

    testWidgets('dismissing the report sheet after the payload was read '
        'sends nothing', (tester) async {
      final r = await open(tester, payload: bytes(40));

      await choose(tester, _peerMsg);
      expect(find.text('Send report'), findsOneWidget);
      // The system back gesture dismisses the sheet.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Send report'), findsNothing);
      expect(r.port.calls.where((c) => c == 'reportPayload'), hasLength(1));
      expect(r.rig.server.reports, isEmpty);
    });

    testWidgets('an unverified message adds the unverified sentence', (
      tester,
    ) async {
      await open(tester, payload: bytes(10));

      await choose(tester, _peerMsg2);

      expect(
        find.textContaining('$kReportEncryptedDetail $kReportUnverifiedDetail'),
        findsOneWidget,
      );
    });

    testWidgets('an unverified message with a commitment mismatch adds the '
        'sentence', (tester) async {
      await open(
        tester,
        payload: bytes(10),
        entries: [
          entry(
            _peerMsg,
            check: MessageCheck.unverified,
            detail: MessageCheckDetail.mismatch,
          ),
        ],
      );

      await choose(tester, _peerMsg);

      expect(find.textContaining(kReportUnverifiedDetail), findsOneWidget);
    });

    testWidgets('an unverified message with a bad report key does not: the '
        'server can still verify it', (tester) async {
      await open(
        tester,
        payload: bytes(10),
        entries: [
          entry(
            _peerMsg,
            check: MessageCheck.unverified,
            detail: MessageCheckDetail.badReportKey,
          ),
        ],
      );

      await choose(tester, _peerMsg);

      expect(find.textContaining(kReportEncryptedDetail), findsOneWidget);
      expect(find.textContaining(kReportUnverifiedDetail), findsNothing);
    });

    testWidgets('an undecodable message is reportable and gets no unverified '
        'sentence (it is not unverified)', (tester) async {
      await open(
        tester,
        payload: bytes(10),
        entries: [
          entry(
            _peerMsg,
            check: MessageCheck.undecodable,
            detail: MessageCheckDetail.undecodable,
          ),
        ],
      );

      await choose(tester, _peerMsg);

      expect(find.textContaining(kReportEncryptedDetail), findsOneWidget);
      expect(find.textContaining(kReportUnverifiedDetail), findsNothing);
    });

    testWidgets('null payload shows the snackbar and opens nothing', (
      tester,
    ) async {
      await open(tester, payload: null);

      await choose(tester, _peerMsg);

      expect(find.text(kReportUnavailableText), findsOneWidget);
      expect(find.textContaining(kReportEncryptedDetail), findsNothing);
      expect(find.text('Send report'), findsNothing);
    });

    testWidgets('an 8193-byte payload is treated as missing', (tester) async {
      await open(tester, payload: bytes(8193));

      await choose(tester, _peerMsg);

      expect(find.text(kReportUnavailableText), findsOneWidget);
      expect(find.text('Send report'), findsNothing);
    });

    testWidgets('an empty payload is treated as missing', (tester) async {
      await open(tester, payload: Uint8List(0));

      await choose(tester, _peerMsg);

      expect(find.text(kReportUnavailableText), findsOneWidget);
    });

    // Each long press gets a fresh route. An own-message options menu
    // must not intercept the next row's gesture.
    for (final (name, item, row) in [
      ('own', entry(_ownMsg, mine: true, canReport: false), bubble(_ownMsg)),
      (
        'undecryptable',
        entry(
          _lostMsg,
          state: EncryptedMessageState.undecryptable,
          canReport: false,
        ),
        bubble(_lostMsg),
      ),
      (
        'removed',
        entry(_goneMsg, state: EncryptedMessageState.removed, canReport: false),
        bubble(_goneMsg),
      ),
      (
        'system',
        SystemLineEntry(
          id: _lineId,
          at: base,
          kind: SystemLineKind.deviceAdded,
        ),
        find.byType(SystemLineRow),
      ),
    ]) {
      testWidgets('$name row has no Report action', (tester) async {
        final r = await open(tester, entries: [item]);
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.longPress(row.hitTestable());
        await tester.pumpAndSettle();
        expect(find.text(kReportMessageLabel), findsNothing);
        expect(r.port.calls.where((c) => c == 'reportPayload'), isEmpty);
      });
    }

    // The strict fake refuses a row with canReport on an own or undecryptable
    // message (its invariant), so the screen guard is pinned at the bubble.
    testWidgets('a bubble handler is never called for an own or undecryptable '
        'row even scripted with canReport', (tester) async {
      var reports = 0;
      for (final e in [
        entry(_ownMsg, mine: true),
        entry(_lostMsg, state: EncryptedMessageState.undecryptable),
        entry(_goneMsg, state: EncryptedMessageState.removed),
      ]) {
        await pumpThemed(
          tester,
          MessageBubble.encrypted(
            entry: e,
            peerName: 'Sam',
            now: base,
            firstOfGroup: true,
            lastOfGroup: true,
            linksEnabled: true,
            onOpenLink: (_) {},
            onReport: (_) => reports++,
          ),
        );
        await tester.longPress(bubble(e.id));
        await tester.pump();
      }
      expect(reports, 0);
    });

    testWidgets('nothing is called when the reports flag is off', (
      tester,
    ) async {
      final r = await open(
        tester,
        flags: const {'messaging', 'graph'},
        payload: bytes(10),
      );

      await tester.longPress(bubble(_peerMsg));
      await tester.pumpAndSettle();

      expect(find.text(kReportMessageLabel), findsNothing);
      expect(r.port.calls.where((c) => c == 'reportPayload'), isEmpty);
      expect(r.rig.server.reports, isEmpty);
    });

    test('the target id is "<conv>:<msg>" and a malformed id throws', () {
      final ok = entry(_peerMsg);
      expect(encryptedReportTargetId(kThreadId, ok), '$kThreadId:$_peerMsg');

      expect(
        () => encryptedReportTargetId('not-an-id', ok),
        throwsArgumentError,
      );
      expect(
        () => encryptedReportTargetId(kThreadId, entry('e1')),
        throwsArgumentError,
      );
      expect(
        () => encryptedReportTargetId(kThreadId, entry(_ownMsg, mine: true)),
        throwsArgumentError,
      );
      expect(
        () => encryptedReportTargetId(
          kThreadId,
          entry(_peerMsg, canReport: false),
        ),
        throwsArgumentError,
      );
      expect(
        () => encryptedReportTargetId(
          kThreadId,
          entry(_peerMsg, state: EncryptedMessageState.removed),
        ),
        throwsArgumentError,
      );
    });
  });
}
