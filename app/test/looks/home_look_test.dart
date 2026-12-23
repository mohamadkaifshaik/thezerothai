import 'package:dzeroth/features/beacons/presentation/bloc/plans_session.dart';
import 'package:dzeroth/features/engagement/data/bookmarks_repository.dart';
import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/bookmarks_cubit.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/home/presentation/home_screen.dart';
import 'package:dzeroth/features/lists/data/home_tabs_repository.dart';
import 'package:dzeroth/features/lists/data/lists_repository.dart';
import 'package:dzeroth/features/lists/domain/home_tab_entry.dart';
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_opt_in_cubit.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/presentation/drafts/pending_posts_cubit.dart';
import 'package:dzeroth/features/timeline/data/timeline_repository.dart';
import 'package:dzeroth/features/timeline/data/timeline_store.dart';
import 'package:dzeroth/features/timeline/domain/feed_key.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pbenum.dart';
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
import '../support/fixtures/timeline_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/context_pane_rig.dart';

// Home, with pinned tabs and as one feed.

class _MockNotifications extends Mock implements NotificationsRepository {}

class _MockTabs extends Mock implements HomeTabsRepository {}

class _MockBookmarks extends Mock implements BookmarksRepository {}

class _MockEngagement extends Mock implements EngagementRepository {}

class _MockLists extends Mock implements ListsRepository {}

TimelineEntry _post(int n, String handle, String name, String text) {
  final entry = postEntry(n, authorId: 'u-$handle', text: text);
  final view = entry.postView!;
  // Years old, so its age is always printed as the same date.
  view.post.createdAt = ts.Timestamp.fromDateTime(DateTime(2020, 3, 14, 9, n));
  view.post.author
    ..handle = handle
    ..displayName = name;
  return entry;
}

