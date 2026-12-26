import 'package:drift/native.dart';
import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/feature_flags/service_feature_gate.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/beacons/domain/beacons_feature_flag.dart';
import 'package:dzeroth/features/beacons/presentation/bloc/plans_session.dart';
import 'package:dzeroth/features/engagement/data/bookmarks_repository.dart';
import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/data/post_history_repository.dart';
import 'package:dzeroth/features/engagement/domain/saved_view.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/bookmarks_cubit.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/engagement/presentation/bookmarks_screen.dart';
import 'package:dzeroth/features/engagement/presentation/opened_posts_tab.dart';
import 'package:dzeroth/features/media/data/image/gif_source.dart';
import 'package:dzeroth/features/media/data/image/image_picker_service.dart';
import 'package:dzeroth/features/media/data/image/recent_photos_source.dart';
import 'package:dzeroth/features/media/data/upload/media_repository.dart';
import 'package:dzeroth/features/media/domain/image_processor.dart';
import 'package:dzeroth/features/media/domain/media_feature_flag.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/posts/data/drafts_repository.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/domain/composer_attachment_rules.dart';
import 'package:dzeroth/features/posts/domain/composer_draft.dart';
import 'package:dzeroth/features/posts/domain/content_label.dart';
import 'package:dzeroth/features/posts/domain/posts_feature_flag.dart';
import 'package:dzeroth/features/posts/domain/reply_audience.dart';
import 'package:dzeroth/features/posts/presentation/composer/post_sender.dart';
import 'package:dzeroth/features/posts/presentation/drafts/drafts_screen.dart';
import 'package:dzeroth/features/posts/presentation/drafts/pending_posts_cubit.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../support/helpers/composer_tools.dart';
import '../support/fakes/fake_beacons_server.dart';
import '../support/fakes/fake_drafts_repository.dart';
import '../support/fakes/fake_recent_photos.dart';
import '../support/fakes/fake_transport.dart';
import '../support/fakes/scheduled_flags.dart';
import '../support/fixtures/beacons_fixtures.dart';
import '../support/fixtures/bookmarks_fixtures.dart';
import '../support/fixtures/media_fixtures.dart';
import '../support/fixtures/posts_fixtures.dart';
import '../support/fixtures/scheduled_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/composer_tablet_rig.dart';
import '../support/rigs/context_pane_rig.dart';
import '../support/rigs/thread_shell_rig.dart';

// How a post, the composer, Saved and Unsent posts look.

class _MockSender extends Mock implements PostSender {}

class _MockPosts extends Mock implements PostsRepository {}

class _MockBeacons extends Mock implements BeaconsRepository {}

class _MockEngagement extends Mock implements EngagementRepository {}

Future<void> _openThread(WidgetTester tester, ScreenLook look) async {
  // Years old, so its age is always printed as the same full date.
  final at = ts.Timestamp.fromDateTime(DateTime(2020, 3, 14, 9, 30));
  final thread = selfThread();
  for (final v in thread) {
    v.post.createdAt = at;
  }
  await ThreadShellRig(thread: thread).pump(
    tester,
    open: postId(1),
    size: look.size,
    brightness: look.brightness,
    textScale: look.textScale,
  );
}

Future<void> _openPost(WidgetTester tester, ScreenLook look) async {
  final server = FakeBeaconsServer()
    ..public.addAll([
      beaconView(
        id: 'b1',
        startAt: DateTime(2099, 12, 23, 17, 30),
        title: 'Filter coffee and sketching',
      ),
      beaconView(
        id: 'b2',
        startAt: DateTime(2099, 12, 26, 7),
        title: 'Doubles, all levels',
        openSpots: 1,
      ),
      beaconView(
        id: 'b3',
        startAt: DateTime(2099, 12, 26, 8, 30),
        title: 'Dosa trail, four stops',
        openSpots: 2,
      ),
    ]);
  final plans = PlansSession(repository: server);
  addTearDown(plans.dispose);
  await ThreadShellRig(thread: planPostThread()).pump(
    tester,
    open: postId(1),
    size: look.size,
    brightness: look.brightness,
    textScale: look.textScale,
    flags: kPlanPostFlags,
    shareLinks: const ShareLinks(origin: 'https://example.com'),
    plans: plans,
  );
}

