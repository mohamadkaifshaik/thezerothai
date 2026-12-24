import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pbenum.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' show Post, PostView;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../support/fakes/fake_beacons_server.dart';
import '../support/fixtures/beacons_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/communities_tablet_rig.dart';

// How the Communities pages look.

const _community = '/communities/$kRigCommunityId';

final _now = DateTime(2099, 6, 5, 12);

ts.Timestamp _ago({int days = 0, int hours = 0, int minutes = 0}) =>
    ts.Timestamp.fromDateTime(
      _now
          .subtract(Duration(days: days, hours: hours, minutes: minutes))
          .toUtc(),
    );

graph.UserListItem _person(
  String id,
  String handle,
  String name, {
  int days = 30,
}) => FakeCommunitiesServer.person(id, handle, name)..since = _ago(days: days);

/// Manage of a private community that approves posts, with something on every
/// tab, as the moderator Mo sees it.
Future<void> _openManage(
  WidgetTester tester,
  ScreenLook look,
  String location,
) async {
  final meera = _person('o1', 'meeraj', 'Meera Joshi').user;
  final mo = _person('m1', 'mo', 'Mo').user;
  final rig = CommunitiesTabletRig()..now = _now;
  rig.server
    ..viewerRole = CommunityRole.COMMUNITY_ROLE_MODERATOR
    ..requests = [
      for (final (i, (handle, name)) in const [
        ('leela', 'Leela Thomas'),
        ('arjun', 'Arjun Das'),
      ].indexed)
        CommunityMember(
          user: _person('r$i', handle, name)..since = _ago(hours: 2 + i),
          role: CommunityRole.COMMUNITY_ROLE_REQUESTED,
        ),
    ]
    ..pending = [
      PendingCommunityPost(
        postId: '901',
        author: _person('n1', 'leela', 'Leela Thomas').user,
        text: 'First hand that looks like a hand. Progress!',
        mediaCount: 1,
        createdAt: _ago(hours: 4),
      ),
      PendingCommunityPost(
        postId: '902',
        author: _person('n2', 'sana', 'Sana Ali').user,
        text: 'Is there a materials list for beginners somewhere?',
        createdAt: _ago(hours: 1),
      ),
    ]
    ..hidden = [
      HiddenCommunityPost(
        postId: '903',
        hiddenAt: _ago(hours: 3),
        hiddenBy: meera,
        reason: 'Rule 2, Stay on topic',
      ),
      HiddenCommunityPost(
        postId: '904',
        isReply: true,
        hiddenAt: _ago(days: 2),
        hiddenBy: mo,
        reason: 'Rule 1, Be kind',
      ),
    ]
    ..logEntries = [
      for (final (i, (action, hours, reason, target)) in [
        (
          ModerationLogAction.MODERATION_LOG_ACTION_HIDE,
          3,
          'Rule 2, Stay on topic',
          null,
        ),
        (ModerationLogAction.MODERATION_LOG_ACTION_APPROVE_POST, 4, '', null),
        (
          ModerationLogAction.MODERATION_LOG_ACTION_BAN,
          18,
          'Spam',
          _person('b1', 'freepens4u', 'Free Pens').user,
        ),
        (ModerationLogAction.MODERATION_LOG_ACTION_MAKE_MODERATOR, 25, '', mo),
        (ModerationLogAction.MODERATION_LOG_ACTION_PIN, 26, '', null),
        (ModerationLogAction.MODERATION_LOG_ACTION_EDIT, 400, '', null),
      ].indexed)
        ModerationLogEntry(
          seq: Int64(9 - i),
          at: _ago(hours: hours),
          action: action,
          actor: i == 1 ? mo : meera,
          target: target,
          postId: i == 0 ? '903' : null,
          reason: reason,
        ),
    ];
  for (final (id, handle, name, text) in const [
    (
      '903',
      'dev',
      'Dev Shah',
      'Selling two lightly used boards, message me for the price.',
    ),
    ('904', 'nikb', 'Nikhil Bose', "That isn't how the Sicilian works at all."),
  ]) {
    when(() => rig.posts.getPost(id)).thenAnswer(
      (_) async => PostView(
        post: Post(
          postId: id,
          author: _person(id, handle, name).user,
          text: text,
        ),
      ),
    );
  }
  await rig.pump(
    tester,
    location: location,
    width: look.width,
    height: look.height,
    brightness: look.brightness,
    textScale: look.textScale,
    textDirection: look.direction,
    flags: {...kCommunitiesTabletFlags, 'community_member_search'},
  );
}

