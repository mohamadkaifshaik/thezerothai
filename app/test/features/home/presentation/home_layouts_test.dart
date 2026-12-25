import 'dart:io';
import 'dart:ui' as ui;

import 'package:dzeroth/core/widgets/shell/app_top_bar.dart'
    show AppAvatarButton;
import 'package:dzeroth/shared/widgets/primitives/layout/app_page_bar.dart';
import 'package:dzeroth/core/widgets/shell/app_bottom_bar.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/features/home/presentation/home_screen.dart';
import 'package:dzeroth/features/home/presentation/widgets/home_list_tab.dart';
import 'package:dzeroth/features/graph/presentation/widgets/who_to_follow_card.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/display/dz_mark.dart';
import 'package:dzeroth/features/lists/data/home_tabs_repository.dart';
import 'package:dzeroth/features/lists/data/lists_repository.dart';
import 'package:dzeroth/features/lists/domain/home_tab_entry.dart';
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_opt_in_cubit.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/presentation/drafts/pending_posts_cubit.dart';
import 'package:dzeroth/features/timeline/data/timeline_repository.dart';
import 'package:dzeroth/features/timeline/presentation/widgets/feed_post_row.dart';
import 'package:dzeroth/features/timeline/data/timeline_store.dart';
import 'package:dzeroth/features/timeline/domain/feed_key.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/media/post_video.dart';
import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/helpers/app_fonts.dart';
import '../../../support/rigs/context_pane_rig.dart';
import '../../../support/fakes/fake_push_messaging.dart';
import '../../../support/fakes/fake_push_opt_in_store.dart';
import '../../../support/fixtures/timeline_fixtures.dart';

const _screenshots = bool.fromEnvironment('FEED_SCREENSHOTS');

