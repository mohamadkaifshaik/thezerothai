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
import 'package:dzeroth/features/timeline/presentation/timeline_feed_view.dart';
import 'package:dzeroth/features/timeline/presentation/widgets/feed_end_marker.dart';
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

/// The finite feed's end (UI batch 2): once the server has no older page,
/// the Home feed ends on "You're caught up" with a Back to top button,
/// never on blank space; while a next page exists there is no marker. Run
/// at every viewport the app is checked at, through the real
/// `TimelineFeedView` over a mocked `TimelineRepository`.
void main() {
  const feed = FeedKey.home();
  const viewports = <String, Size>{
    'phone 360x800': Size(360, 800),
    'phone 390x844': Size(390, 844),
    'tablet 768x1024': Size(768, 1024),
    'tablet 1024x768': Size(1024, 768),
    'desktop 1440x900': Size(1440, 900),
  };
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
    when(() => tabs.labelFor(any()))
        .thenAnswer((i) => (i.positionalArguments.first as HomeTabEntry).title);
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

  Future<void> open(WidgetTester tester, Size size) async {
    final rig = ContextPaneRig();
    await rig.pump(
      tester,
      width: size.width,
      height: size.height,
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

  Finder feedScrollable() => find
      .descendant(
        of: find.byType(TimelineFeedView),
        matching: find.byType(Scrollable),
      )
      .first;

  for (final MapEntry(key: name, value: size) in viewports.entries) {
    group(name, () {
      testWidgets('the last page ends on the caught-up marker, and Back to '
          'top returns to the newest post', (tester) async {
        final ids = [for (var i = 30; i >= 1; i--) i];
        when(() => timeline.cached(feed)).thenAnswer((_) async => posted(ids));
        when(() => timeline.refresh(feed)).thenAnswer((_) async => posted(ids));

        await open(tester, size);
        expect(find.text('Home post 30'), findsOneWidget);
        expect(find.byKey(FeedEndMarker.markerKey), findsNothing);

        await tester.scrollUntilVisible(
          find.byKey(FeedEndMarker.markerKey),
          400,
          scrollable: feedScrollable(),
        );
        await tester.pumpAndSettle();
        expect(find.text(FeedEndMarker.caughtUp), findsOneWidget);
        expect(find.text('Home post 30'), findsNothing);

        await tester.tap(find.text(FeedEndMarker.backToTopLabel));
        await tester.pumpAndSettle();
        expect(find.text('Home post 30'), findsOneWidget);
        verifyNever(() => timeline.loadOlder(any()));
        expect(tester.takeException(), isNull);
      });

      testWidgets('a one-post feed still ends on the marker', (tester) async {
        when(() => timeline.cached(feed)).thenAnswer((_) async => posted([1]));
        when(() => timeline.refresh(feed)).thenAnswer((_) async => posted([1]));

        await open(tester, size);
        await tester.scrollUntilVisible(
          find.byKey(FeedEndMarker.markerKey),
          200,
          scrollable: feedScrollable(),
        );
        expect(find.text(FeedEndMarker.caughtUp), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('no marker while an older page exists', (tester) async {
        final ids = [for (var i = 30; i >= 1; i--) i];
        when(() => timeline.cached(feed))
            .thenAnswer((_) async => posted(ids, older: 'o1'));
        when(() => timeline.refresh(feed))
            .thenAnswer((_) async => posted(ids, older: 'o1'));
        when(() => timeline.loadOlder(feed))
            .thenAnswer((_) async => posted(ids, older: 'o1'));

        await open(tester, size);
        expect(find.byKey(FeedEndMarker.markerKey), findsNothing);
        expect(tester.takeException(), isNull);
      });
    });
  }
}
