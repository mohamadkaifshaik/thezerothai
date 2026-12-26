import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart'
    as communities;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/fixtures/posts_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/lists_tablet_rig.dart';

// How the Lists pages look.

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

pb.ListInfo _of(
  String name,
  String about,
  pb.ListTopic topic, {
  String? by,
  int people = 20,
  int followers = 0,
  bool isPrivate = false,
  bool following = false,
}) => pb.ListInfo(
  listId: name,
  name: name,
  description: about,
  topic: topic,
  memberCount: people,
  followerCount: followers,
  isPrivate: isPrivate,
  followedByViewer: following,
  owner: common.AuthorSnapshot(
    userId: by == null ? kRigViewerId : 'u-$by',
    handle: by == null ? 'alice' : by.toLowerCase(),
    displayName: by ?? 'Alice A',
  ),
);

final _discover = [
  _of(
    'Street food map',
    'One good plate per lane',
    pb.ListTopic.LIST_TOPIC_FOOD,
    by: 'Dev',
    followers: 2300,
  ),
  _of(
    'Birds of Bengaluru',
    'Kites, kingfishers and the occasional owl',
    pb.ListTopic.LIST_TOPIC_OUTDOORS,
    by: 'Ananya',
    followers: 1100,
    following: true,
  ),
  _of(
    'Night city',
    'Photos after ten',
    pb.ListTopic.LIST_TOPIC_CITY,
    by: 'Nikhil',
    followers: 870,
  ),
  _of(
    'City on two wheels',
    'Routes, repairs, chai stops',
    pb.ListTopic.LIST_TOPIC_SPORTS,
    by: 'Rahul',
    followers: 640,
    following: true,
  ),
  _of(
    'Quiet corners',
    'Where to read in peace',
    pb.ListTopic.LIST_TOPIC_READING,
    by: 'Tara',
    followers: 410,
  ),
];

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
      when(() => rig.graphRepository.profileRelationshipFor(kRigOwnerId))
          .thenAnswer(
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

  /// Lists as someone who uses them: tabs on Home, three of their own, two
  /// they follow and some to discover.
  Future<ListsTabletRig> openMine(
    WidgetTester tester,
    ScreenLook look, {
    List<String> push = const [],
  }) async {
    const mine = common.HomeTabKind.HOME_TAB_KIND_LIST;
    final rig = ListsTabletRig()
      ..server.own = [
        _of(
          'Early Walkers',
          'People who post routes before 7 AM',
          pb.ListTopic.LIST_TOPIC_OUTDOORS,
          people: 18,
        ),
        _of(
          'Friends',
          '',
          pb.ListTopic.LIST_TOPIC_UNSPECIFIED,
          people: 12,
          isPrivate: true,
        ),
        _of(
          'Ink and paper',
          'Where I get my drawing news',
          pb.ListTopic.LIST_TOPIC_READING,
          people: 31,
        ),
      ]
      ..server.followed = [_discover[1], _discover[3]]
      ..server.popular = _discover
      ..server.joined = [
        communities.Community(
          communityId: 'c1',
          name: 'Sunday Sketchers',
          memberCount: Int64(412),
        ),
        communities.Community(
          communityId: 'c2',
          name: 'Lake runners',
          memberCount: Int64(1260),
        ),
      ];
    rig.server.tabs.adoptFromMe([
      common.HomeTab(kind: mine, id: 'Early Walkers'),
      common.HomeTab(
        kind: common.HomeTabKind.HOME_TAB_KIND_COMMUNITY,
        id: 'c1',
        title: 'Sunday Sketchers',
      ),
    ], epoch: rig.server.epoch.value);
    await rig.pump(
      tester,
      push: push,
      extraFlags: {'list_follows', 'communities'},
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      textDirection: look.direction,
    );
    return rig;
  }

  pictureScreen('lists', openMine, looks: [...kScreenLooks, kPhoneLargeText]);
  pictureScreen(
    'lists_discover',
    (tester, look) => openMine(tester, look, push: ['/lists/discover']),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen('lists_pin', (tester, look) async {
    await openMine(tester, look);
    await tester.tap(find.byTooltip('Pin to Home'));
    await tester.pumpAndSettle();
    expect(find.text('Lake runners'), findsOneWidget);
  }, looks: kOverlayLooks);
  pictureScreen('lists_edit', (tester, look) async {
    await openMine(tester, look);
    await tester.tap(find.byTooltip('Options for Early Walkers'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit list'));
    await tester.pumpAndSettle();
    expect(find.text('Topic (optional)'), findsOneWidget);
  }, looks: kOverlayLooks);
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
  pictureScreen(
    'list',
    (tester, look) => open(tester, look, push: [_list]),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen('list_empty', (tester, look) async {
    final rig = ListsTabletRig()
      ..server.viewerOwnsList = true
      ..server.members = [];
    await rig.pump(
      tester,
      push: [_list],
      width: look.width,
      height: look.height,
      brightness: look.brightness,
    );
    expect(find.text('Add people'), findsOneWidget);
  }, looks: kOverlayLooks);
  // Opened from the List, as in the app: that is how the page knows the owner.
  pictureScreen(
    'list_members',
    (tester, look) => open(tester, look, push: [_list, '$_list/members']),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen('list_member_removed', (tester, look) async {
    await open(tester, look, push: [_list, '$_list/members']);
    await tester.tap(find.byTooltip('Options for @noah'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from this list'));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
  }, looks: kOverlayLooks);
}