Future<void> _capture(WidgetTester tester, String name) async {
  if (!_screenshots) return;
  await tester.runAsync(() async {
    final image = await captureImage(tester.element(find.byType(MaterialApp)));
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/artifacts/feed/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

class _MockNotifications extends Mock implements NotificationsRepository {}

class _MockTabs extends Mock implements HomeTabsRepository {}

class _MockLists extends Mock implements ListsRepository {}

class _MockCommunities extends Mock implements CommunitiesRepository {}

const _sizes = <String, Size>{
  'phone': Size(390, 844),
  'tablet band A': Size(744, 1133),
  'tablet': Size(1024, 768),
  'desktop': Size(1440, 900),
};

void main() {
  const feed = FeedKey.home();
  late MockTimelineRepository timeline;
  late MockPostsRepository posts;
  late PendingPostsCubit pending;
  late PushCubit push;
  late PushOptInCubit optIn;
  late _MockTabs tabs;

  setUpAll(() async {
    registerFallbackValue(const HomeTabEntry(kind: HomeTabKind.list, id: 'L1'));
    if (_screenshots) await loadAppFonts();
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
    const pinned = [
      HomeTabEntry(kind: HomeTabKind.list, id: 'L1', title: 'Nearby'),
      HomeTabEntry(kind: HomeTabKind.list, id: 'L2', title: 'Coffee club'),
    ];
    when(() => tabs.tabs).thenReturn(pinned);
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
    final list = TimelineSnapshot(
      entries: [
        postEntry(
          4,
          text:
              'Anyone up for a sunrise walk at Cubbon Park tomorrow? Slow '
              'pace, good chats.',
        ),
        postEntry(3, text: 'Found the quietest cafe in Indiranagar.'),
        postEntry(2, text: 'Badminton doubles tonight. Need one more player.'),
        postEntry(1, text: 'New to Bengaluru. Where is a quiet Sunday brunch?'),
      ],
      sinceToken: 's',
      olderPageToken: '',
    );
    when(() => timeline.cached(feed)).thenAnswer((_) async => list);
    when(() => timeline.refresh(feed)).thenAnswer((_) async => list);
  });

  tearDown(() async {
    await pending.close();
    await optIn.close();
    await push.close();
  });

  Future<ContextPaneRig> open(
    WidgetTester tester,
    Size size, {
    double textScale = 1,
    Brightness brightness = Brightness.light,
    CommunitiesRepository? communities,
  }) async {
    final rig = ContextPaneRig();
    await rig.pump(
      tester,
      width: size.width,
      height: size.height,
      brightness: brightness,
      textScale: textScale,
      flags: {
        ...kContextPaneFlags,
        'lists',
        if (communities != null) 'communities',
      },
      page: (path) => path == '/home'
          ? const HomeScreen()
          : Scaffold(
              appBar: const AppPageBar(title: 'Page'),
              body: Text('$path body'),
            ),
      wrap: (app) => MultiRepositoryProvider(
        providers: [
          RepositoryProvider<TimelineRepository>.value(value: timeline),
          RepositoryProvider<PostsRepository>.value(value: posts),
          RepositoryProvider<HomeTabsRepository>.value(value: tabs),
          RepositoryProvider<ListsRepository>.value(value: _MockLists()),
          if (communities != null)
            RepositoryProvider<CommunitiesRepository>.value(value: communities),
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
    return rig;
  }

  Finder inHome(Finder f) =>
      find.descendant(of: find.byType(HomeScreen), matching: f);

  testWidgets(
    'Community tab matches Following scroll, header, and portrait video scaling',
    (tester) async {
      const community = HomeTabEntry(
        kind: HomeTabKind.community,
        id: 'C1',
        title: 'Makers',
      );
      final feedKey = FeedKey.community(community.id);
      when(() => tabs.tabs).thenReturn([community]);
      when(() => tabs.isPinned(HomeTabKind.community, community.id))
          .thenReturn(true);
      when(() => timeline.sinceRefresh(feedKey)).thenReturn(null);
      when(() => timeline.sinceRefreshAttempt(feedKey)).thenReturn(null);
      final snapshot = TimelineSnapshot(
        entries: [
          postEntry(21, text: 'Portrait clip in community')
            ..postView!.post.media.add(
              common.MediaRef(
                url: 'https://cdn.example/clip.mp4',
                thumbUrl: '',
                contentType: 'video/mp4',
                width: 1080,
                height: 1920,
              ),
            ),
          ...List.generate(
            20,
            (i) => postEntry(20 - i, text: 'Community post ${20 - i}'),
          ),
        ],
        sinceToken: 'community',
        olderPageToken: '',
      );
      when(() => timeline.cached(feedKey)).thenAnswer((_) async => snapshot);
      when(() => timeline.refresh(feedKey)).thenAnswer((_) async => snapshot);
      final communities = _MockCommunities();
      when(() => communities.getCommunity(community.id)).thenAnswer(
        (_) async => pb.GetCommunityResponse(
          community: pb.Community(
            communityId: community.id,
            name: 'Makers',
            memberCount: Int64(12),
            viewerRole: pb.CommunityRole.COMMUNITY_ROLE_MEMBER,
          ),
        ),
      );
      await open(tester, _sizes['phone']!, communities: communities);
      await tester.tap(find.text('Makers'));
      await tester.pumpAndSettle();
      expect(find.text('12 members'), findsOneWidget);
      final videoRect = tester.getRect(find.byType(PostVideo));
      expect(
        videoRect.height,
        greaterThan(videoRect.width),
        reason: 'portrait videos in pinned Community tabs keep portrait scale',
      );
      final bar = find.byType(AppFloatingBottomBar);
      final bounds = tester.getRect(bar);
      await _capture(tester, 'community-phone-light');

      final scroll = find.descendant(
        of: find.byType(HomeListTab),
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axis == Axis.vertical,
        ),
      );
      await tester.drag(scroll, const Offset(0, -650));
      await tester.pumpAndSettle();
      expect(find.text('DZEROTH').hitTestable(), findsNothing);
      expect(find.text('Following').hitTestable(), findsNothing);
      expect(tester.getRect(bar).top, greaterThan(bounds.top));

      await tester.drag(scroll, const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(find.text('DZEROTH').hitTestable(), findsOneWidget);
      expect(find.text('Following').hitTestable(), findsOneWidget);
      expect(tester.getRect(bar), bounds);
      await _capture(tester, 'community-scrolled-phone-light');
    },
  );

  for (final name in ['tablet', 'desktop']) {
    testWidgets('$name: a pinned Community tab shows its membership card', (
      tester,
    ) async {
      const community = HomeTabEntry(
        kind: HomeTabKind.community,
        id: 'C1',
        title: 'Makers',
      );
      final feedKey = FeedKey.community(community.id);
      when(() => tabs.tabs).thenReturn([community]);
      when(() => tabs.isPinned(HomeTabKind.community, community.id))
          .thenReturn(true);
      when(() => timeline.sinceRefresh(feedKey)).thenReturn(null);
      when(() => timeline.sinceRefreshAttempt(feedKey)).thenReturn(null);
      final snapshot = TimelineSnapshot(
        entries: [postEntry(1, text: 'Community post 1')],
        sinceToken: 'community',
        olderPageToken: '',
      );
      when(() => timeline.cached(feedKey)).thenAnswer((_) async => snapshot);
      when(() => timeline.refresh(feedKey)).thenAnswer((_) async => snapshot);
      final communities = _MockCommunities();
      when(() => communities.getCommunity(community.id)).thenAnswer(
        (_) async => pb.GetCommunityResponse(
          community: pb.Community(
            communityId: community.id,
            name: 'Makers',
            memberCount: Int64(12),
            viewerRole: pb.CommunityRole.COMMUNITY_ROLE_MEMBER,
          ),
        ),
      );
      await open(tester, _sizes[name]!, communities: communities);
      await tester.tap(find.text('Makers').first);
      await tester.pumpAndSettle();

      expect(find.text('12 members'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  group('the three looks', () {
    testWidgets('phone: logo and wordmark first, the avatar last, no Post '
        'button', (tester) async {
      await open(tester, _sizes['phone']!);
      expect(find.text('DZEROTH'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppAvatarButton),
          matching: find.text('AA'),
        ),
        findsOneWidget,
      );
      final mark = tester.getRect(find.byType(DzMark));
      final name = tester.getRect(find.text('DZEROTH'));
      final avatar = tester.getRect(find.byType(AppAvatarButton));
      expect(mark.left, 16);
      expect(name.left, greaterThan(mark.right));
      expect(avatar.left, greaterThan(name.left));
      // The avatar itself ends 16 in; its tap target is wider.
      expect(avatar.right - (48 - 34) / 2, 390 - 16);
      expect(inHome(find.text('Home')), findsNothing);
      expect(inHome(find.byType(AppPillButton)), findsNothing);
      expect(find.text("What's your plan?"), findsNothing);
    });

    testWidgets('tablet: a Home title, no entry row, the inline card', (
      tester,
    ) async {
      await open(tester, _sizes['tablet']!);
      expect(inHome(find.text('Home')), findsOneWidget);
      expect(find.text('DZEROTH'), findsNothing);
      // No "What's your plan?" row (or its Post button): the shell posts.
      expect(find.text("What's your plan?"), findsNothing);
      expect(inHome(find.widgetWithText(AppPillButton, 'Post')), findsNothing);
      expect(find.byType(WhoToFollowCard), findsOneWidget);
    });

    testWidgets('desktop: the side column carries Who to follow', (
      tester,
    ) async {
      await open(tester, _sizes['desktop']!);
      expect(inHome(find.text('Home')), findsOneWidget);
      expect(find.text("What's your plan?"), findsNothing);
      expect(inHome(find.widgetWithText(AppPillButton, 'Post')), findsNothing);
      expect(inHome(find.byType(WhoToFollowCard)), findsNothing);
      expect(find.text('You might like'), findsOneWidget);
    });

    for (final MapEntry(key: name, value: size) in _sizes.entries) {
      testWidgets('$name: the feed renders without an overflow', (
        tester,
      ) async {
        await open(tester, size);
        expect(tester.takeException(), isNull);
        expect(find.byType(FeedPostRow), findsWidgets);
      });
    }

    testWidgets('phone at text scale 2.0: nothing overflows', (tester) async {
      await open(tester, _sizes['phone']!, textScale: 2);
      expect(tester.takeException(), isNull);
    });
  });

  group('screenshots', () {
    for (final brightness in Brightness.values) {
      for (final MapEntry(key: name, value: size) in _sizes.entries) {
        testWidgets('$name ${brightness.name}', (tester) async {
          await open(tester, size, brightness: brightness);
          await _capture(tester, '$name-${brightness.name}');
        }, skip: !_screenshots);
      }
    }
  });
}