Future<void> _open(
  WidgetTester tester,
  ScreenLook look, {
  required bool pinned,
  bool beside = false,
}) async {
  const feed = FeedKey.home();
  final timeline = MockTimelineRepository();
  final posts = MockPostsRepository();
  when(() => timeline.sinceRefresh(feed)).thenReturn(null);
  when(() => timeline.sinceRefreshAttempt(feed)).thenReturn(null);
  when(() => timeline.rateLimitedFor()).thenReturn(null);
  when(() => posts.removedPosts).thenAnswer((_) => const Stream.empty());
  final known = [
    _post(
      3,
      'ananya',
      'Ananya Rao',
      'Anyone up for a sunrise walk this Sunday? Easy pace, coffee after.',
    ),
    _post(
      2,
      'vik',
      'Vikram Shetty',
      'New route for the Thursday group. Flat, shaded and no traffic after '
          'the second signal.',
    ),
    _post(1, 'priyas', 'Priya Suresh', 'Finished the corner table at last.'),
  ];
  when(() => timeline.cached(feed)).thenAnswer(
    (_) async =>
        TimelineSnapshot(entries: known, sinceToken: 's', olderPageToken: ''),
  );
  when(() => timeline.refresh(feed)).thenAnswer(
    (_) async => TimelineSnapshot(
      entries: [
        _post(5, 'devshah', 'Dev Shah', 'The dosa place now opens at seven.'),
        _post(4, 'meeraj', 'Meera Joshi', 'Pens that survive the monsoon.'),
        ...known,
      ],
      sinceToken: 's2',
      olderPageToken: '',
    ),
  );
  final tabs = _MockTabs();
  when(() => tabs.tabs).thenReturn([
    if (pinned) ...const [
      HomeTabEntry(kind: HomeTabKind.list, id: 'L1', title: 'Sunday Sketchers'),
      HomeTabEntry(kind: HomeTabKind.list, id: 'L2', title: 'Runners'),
    ],
  ]);
  when(() => tabs.changes).thenAnswer((_) => const Stream.empty());
  when(() => tabs.saving).thenReturn(false);
  when(() => tabs.writeUnavailable).thenReturn(false);
  when(() => tabs.isFull).thenReturn(false);
  when(() => tabs.needsLabel(any())).thenReturn(false);
  when(() => tabs.labelFor(any()))
      .thenAnswer((i) => (i.positionalArguments.first as HomeTabEntry).title);
  final notifications = _MockNotifications();
  when(() => notifications.enabled).thenReturn(true);
  final pending = PendingPostsCubit();
  addTearDown(pending.close);
  final push = PushCubit(
    messaging: FakePushMessaging(supported: false),
    repository: notifications,
  );
  addTearDown(push.close);
  final optIn = PushOptInCubit(store: FakePushOptInStore(), push: push);
  addTearDown(optIn.close);
  final engagement = EngagementCubit(repository: _MockEngagement());
  addTearDown(engagement.close);
  final saved = _MockBookmarks();
  when(() => saved.events).thenAnswer((_) => const Stream.empty());
  final bookmarks = BookmarksCubit(repository: saved, viewRoute: '/home');
  addTearDown(bookmarks.close);
  // The side column: two plans far ahead of the real clock, and the trends.
  final server = FakeBeaconsServer();
  if (beside) {
    server.mine.addAll([
      beaconView(
        startAt: DateTime(2099, 12, 26, 7),
        id: 'b1',
        title: 'Doubles, all levels',
      )..viewer.participantState =
          ParticipantState.PARTICIPANT_STATE_ACCEPTED,
      beaconView(
        startAt: DateTime(2099, 12, 27, 6, 30),
        id: 'b2',
        title: 'Weekend loop around Ulsoor Lake',
        organiserName: 'Rahul Nair',
      )..viewer.participantState =
          ParticipantState.PARTICIPANT_STATE_REQUESTED,
    ]);
  }
  final plans = PlansSession(repository: server);
  addTearDown(plans.dispose);
  await ContextPaneRig().pump(
    tester,
    width: look.width,
    height: look.height,
    brightness: look.brightness,
    textScale: look.textScale,
    unreadAlerts: 3,
    unreadMessages: 2,
    flags: {
      if (beside) ...const {'trends', 'graph', 'follow_suggestions'},
      'posts',
      'search',
      'beacons',
      'notifications',
      'messaging',
      'lists',
      'communities',
      'bookmarks',
      'engagement',
    },
    page: (_) => const HomeScreen(),
    wrap: (app) => MultiRepositoryProvider(
      providers: [
        RepositoryProvider<TimelineRepository>.value(value: timeline),
        RepositoryProvider<PostsRepository>.value(value: posts),
        RepositoryProvider<HomeTabsRepository>.value(value: tabs),
        RepositoryProvider<ListsRepository>.value(value: _MockLists()),
        RepositoryProvider<PlansSession>.value(value: plans),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider<EngagementCubit>.value(value: engagement),
          BlocProvider<BookmarksCubit>.value(value: bookmarks),
          BlocProvider<PendingPostsCubit>.value(value: pending),
          BlocProvider<PushCubit>.value(value: push),
          BlocProvider<PushOptInCubit>.value(value: optIn),
        ],
        child: app,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    registerFallbackValue(const HomeTabEntry(kind: HomeTabKind.list, id: 'L1'));
    await loadScreenFonts();
  });

  pictureScreen(
    'home',
    (tester, look) => _open(tester, look, pinned: true),
    looks: const [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen(
    'home_one_feed',
    (tester, look) => _open(tester, look, pinned: false),
    looks: const [kPhoneLight, kTabletLight],
  );
  pictureScreen(
    'home_beside',
    (tester, look) => _open(tester, look, pinned: true, beside: true),
    looks: const [
      ScreenLook('tablet_wide_light', Size(1024, 768), Brightness.light),
      ScreenLook('tablet_wide_dark', Size(1180, 820), Brightness.dark),
      ScreenLook('desktop_light', Size(1440, 900), Brightness.light),
    ],
  );
}
