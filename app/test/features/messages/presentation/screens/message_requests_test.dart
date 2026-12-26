import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/messages/presentation/widgets/request_row.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fixtures/messages_tablet_fixtures.dart';
import '../../../../support/rigs/messaging_flow_rig.dart';

/// Message requests and the first message: each says what you share.
void main() {
  graph.CommonGround inReaders(String userId) => graph.CommonGround(
    userId: userId,
    community: graph.CommonCommunity(communityId: '1', name: 'Quiet Readers'),
  );

  Future<MessagingFlowRig> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    String location = AppRouter.messageRequestsPath,
    List<graph.CommonGround> share = const [],
  }) async {
    final server = tabletServer(now: DateTime.now().toUtc())
      ..commonGround.addAll(share);
    final rig = MessagingFlowRig(server: server, flags: kMessagesTabletFlags);
    await rig.pump(tester, size: size, hoisted: true, location: location);
    await tester.pumpAndSettle();
    return rig;
  }

  testWidgets('a request says what you share, with both answers', (
    tester,
  ) async {
    await open(tester, share: [inReaders('u-rex')]);
    final row = conversationRow(kRequestId);
    expect(
      find.descendant(
        of: row,
        matching: find.text('In Quiet Readers with you'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.text('Accept')),
      findsOneWidget,
    );
    expect(find.text('Delete'), findsNWidgets(2));
    expect(find.text(kRequestsUnseenText), findsOneWidget);
  });

  testWidgets('Accept moves it to the inbox and offers to open it', (
    tester,
  ) async {
    final rig = await open(tester);
    final row = conversationRow(kRequestId);
    await tester.tap(find.descendant(of: row, matching: find.text('Accept')));
    await tester.pumpAndSettle();
    expect(row, findsNothing);
    expect(
      rig.server.conversations[kRequestId]!.state,
      ConversationState.CONVERSATION_STATE_ACCEPTED,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(rig.path, AppRouter.messagePath(kRequestId));
  });

  testWidgets('Delete asks first; Cancel keeps it', (tester) async {
    final rig = await open(tester);
    final row = conversationRow(kRequestId);
    final delete = find.descendant(of: row, matching: find.text('Delete'));
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(find.text('Delete this request?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(row, findsOneWidget);

    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(row, findsNothing);
    expect(rig.server.conversations, isNot(contains(kRequestId)));
    expect(find.text('Request deleted'), findsOneWidget);
  });

  testWidgets('beside the open chat the rows have no answers of their own', (
    tester,
  ) async {
    await open(tester, size: const Size(1440, 900));
    expect(find.byType(RequestRow), findsNWidgets(2));
    expect(find.text('Accept'), findsNothing);
  });

  testWidgets('the request itself says it under the name', (tester) async {
    await open(
      tester,
      location: AppRouter.messagePath(kRequestId),
      share: [inReaders('u-rex')],
    );
    expect(find.textContaining(', in Quiet Readers with you'), findsOneWidget);
    expect(find.text('View profile'), findsOneWidget);
    expect(find.text('Accept'), findsOneWidget);
  });

  testWidgets('the first message: who it goes to and what you share', (
    tester,
  ) async {
    final rig = await open(
      tester,
      location: AppRouter.messagesPath,
      share: [inReaders('u-new')],
    );
    rig.appRouter.router.push(
      AppRouter.messageDraftPath,
      extra: common.AuthorSnapshot(
        userId: 'u-new',
        handle: 'ananya',
        displayName: 'Ananya Rao',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Say hello to Ananya'), findsOneWidget);
    expect(
      find.text(
        'In Quiet Readers with you. Unless you follow each other, your first message arrives as a '
        'request.',
      ),
      findsOneWidget,
    );
  });
}
