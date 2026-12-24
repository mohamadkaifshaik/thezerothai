import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fixtures/messages_tablet_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/messaging_flow_rig.dart';

// How people who write to you for the first time look, and your first message.

graph.CommonGround _inReaders(String userId) => graph.CommonGround(
  userId: userId,
  community: graph.CommonCommunity(communityId: '1', name: 'Quiet Readers'),
);

void main() {
  setUpAll(loadScreenFonts);

  Future<MessagingFlowRig> open(
    WidgetTester tester,
    ScreenLook look, {
    String location = AppRouter.messageRequestsPath,
  }) async {
    // Years ago, so the rows show a date and read the same on any day.
    final server = tabletServer(now: DateTime.utc(2024, 3, 5, 12))
      ..commonGround.addAll([
        _inReaders('u-rex'),
        graph.CommonGround(
          userId: 'u-ria',
          plan: graph.CommonPlan(
            beaconId: '1',
            title: 'Study hour',
            asked: true,
          ),
        ),
        _inReaders('u-ananya'),
      ]);
    server.conversations[kRequestId]!.lastMessage = pb.MessagePreview(
      snippet:
          'Hi! Are you hosting the sketch meetup again? '
          'I would love to bring a friend.',
      createdAt: server.conversations[kRequestId]!.updatedAt,
    );
    final rig = MessagingFlowRig(server: server, flags: kMessagesTabletFlags);
    await rig.pump(
      tester,
      location: location,
      hoisted: true,
      size: Size(look.width, look.height),
      brightness: look.brightness,
      textScale: look.textScale,
      textDirection: look.direction,
    );
    await tester.pumpAndSettle();
    return rig;
  }

  pictureScreen(
    'message_requests',
    open,
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen('first_message', (tester, look) async {
    final rig = await open(tester, look, location: AppRouter.messagesPath);
    rig.appRouter.router.push(
      AppRouter.messageDraftPath,
      extra: common.AuthorSnapshot(
        userId: 'u-ananya',
        handle: 'ananya',
        displayName: 'Ananya Rao',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Say hello to Ananya Rao'), findsOneWidget);
  });
}
