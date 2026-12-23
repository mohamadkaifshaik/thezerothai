import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/feature_flags/service_feature_gate.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/beacons/presentation/bloc/plans_session.dart';
import 'package:dzeroth/features/engagement/data/bookmarks_repository.dart';
import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/bookmarks_cubit.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/engagement/presentation/bookmarks_screen.dart';
import 'package:dzeroth/features/engagement/presentation/opened_posts_tab.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/posts/data/drafts_repository.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/domain/composer_draft.dart';
import 'package:dzeroth/features/posts/presentation/drafts/drafts_screen.dart';
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../support/fakes/fake_beacons_server.dart';
import '../support/fakes/fake_drafts_repository.dart';
import '../support/fakes/fake_transport.dart';
import '../support/fakes/scheduled_flags.dart';
import '../support/fixtures/beacons_fixtures.dart';
import '../support/fixtures/bookmarks_fixtures.dart';
import '../support/fixtures/posts_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/composer_tablet_rig.dart';
import '../support/rigs/context_pane_rig.dart';
import '../support/rigs/thread_shell_rig.dart';

// How a post, the composer, Saved and Unsent posts look.

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockPosts extends Mock implements PostsRepository {}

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

Future<void> _openComposer(WidgetTester tester, ScreenLook look) async {
  final rig = ComposerTabletRig();
  await rig.pump(
    tester,
    width: look.width,
    height: look.height,
    brightness: look.brightness,
    textScale: look.textScale,
  );
  await rig.push(tester, '/compose');
  await tester.enterText(find.byType(EditableText), 'Coffee tomorrow?');
  await tester.pumpAndSettle();
}

Future<void> _openSaved(WidgetTester tester, ScreenLook look) async {
  final server = FakeBookmarksServer();
  server.pages[''] = () => bookmarksPage([1, 2, 3]);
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
  await ContextPaneRig().pump(
    tester,
    location: '/bookmarks',
    width: look.width,
    height: look.height,
    brightness: look.brightness,
    textScale: look.textScale,
    page: (path) => const BookmarksScreen(),
    wrap: (app) => MultiRepositoryProvider(
      providers: [
        RepositoryProvider<BookmarksRepository>.value(value: repo),
        RepositoryProvider<PostsRepository>.value(value: posts),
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
}) async {
  final now = DateTime.now();
  ComposerDraft draft(String id, String text, int minutesAgo) => ComposerDraft(
    id: id,
    uid: 'uid-1',
    text: text,
    createdAt: now.subtract(Duration(minutes: minutesAgo + 1)),
    updatedAt: now.subtract(Duration(minutes: minutesAgo)),
  );
  final auth = _MockAuthBloc();
  whenListen(
    auth,
    const Stream<AuthState>.empty(),
    initialState: const AuthState(
      status: AuthStatus.authenticated,
      user: AppUser(
        uid: 'uid-1',
        email: 'a@example.com',
        emailVerified: true,
        isPasswordProvider: true,
      ),
    ),
  );
  final posts = _MockPosts();
  when(
    () => posts.listScheduledPosts(
      pageToken: any(named: 'pageToken'),
      pageSize: any(named: 'pageSize'),
    ),
  ).thenAnswer((_) async => pb.ListScheduledPostsResponse());
  tester.view.physicalSize = look.size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => DraftsScreen(now: () => now),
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
        RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
      ],
      child: BlocProvider<AuthBloc>.value(
        value: auth,
        child: BlocProvider<OnboardingBloc>.value(
          value: onboardingWithFlags(kScheduledListOnly),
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
  pictureScreen('composer', _openComposer);
  pictureScreen('saved', _openSaved, looks: [...kScreenLooks, kPhoneLargeText]);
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
  );
  pictureScreen(
    'unsent_empty',
    (tester, look) => _openUnsent(tester, look, empty: true),
    looks: kOverlayLooks,
  );
}
