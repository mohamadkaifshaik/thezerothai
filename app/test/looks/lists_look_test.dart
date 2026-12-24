import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/fixtures/posts_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/lists_tablet_rig.dart';

// How the Lists pages look, and the question asked before a member goes.

const _list = '/lists/$kRigListId';
const _theirLists = '/u/$kRigOwnerId/lists';

pb.ListInfo _theirs(String id, String name, String about, int people) =>
    pb.ListInfo(
      listId: id,
      name: name,
      description: about,
      memberCount: people,
      owner: common.AuthorSnapshot(
        userId: kRigOwnerId,
        handle: 'olivia',
        displayName: 'Olivia Rao',
      ),
    );

void main() {
  setUpAll(loadScreenFonts);

  Future<void> open(
    WidgetTester tester,
    ScreenLook look, {
    List<String> push = const [],
    Object? theirsError,
  }) async {
    final rig = ListsTabletRig()
      ..server.viewerOwnsList = true
      ..server.theirs = [
        _theirs('79', 'Early Walkers', 'People who post routes before 7 AM', 18)
          ..followerCount = 240,
        _theirs(
            '80',
            'Birds of Bengaluru',
            'Kites, kingfishers and the occasional owl',
            31,
          )
          ..followerCount = 1100
          ..followedByViewer = true,
      ]
      ..server.theirsError = theirsError;
    if (theirsError != null) {
      when(
        () => rig.graphRepository.profileRelationshipFor(kRigOwnerId),
      ).thenAnswer(
        (_) async => ProfileRelationship(
          relationship: graph.Relationship(userId: kRigOwnerId),
          followedBy: false,
        ),
      );
    }
    await rig.pump(
      tester,
      push: push,
      extraFlags: {
        if (push.contains(_theirLists)) ...['list_follows', 'graph'],
      },
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      textDirection: look.direction,
    );
  }

  pictureScreen('lists', open, looks: [...kScreenLooks, kPhoneLargeText]);
  pictureScreen(
    'user_lists',
    (tester, look) => open(tester, look, push: [_theirLists]),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen('user_lists_protected', (tester, look) async {
    await open(
      tester,
      look,
      push: [_theirLists],
      theirsError: serverError(
        connect.Code.permissionDenied,
        common.ErrorReason.ERROR_REASON_PROTECTED_ACCOUNT,
      ),
    );
    expect(find.text('Follow'), findsOneWidget);
  }, looks: kOverlayLooks);
  pictureScreen('list', (tester, look) => open(tester, look, push: [_list]));
  // Opened from the List, as in the app: that is how the page knows the owner.
  pictureScreen(
    'list_members',
    (tester, look) => open(tester, look, push: [_list, '$_list/members']),
  );
  pictureScreen('list_member_remove', (tester, look) async {
    await open(tester, look, push: [_list, '$_list/members']);
    await tester.tap(find.text('Remove').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Remove @'), findsOneWidget);
  }, looks: kOverlayLooks);
}
