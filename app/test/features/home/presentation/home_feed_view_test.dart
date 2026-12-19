import 'package:dzeroth/core/network/app_exception.dart';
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
import 'package:dzeroth/shared/widgets/post/card/timeline_gap_row.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/fakes/fake_push_messaging.dart';
import '../../../support/fakes/fake_push_opt_in_store.dart';
import '../../../support/fixtures/timeline_fixtures.dart';
import '../../../support/rigs/context_pane_rig.dart';

class _MockNotifications extends Mock implements NotificationsRepository {}

class _MockTabs extends Mock implements HomeTabsRepository {}

class _MockLists extends Mock implements ListsRepository {}

/// The Home Following feed as a person sees it on a phone, driven through
/// the real `TimelineFeedView` and `TimelineCubit` over a mocked
/// `TimelineRepository` (Home audit M6): the first load, a failed refresh,
/// the empty state, a short page that asks for the next one, and a gap.
void main() {
  const feed = FeedKey.home();
  const phone = Size(390, 844);
  late MockTimelineRepository timeline;
  late MockPostsRepository posts;
  late PendingPostsCubit pending;
  late PushCubit push;
  late PushOptInCubit optIn;
  late _MockTabs tabs;

  setUpAll(() {
    registerFallbackValue(const HomeTabEntry(kind: HomeTabKind.list, id: 'L1'));
    registerFallbackValue(feed);
  });

  setUp(() {
    timeline = MockTimelineRepository();
    posts = MockPostsRepository();
    pending = PendingPostsCubit();
    final notifications = _MockNotifications();
    when(() => notifications.enabled).thenReturn(true);
    push = PushCubit(
      messaging: FakePushMessaging(supported: false),
      repository: notifications,
    );
    optIn = PushOptInCubit(store: FakePushOptInStore(), push: push);
    tabs = _MockTabs();
    when(() => tabs.tabs).thenReturn(const []);
    when(() => tabs.changes).thenAnswer((_) => const Stream.empty());
    when(() => tabs.saving).thenReturn(false);
    when(() => tabs.writeUnavailable).thenReturn(false);
    when(() => tabs.isFull).thenReturn(false);
    when(() => tabs.needsLabel(any())).thenReturn(false);
    when(
      () => tabs.labelFor(any()),
    ).thenAnswer((i) => (i.positionalArguments.first as HomeTabEntry).title);
    when(() => timeline.sinceRefresh(feed)).thenReturn(null);
    when(() => timeline.sinceRefreshAttempt(feed)).thenReturn(null);
    when(() => timeline.rateLimitedFor()).thenReturn(null);
    when(() => posts.removedPosts).thenAnswer((_) => const Stream.empty());
  });

  tearDown(() async {
    await pending.close();
    await optIn.close();
    await push.close();
  });

  Future<void> open(WidgetTester tester) async {
    final rig = ContextPaneRig();
    await rig.pump(
      tester,
      width: phone.width,
      height: phone.height,
      flags: {...kContextPaneFlags, 'lists'},
      page: (path) => path == '/home'
          ? const HomeScreen()
          : Scaffold(body: Text('$path body')),
      wrap: (app) => MultiRepositoryProvider(
        providers: [
          RepositoryProvider<TimelineRepository>.value(value: timeline),
          RepositoryProvider<PostsRepository>.value(value: posts),
          RepositoryProvider<HomeTabsRepository>.value(value: tabs),
          RepositoryProvider<ListsRepository>.value(value: _MockLists()),
        ],
        child: MultiBlocProvider(
          providers: [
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

  TimelineSnapshot posted(List<int> ids, {String older = ''}) =>
      TimelineSnapshot(
        entries: [for (final id in ids) postEntry(id, text: 'Home post $id')],
        sinceToken: 's',
        olderPageToken: older,
      );

  testWidgets('a cold start with nothing saved shows what the first refresh '
      'brings', (tester) async {
    when(
      () => timeline.cached(feed),
    ).thenAnswer((_) async => const TimelineSnapshot());
    when(() => timeline.refresh(feed)).thenAnswer((_) async => posted([2, 1]));

    await open(tester);

    expect(find.text('Home post 2'), findsOneWidget);
    expect(find.text('Home post 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed refresh keeps the saved posts on screen', (
    tester,
  ) async {
    when(() => timeline.cached(feed)).thenAnswer((_) async => posted([2, 1]));
    when(
      () => timeline.refresh(feed),
    ).thenThrow(const NetworkException('offline'));

    await open(tester);

    expect(find.text('Home post 2'), findsOneWidget);
    expect(find.text('Home post 1'), findsOneWidget);
    expect(find.text('Your calm feed starts here'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a feed with no posts shows the empty state', (tester) async {
    when(
      () => timeline.cached(feed),
    ).thenAnswer((_) async => const TimelineSnapshot());
    when(
      () => timeline.refresh(feed),
    ).thenAnswer((_) async => const TimelineSnapshot(sinceToken: 's'));

    await open(tester);

    expect(find.text('Your calm feed starts here'), findsOneWidget);
    verifyNever(() => timeline.loadOlder(any()));
  });

  testWidgets('a page too short to scroll asks for the next page', (
    tester,
  ) async {
    when(
      () => timeline.cached(feed),
    ).thenAnswer((_) async => posted([3], older: 'o1'));
    when(
      () => timeline.refresh(feed),
    ).thenAnswer((_) async => posted([3], older: 'o1'));
    when(
      () => timeline.loadOlder(feed),
    ).thenAnswer((_) async => posted([3, 2, 1]));

    await open(tester);

    verify(() => timeline.loadOlder(feed)).called(greaterThanOrEqualTo(1));
    expect(find.text('Home post 1'), findsOneWidget);
  });

  testWidgets('tapping a gap loads the posts it stands for', (tester) async {
    final withGap = TimelineSnapshot(
      entries: [
        postEntry(9, text: 'Home post 9'),
        gapEntry(9),
        postEntry(3, text: 'Home post 3'),
      ],
      sinceToken: 's',
    );
    when(() => timeline.cached(feed)).thenAnswer((_) async => withGap);
    when(() => timeline.refresh(feed)).thenAnswer((_) async => withGap);
    when(
      () => timeline.fillGap(feed, any()),
    ).thenAnswer((_) async => posted([9, 8, 3]));

    await open(tester);
    await tester.tap(find.byType(TimelineGapRow));
    await tester.pumpAndSettle();

    verify(() => timeline.fillGap(feed, gapEntry(9).itemKey)).called(1);
    expect(find.byType(TimelineGapRow), findsNothing);
    expect(find.text('Home post 8'), findsOneWidget);
  });
}