/// The composer with all it offers: the photo library is the phone's.
Future<ComposerTabletRig> _pumpComposer(
  WidgetTester tester,
  ScreenLook look,
) async {
  stubPhotoGallery();
  final rig = ComposerTabletRig();
  final parent = rig.parent;
  parent.post.author
    ..displayName = 'Ananya Rao'
    ..handle = 'ananya';
  parent.post.text = 'Anyone up for a sunrise walk this Sunday? Easy pace.';
  final plans = _MockBeacons();
  when(
    () => plans.listMyBeacons(
      role: beacons.MyBeaconsRole.MY_BEACONS_ROLE_ORGANISER,
      window: beacons.MyBeaconsWindow.MY_BEACONS_WINDOW_UPCOMING,
      limit: any(named: 'limit'),
      pageToken: any(named: 'pageToken'),
    ),
  ).thenAnswer(
    (_) async => BeaconsPage(
      views: [
        for (final (i, title) in ['Filter coffee', 'Sunrise walk'].indexed)
          beaconView(
            id: '${i + 1}',
            title: title,
            startAt: DateTime(2099, 3, 14 + i, 9),
            canManage: true,
          ),
      ],
      nextPageToken: '',
    ),
  );
  await rig.pump(
    tester,
    width: look.width,
    height: look.height,
    brightness: look.brightness,
    textScale: look.textScale,
    flags: const {
      ...kComposerTabletFlags,
      kFeatureMedia,
      kFeaturePolls,
      kFeatureGif,
      kFeatureScheduledPosts,
      kFeatureReplyAudience,
      kFeatureContentLabels,
      kFeatureDrafts,
      kFeatureBeacons,
      kFeaturePostBeaconEmbed,
    },
    services: [
      RepositoryProvider<BeaconsRepository>.value(value: plans),
      RepositoryProvider<MediaRepository>.value(value: MockMediaRepository()),
      RepositoryProvider<ImagePickerService>.value(value: FakeImagePicker()),
      RepositoryProvider<ImageProcessor>.value(value: FakeImageProcessor()),
      RepositoryProvider<GifSource>.value(value: FakeGifSource()),
      RepositoryProvider<GifPreparer>.value(value: FakeGifPreparer()),
      if (look.width < 600) ...[
        RepositoryProvider<RecentPhotosSource>.value(value: FakeRecentPhotos()),
        RepositoryProvider<CameraPhotoService>.value(value: FakeCamera()),
      ],
    ],
  );
  return rig;
}

Future<void> _openComposer(WidgetTester tester, ScreenLook look) async {
  final rig = await _pumpComposer(tester, look);
  await rig.push(tester, AppRouter.composePath);
  await tester.enterText(find.byType(EditableText), 'Coffee tomorrow?');
  await tester.pumpAndSettle();
}

Future<void> _openReplyComposer(WidgetTester tester, ScreenLook look) async {
  final rig = await _pumpComposer(tester, look);
  await rig.push(tester, AppRouter.composeReplyPath(rig.parent.post.postId));
  await tester.enterText(
    find.byType(EditableText),
    'Yes! I’ll bring a spare sketchbook for the coffee part.',
  );
  await tester.pumpAndSettle();
}