/// Three the viewer is in, with news, then some to join.
List<Community> _directory() => [
  for (final (id, name, members, posts, plans, category, joined, private)
      in const [
        (kRigCommunityId, 'Chess club', 3100, 6, 2, 'LEARNING', true, false),
        ('81', 'Sunday Shuttlers', 412, 0, 4, 'SPORTS', true, false),
        ('82', 'Bengaluru Film Photographers', 1900, 0, 0, 'ART', true, false),
        ('83', 'Filter Coffee Society', 3100, 0, 4, 'FOOD', false, false),
        ('84', 'Turf Football South', 860, 0, 1, 'SPORTS', false, false),
        ('85', 'Flat 12 Board Games', 85, 0, 0, 'GAMING', false, true),
        ('86', 'Lakeside Readers', 240, 0, 0, 'LEARNING', false, false),
      ])
    Community(
      communityId: id,
      name: name,
      memberCount: Int64(members),
      newPostCount: posts,
      plansThisWeek: plans,
      category: CommunityCategory.values.firstWhere(
        (c) => c.name.endsWith('_$category'),
      ),
      viewerRole: joined
          ? CommunityRole.COMMUNITY_ROLE_MEMBER
          : CommunityRole.COMMUNITY_ROLE_NONE,
      visibility: private
          ? CommunityVisibility.COMMUNITY_VISIBILITY_PRIVATE
          : CommunityVisibility.COMMUNITY_VISIBILITY_PUBLIC,
    ),
];

void main() {
  setUpAll(loadScreenFonts);

  Future<void> open(
    WidgetTester tester,
    ScreenLook look, {
    String location = '/communities',
    CommunityRole role = CommunityRole.COMMUNITY_ROLE_MEMBER,
    bool plans = false,
    List<Community>? directory,
  }) async {
    final rig = CommunitiesTabletRig()..server.viewerRole = role;
    if (directory != null) rig.server.directory = directory;
    if (plans) {
      rig.beacons = FakeBeaconsServer()
        ..byCommunity[kRigCommunityId] = [
          for (final (i, title) in const [
            'Blitz evening at the library',
            'Endgames for beginners',
          ].indexed)
            beaconView(
              id: '9$i',
              startAt: DateTime(2099, 6, 5 + i, 18),
              title: title,
              venue: 'State Central Library',
              activity: BeaconActivity.BEACON_ACTIVITY_STUDY,
              openSpots: 5,
              accepted: 2 - i,
              communityId: kRigCommunityId,
            )..viewer.canRequest = true,
        ];
    }
    await rig.pump(
      tester,
      location: location,
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      textDirection: look.direction,
      flags: {...kCommunitiesTabletFlags, if (plans) 'beacons'},
    );
  }

  pictureScreen(
    'communities',
    (tester, look) => open(tester, look, plans: true, directory: _directory()),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen(
    'community',
    (tester, look) => open(tester, look, location: _community, plans: true),
  );
  pictureScreen('community_plans', (tester, look) async {
    await open(tester, look, location: _community, plans: true);
    await tester.tap(find.text('Plans, 2'));
    await tester.pumpAndSettle();
  });
  for (final (name, path) in const [
    ('community_requests', 'requests'),
    ('community_review', 'pending'),
    ('community_hidden', 'hidden-posts'),
    ('community_members', 'members'),
    ('community_log', 'moderation-log'),
  ]) {
    pictureScreen(
      name,
      (tester, look) => _openManage(tester, look, '$_community/$path'),
      looks: [
        ...kScreenLooks,
        if (path == 'members' || path == 'moderation-log') kPhoneLargeText,
      ],
    );
  }
  pictureScreen('community_new', (tester, look) async {
    await open(tester, look, location: '/communities/new');
    await tester.enterText(createFormField('Name'), 'Balcony Farmers');
    await tester.enterText(
      createFormField('Description'),
      'Tomatoes, herbs and too many chillies, grown above the city.',
    );
    await tester.tap(find.bySemanticsLabel('Category Food'));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  });
}
