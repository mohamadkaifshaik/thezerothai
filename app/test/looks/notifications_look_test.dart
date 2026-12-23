import 'package:dzeroth/app/session_wiring.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/follow_requests_screen.dart';
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_opt_in_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/notifications_screen.dart';
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/fakes/fake_push_messaging.dart';
import '../support/fakes/fake_push_opt_in_store.dart';
import '../support/fixtures/notifications_fixtures.dart';
import '../support/fixtures/suggestions_fixtures.dart';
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
    when(() => graph.followRequestsUnavailable).thenReturn(false);
    when(() => graph.cached(any())).thenReturn(null);
    when(() => graph.relationshipsFor(any())).thenAnswer((_) async => {});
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
    // Ages in the middle of their unit, so a slow run reads the same.
    final list = snapshotOfNotifs([
      notif(
        'a',
        minutesAgo: 90,
        type: NotificationType.NOTIFICATION_TYPE_LIKE,
        postId: '1',
        actorCount: 2,
      ),
      notif(
        'b',
        minutesAgo: 210,
        type: NotificationType.NOTIFICATION_TYPE_FOLLOW,
        actorId: 'u3',
        handle: 'sana',
      ),
      notif(
        'c',
        minutesAgo: 330,
        type: NotificationType.NOTIFICATION_TYPE_MENTION,
        actorId: 'u4',
        handle: 'kabir',
        displayName: 'Kabir',
        postId: '2',
      ),
    ]);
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
      flags: const {...kContextPaneFlags, 'private_accounts', 'beacons'},
      pendingFollowRequests: 3,
      isProtected: true,
      page: (path) => path == '/notifications'
          ? const NotificationsScreen()
          : const FollowRequestsScreen(),
      wrap: (app) => MultiRepositoryProvider(
        providers: [
          RepositoryProvider<NotificationsRepository>.value(value: repo),
          RepositoryProvider<GraphRepository>.value(value: graph),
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
  );
  pictureScreen(
    'follow_requests',
    (tester, look) => open(tester, look, '/follow-requests'),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
}