Future<void> _openSaved(
  WidgetTester tester,
  ScreenLook look, {
  SavedView view = SavedView.all,
}) async {
  final server = FakeBookmarksServer();
  // The clock stands two days before the plan, so its card is always there.
  final day = DateTime(2099, 3, 14, 9);
  final withPlan = postView(2, text: 'Anyone up for doubles on Saturday?')
    ..bookmarkedByViewer = true
    ..post.beacon = pb.BeaconPreview(
      beaconId: kBeaconIdA,
      title: 'Doubles, all levels',
      activity: beacons.BeaconActivity.BEACON_ACTIVITY_COFFEE,
      status: beacons.BeaconStatus.BEACON_STATUS_OPEN,
      startAt: ts.Timestamp.fromDateTime(day.toUtc()),
    );
  final meera = postView(
    1,
    text: 'Pens that survive the monsoon: a short list, tested on the bus.',
  )..bookmarkedByViewer = true;
  meera.post.author.displayName = 'Meera Joshi';
  withPlan.post.author.displayName = 'Vikram Iyer';
  server.pages[''] = () => bookmarksPageOf([meera, withPlan]);
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  addTearDown(db.close);
  final history = PostHistoryRepository(db);
  await history.recordOpen(uid: 'uid-1', postId: postId(1));
  final plans = _MockBeacons();
  when(() => plans.getBeacon(any())).thenAnswer(
    (_) async => beaconView(
      startAt: day,
      title: 'Doubles, all levels',
      venue: 'Koramangala Indoor Courts',
      accepted: 2,
    ),
  );
  when(() => plans.listSaved()).thenAnswer(
    (_) async => [
      for (final (i, (title, activity)) in const [
        ('Sunrise walk', beacons.BeaconActivity.BEACON_ACTIVITY_WALK),
        ('Quiet study hour', beacons.BeaconActivity.BEACON_ACTIVITY_STUDY),
      ].indexed)
        beaconView(
          id: '9$i',
          startAt: day.add(Duration(days: 9 + i)),
          title: title,
          venue: 'Cubbon Park, main gate',
          activity: activity,
        ),
    ],
  );
  final repo = BookmarksRepository(
    apiClient: ApiClient.withTransport(FakeTransport(server.handle)),
    gate: ServiceFeatureGate(isEnabled: () => true),
    epoch: SessionEpoch(),
  );
  addTearDown(repo.dispose);
  final overlay = BookmarksCubit(repository: repo, viewRoute: '/bookmarks');
  addTearDown(overlay.close);
  final engagement = EngagementCubit(repository: _MockEngagement());
  addTearDown(engagement.close);
  final posts = _MockPosts();
  when(() => posts.subFeatureEnabled(any())).thenReturn(true);
  when(() => posts.getPost(any())).thenAnswer((_) async => meera);
  await ContextPaneRig().pump(
    tester,
    location: '/bookmarks',
    flags: {
      ...kContextPaneFlags,
      'replies',
      'engagement',
      'bookmarks',
      'beacons',
      'post_beacon_embed',
      'bookmark_history',
    },
    width: look.width,
    height: look.height,
    brightness: look.brightness,
    textScale: look.textScale,
    page: (path) => BlocProvider<AuthBloc>.value(
      value: signedInAuthBloc(),
      child: BookmarksScreen(
        initialView: view,
        now: () => day.subtract(const Duration(days: 2)),
      ),
    ),
    wrap: (app) => MultiRepositoryProvider(
      providers: [
        RepositoryProvider<BookmarksRepository>.value(value: repo),
        RepositoryProvider<PostsRepository>.value(value: posts),
        RepositoryProvider<BeaconsRepository>.value(value: plans),
        RepositoryProvider<PostHistoryRepository>.value(value: history),
        RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider<EngagementCubit>.value(value: engagement),
          BlocProvider<BookmarksCubit>.value(value: overlay),
        ],
        child: app,
      ),
    ),
  );
}

