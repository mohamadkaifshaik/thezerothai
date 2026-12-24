import 'package:dzeroth/app/session_wiring.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/follow_requests_screen.dart';
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_opt_in_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/notifications_screen.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pbenum.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart';
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pb.dart'
    as pb;
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' show Post, PostView;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../support/fakes/fake_beacons_server.dart';
import '../support/fakes/fake_push_messaging.dart';
import '../support/fakes/fake_push_opt_in_store.dart';
import '../support/fixtures/beacons_fixtures.dart';
import '../support/fixtures/notifications_fixtures.dart';
import '../support/fixtures/suggestions_fixtures.dart';
import '../support/fixtures/timeline_fixtures.dart' show MockPostsRepository;
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/context_pane_rig.dart';

// How Notifications and Follow requests look.

class _MockNotifications extends Mock implements NotificationsRepository {}

class _MockGraph extends Mock implements GraphRepository {}

void main() {
  setUpAll(loadScreenFonts);

  Future<void> open(
    WidgetTester tester,
    ScreenLook look,
    String location,
  ) async {
    final graph = _MockGraph();
    when(() => graph.commonGround(any(), hosting: any(named: 'hosting')))
        .thenAnswer(
          (_) async => [
            CommonGround(
              userId: 'r1',
              followedBy: [
                common.AuthorSnapshot(userId: 'a', displayName: 'Ananya'),
                common.AuthorSnapshot(userId: 'm', displayName: 'Meera'),
              ],
              followedByCount: 2,
            ),
            CommonGround(
              userId: 'r3',
              community: CommonCommunity(
                communityId: '1',
                name: 'Quiet Readers',
              ),
            ),
          ],
        );
    when(() => graph.followRequestsUnavailable).thenReturn(false);
    when(() => graph.cached(any())).thenReturn(null);
    when(() => graph.relationshipsFor(any()))
        .thenAnswer((_) async => {'sana': Relationship()});
    when(
      () => graph.listFollowRequests(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer(
      (_) async => GraphPage(
        items: [for (var i = 1; i <= 3; i++) suggestedUser(i, userId: 'r$i')],
        nextPageToken: '',
      ),
    );
    final repo = _MockNotifications();
    when(() => repo.enabled).thenReturn(true);
    when(() => repo.sinceRefresh).thenReturn(null);
    when(() => repo.sinceRefreshAttempt).thenReturn(null);
    when(() => repo.rateLimitedFor()).thenReturn(null);
    when(() => repo.markSeen(any())).thenAnswer((_) async => kNotifBase);
    pb.Notification at(DateTime time, pb.Notification n) =>
        n..createdAt = ts.Timestamp.fromDateTime(time.toUtc());
    const like = NotificationType.NOTIFICATION_TYPE_LIKE;
    const asks = NotificationType.NOTIFICATION_TYPE_FOLLOW_REQUEST;
    final list = snapshotOfNotifs(seenAt: DateTime(2026, 9, 16, 9).toUtc(), [
      at(
        DateTime(2026, 9, 16, 11, 40),
        notif(
          'join',
          type: NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST,
          actorId: 'arjun',
          handle: 'arjund',
          displayName: 'Arjun Das',
          beaconId: kBeaconIdA,
        ),
      ),
      at(
        DateTime(2026, 9, 16, 11),
        notif(
            'moved',
            type: NotificationType.NOTIFICATION_TYPE_BEACON_UPDATED,
            beaconId: kBeaconIdB,
          )
          ..previousStartAt = ts.Timestamp.fromDateTime(
            DateTime(2026, 9, 16, 17).toUtc(),
          )
          ..startAt = ts.Timestamp.fromDateTime(
            DateTime(2026, 9, 16, 17, 30).toUtc(),
          ),
      ),
      for (final (i, name) in [
        'Leela Thomas',
        'Nikhil Bose',
        'Sana Ali',
      ].indexed)
        at(
          DateTime(2026, 9, 16, 10, -i),
          notif(
            'ask$i',
            type: asks,
            actorId: 'ask$i',
            handle: 'ask$i',
            displayName: name,
          ),
        ),
      at(
        DateTime(2026, 9, 16, 8, 30),
        notif(
            'like',
            type: like,
            postId: '1',
            actorCount: 5,
            displayName: 'Rahul Nair',
          )
          ..actors.addAll([
            for (final name in ['Rahul Nair', 'Meera Joshi'])
              common.AuthorSnapshot(
                userId: name,
                handle: name,
                displayName: name,
              ),
          ]),
      ),
      at(
        DateTime(2026, 9, 14, 18),
        notif(
          'reply',
          type: NotificationType.NOTIFICATION_TYPE_REPLY,
          actorId: 'tara',
          displayName: 'Tara Iyer',
          postId: '2',
        ),
      ),
      at(
        DateTime(2026, 9, 14, 12),
        notif('follow', actorId: 'sana', displayName: 'Sana Ali'),
      ),
      at(
        DateTime(2026, 9, 13, 12),
        notif(
          'mention',
          type: NotificationType.NOTIFICATION_TYPE_MENTION,
          actorId: 'priya',
          displayName: 'Priya Suresh',
          postId: '3',
        ),
      ),
      at(
        DateTime(2026, 9, 1, 12),
        notif(
          'repost',
          type: NotificationType.NOTIFICATION_TYPE_REPOST,
          actorId: 'dev',
          displayName: 'Dev Shah',
          postId: '4',
        ),
      ),
    ]);
    final posts = MockPostsRepository();
    for (final (id, text) in const [
      ('1', 'Finished the corner table at last.'),
      ('2', 'The cart by the library is there from six.'),
      ('3', 'Ask @ira, who knows every bench in Cubbon.'),
      ('4', 'Pens that survive the monsoon'),
    ]) {
      when(() => posts.getPost(id)).thenAnswer(
        (_) async => PostView(
          post: Post(postId: id, text: text),
        ),
      );
    }
    final plans = FakeBeaconsServer()
      ..mine.addAll([
        beaconView(
          startAt: DateTime(2026, 9, 17, 18),
          title: 'Quiet study hour',
          activity: BeaconActivity.BEACON_ACTIVITY_STUDY,
          canManage: true,
        ),
        beaconView(
            id: kBeaconIdB,
            startAt: DateTime(2026, 9, 16, 17, 30),
            title: 'Filter coffee and sketching',
          )
          ..viewer.participantState =
              ParticipantState.PARTICIPANT_STATE_ACCEPTED,
      ])
      ..requests[kBeaconIdA] = [
        participant(userId: 'arjun', note: 'Happy to sit quietly in a corner.'),
      ];
    when(() => repo.cached()).thenAnswer((_) async => list);
    when(() => repo.refresh()).thenAnswer((_) async => list);
    final push = PushCubit(
      messaging: FakePushMessaging(supported: false),
      repository: repo,
    );
    addTearDown(push.close);
    final optIn = PushOptInCubit(store: FakePushOptInStore(), push: push);
    addTearDown(optIn.close);
    await optIn.load('uid-a');
    await ContextPaneRig().pump(
      tester,
      location: location,
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      flags: const {
        ...kContextPaneFlags,
        'private_accounts',
        'beacons',
        'notification_prefs',
      },
      pendingFollowRequests: 3,
      isProtected: true,
      page: (path) => path == '/notifications'
          ? NotificationsScreen(clock: () => DateTime(2026, 9, 16, 12))
          : const FollowRequestsScreen(),
      wrap: (app) => MultiRepositoryProvider(
        providers: [
          RepositoryProvider<NotificationsRepository>.value(value: repo),
          RepositoryProvider<GraphRepository>.value(value: graph),
          RepositoryProvider<PostsRepository>.value(value: posts),
          RepositoryProvider<BeaconsRepository>.value(value: plans),
          RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<PushCubit>.value(value: push),
            BlocProvider<PushOptInCubit>.value(value: optIn),
          ],
          child: app,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  pictureScreen(
    'notifications',
    (tester, look) => open(tester, look, '/notifications'),
    looks: [
      ...kScreenLooks,
      const ScreenLook('tablet_wide_light', Size(1024, 768), Brightness.light),
      kPhoneLargeText,
    ],
  );
  pictureScreen(
    'follow_requests',
    (tester, look) => open(tester, look, '/follow-requests'),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
}
