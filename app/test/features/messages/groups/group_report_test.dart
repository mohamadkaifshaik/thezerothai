import 'dart:typed_data';

import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/feature_flags/service_feature_gate.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/features/messages/domain/message_controls.dart';
import 'package:dzeroth/features/messages/domain/message_disclosure.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_copy.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_thread_screen.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_copy.dart';
import 'package:dzeroth/features/messages/presentation/report_conversation.dart';
import 'package:dzeroth/features/moderation/data/moderation_repository.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/moderation/v1/moderation.pb.dart' as mpb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../support/fakes/fake_transport.dart';
import '../../../support/helpers/report_sheet_finder.dart';
import 'fake_group_chats.dart';

void main() {
  final msgId = 'cd34' * 8;
  late FakeGroupChats chats;
  late List<mpb.ReportContentRequest> reports;

  setUp(() {
    chats = FakeGroupChats();
    reports = [];
  });

  ModerationRepository moderation({required bool on}) => ModerationRepository(
    apiClient: ApiClient.withTransport(
      FakeTransport((_, input) async {
        reports.add(input as mpb.ReportContentRequest);
        return mpb.ReportContentResponse(reportId: 'r1');
      }),
    ),
    gate: ServiceFeatureGate(isEnabled: () => on),
  );

  Future<void> pumpThread(
    WidgetTester tester,
    GroupThread thread, {
    required bool reportsOn,
  }) async {
    chats.thread = thread;
    final cubit = GroupThreadCubit(chats, kGroupId);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      RepositoryProvider<ModerationRepository>.value(
        value: moderation(on: reportsOn),
        child: RepositoryProvider<UnexpectedErrorReporter>.value(
          value: (_, _) {},
          child: MaterialApp(
            home: BlocProvider.value(
              value: cubit..load(),
              child: GroupThreadScreen(
                ownUserId: kOwnId,
                onOpenInfo: () {},
                onBack: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('the target id is group:message, both 32 hex', () {
    expect(groupMessageReportTargetId(kGroupId, msgId), '$kGroupId:$msgId');
    expect(() => groupMessageReportTargetId('x', msgId), throwsArgumentError);
    expect(
      () => groupMessageReportTargetId(kGroupId, 'm1'),
      throwsArgumentError,
    );
  });

  testWidgets('reports off: no Report entry', (tester) async {
    await pumpThread(
      tester,
      GroupThread(group: aGroup(), items: [textItem(msgId, 'hi')]),
      reportsOn: false,
    );
    await tester.longPress(find.text('hi'));
    await tester.pumpAndSettle();
    expect(find.text('Report message'), findsNothing);
  });

  testWidgets('own messages are never offered for report', (tester) async {
    await pumpThread(
      tester,
      GroupThread(
        group: aGroup(),
        items: [textItem(msgId, 'mine', from: kOwnId)],
      ),
      reportsOn: true,
    );
    await tester.longPress(find.text('mine'));
    await tester.pumpAndSettle();
    expect(find.text('Report message'), findsNothing);
  });

  testWidgets('plaintext group: reports the message without a payload', (
    tester,
  ) async {
    await pumpThread(
      tester,
      GroupThread(group: aGroup(), items: [textItem(msgId, 'buy now')]),
      reportsOn: true,
    );
    await tester.longPress(find.text('buy now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report message'));
    await tester.pumpAndSettle();
    expect(findReportSheet("Ada's message"), findsOneWidget);
    await tester.ensureVisible(find.text('Something else'));
    await tester.tap(find.text('Something else'));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('report-reason-11')));
    await tester.tap(find.byKey(const ValueKey('report-reason-11')));
    await tester.pump();
    await tester.ensureVisible(find.text('Send report'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();
    final r = reports.single;
    expect(r.targetType, mpb.ReportTargetType.REPORT_TARGET_TYPE_GROUP_MESSAGE);
    expect(r.targetId, '$kGroupId:$msgId');
    expect(r.hasMessagePayload(), isFalse);
  });

  testWidgets('encrypted group without a local copy: nothing is sent', (
    tester,
  ) async {
    await pumpThread(
      tester,
      GroupThread(
        group: aGroup(encrypted: true),
        items: [textItem(msgId, 'secret')],
      ),
      reportsOn: true,
    );
    await tester.longPress(find.text('secret'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report message'));
    await tester.pumpAndSettle();
    expect(find.text(kReportUnavailableText), findsOneWidget);
    expect(reports, isEmpty);
  });

  testWidgets('encrypted group: the exact local bytes go with the report', (
    tester,
  ) async {
    chats
      ..payload = Uint8List.fromList([1, 2, 3])
      ..payloadEdits = [
        DisclosedEdit('ab12' * 8, Uint8List.fromList([4, 5])),
      ];
    await pumpThread(
      tester,
      GroupThread(
        group: aGroup(encrypted: true),
        items: [textItem(msgId, 'secret')],
      ),
      reportsOn: true,
    );
    await tester.longPress(find.text('secret'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report message'));
    await tester.pumpAndSettle();
    expect(find.textContaining(kReportEncryptedDetail), findsOneWidget);
    await tester.ensureVisible(find.text('Something else'));
    await tester.tap(find.text('Something else'));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('report-reason-11')));
    await tester.tap(find.byKey(const ValueKey('report-reason-11')));
    await tester.pump();
    await tester.ensureVisible(find.text('Send report'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();
    expect(reports.single.messagePayload, [1, 2, 3]);
    final edit = reports.single.messageEdits.single;
    expect(edit.messageId, 'ab12' * 8);
    expect(edit.payload, [4, 5]);
  });

  testWidgets('content of a type this app does not know asks for an update', (
    tester,
  ) async {
    await pumpThread(
      tester,
      GroupThread(
        group: aGroup(encrypted: true),
        items: [
          GroupThreadItem(
            message: textItem(msgId, '').message,
            kind: GroupItemKind.needsUpdate,
          ),
        ],
      ),
      reportsOn: true,
    );
    expect(find.text(kMessageNeedsUpdateText), findsOneWidget);
  });

  testWidgets('a message moderators removed says so', (tester) async {
    await pumpThread(
      tester,
      GroupThread(
        group: aGroup(),
        items: [
          GroupThreadItem(
            message: pb.GroupMessage(
              id: msgId,
              senderId: 'u-sam',
              unsent: true,
              removed: true,
              createdAt: Timestamp.fromDateTime(DateTime.now()),
            ),
            kind: GroupItemKind.unsent,
          ),
        ],
      ),
      reportsOn: true,
    );
    expect(find.text(kGroupMessageRemoved), findsOneWidget);
    expect(find.text(kGroupMessageUnsent), findsNothing);
  });
}