Future<void> _openUnsent(
  WidgetTester tester,
  ScreenLook look, {
  required bool empty,
  bool scheduled = false,
}) async {
  final now = DateTime.now();
  final pending = PendingPostsCubit();
  addTearDown(pending.close);
  if (!empty) {
    pending.add(
      PendingPost(
        localId: 'p1',
        text: 'New Year ride: who is in for Nandi Hills?',
        author: common.AuthorSnapshot(userId: 'uid-1', handle: 'me'),
        createdAt: now,
        status: PendingPostStatus.failed,
        error: 'Not sent. You were offline.',
      ),
    );
  }
  // Far off and on one date every year, so the days are always printed alike.
  final day = DateTime(2099, 3, 14, 9);
  ComposerDraft draft(String id, String text, int minutesAgo) => ComposerDraft(
    id: id,
    uid: 'uid-1',
    text: text,
    createdAt: now.subtract(Duration(minutes: minutesAgo + 1)),
    updatedAt: now.subtract(Duration(minutes: minutesAgo)),
  );
  final posts = _MockPosts();
  when(
    () => posts.listScheduledPosts(
      pageToken: any(named: 'pageToken'),
      pageSize: any(named: 'pageSize'),
    ),
  ).thenAnswer(
    (_) async => pb.ListScheduledPostsResponse(
      scheduledPosts: [
        failedScheduledPost(1, publishAt: DateTime(2020, 3, 14, 9)),
        scheduledPost(
          2,
          text: 'Last sketch meetup of the year. Bring a pen you like.',
          publishAt: day,
        ),
        scheduledPost(
          3,
          text: 'Where to buy toned paper in Bengaluru, a short list',
          publishAt: day.add(const Duration(hours: 9)),
        ),
        scheduledPost(
          4,
          text: 'First light at Cubbon Park. Same gate, same time.',
          publishAt: day.add(const Duration(days: 4)),
        ),
      ],
    ),
  );
  tester.view.physicalSize = look.size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) =>
            DraftsScreen(now: () => now, scheduledTab: scheduled),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<DraftsRepository>.value(
          value: FakeDraftsRepository(
            drafts: [
              if (!empty) ...[
                draft('a', 'Coffee and a slow chat before work?', 5),
                draft('b', 'Weekend cycling loop around Ulsoor Lake', 90),
              ],
            ],
          ),
        ),
        RepositoryProvider<PostsRepository>.value(value: posts),
        RepositoryProvider<PostSender>.value(value: _MockSender()),
        RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
      ],
      child: BlocProvider<AuthBloc>.value(
        value: signedInAuthBloc(),
        child: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(
              value: onboardingWithFlags(kScheduledActions),
            ),
            BlocProvider<PendingPostsCubit>.value(value: pending),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: buildAppTheme(brightness: look.brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(look.textScale)),
              child: child!,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadScreenFonts);

  pictureScreen('post', _openThread);
  pictureScreen(
    'post_replies',
    _openPost,
    looks: const [
      ...kScreenLooks,
      ScreenLook('tablet_wide_light', Size(1024, 768), Brightness.light),
      kPhoneLargeText,
    ],
  );
  pictureScreen(
    'post_reply_open',
    (tester, look) async {
      await _openPost(tester, look);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(
        find.byType(TextField),
        'Count me in. I can bring a second flask.',
      );
      await tester.pumpAndSettle();
    },
    looks: const [
      ScreenLook('phone_light', Size(390, 844), Brightness.light),
      ScreenLook('phone_dark', Size(390, 844), Brightness.dark),
      ScreenLook('tablet_wide_light', Size(1024, 768), Brightness.light),
    ],
  );
  pictureScreen(
    'composer',
    _openComposer,
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen('composer_photos', (tester, look) async {
    await _openComposer(tester, look);
    await addMedia(tester, 'Photos');
    await tester.tap(find.bySemanticsLabel('Recent photo 1'));
    await tester.pumpAndSettle();
  }, looks: kOverlayLooks);
  pictureScreen('composer_plan_picker', (tester, look) async {
    await _openComposer(tester, look);
    await tester.tap(find.byTooltip('Add a plan'));
    await tester.pumpAndSettle();
  }, looks: [...kOverlayLooks, kTabletLight]);
  pictureScreen('composer_plan', (tester, look) async {
    await _openComposer(tester, look);
    await tester.tap(find.byTooltip('Add a plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filter coffee'));
    await tester.pumpAndSettle();
  }, looks: kOverlayLooks);
  pictureScreen('reply_composer', _openReplyComposer);
  pictureScreen('saved', _openSaved, looks: [...kScreenLooks, kPhoneLargeText]);
  pictureScreen(
    'saved_plans',
    (tester, look) => _openSaved(tester, look, view: SavedView.plans),
    looks: kOverlayLooks,
  );
  pictureScreen(
    'saved_history',
    (tester, look) => _openSaved(tester, look, view: SavedView.history),
    looks: kOverlayLooks,
  );
  pictureScreen('saved_clear', (tester, look) async {
    await _openSaved(tester, look);
    confirmClearPostHistory(tester.element(find.byType(BookmarksScreen)))
        .ignore();
    await tester.pumpAndSettle();
    expect(find.text('Clear history?'), findsOneWidget);
  }, looks: kOverlayLooks);
  pictureScreen(
    'unsent',
    (tester, look) => _openUnsent(tester, look, empty: false),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen(
    'unsent_scheduled',
    (tester, look) => _openUnsent(tester, look, empty: false, scheduled: true),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen(
    'unsent_empty',
    (tester, look) => _openUnsent(tester, look, empty: true),
    looks: kOverlayLooks,
  );
}
