import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart'
    show kVideoContentType;
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/domain/compose_photo_seed.dart';
import 'package:dzeroth/features/posts/presentation/media_viewer/post_photo_screen.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as gpb;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/media/video_dock.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../fakes/fake_video_controller.dart';
import '../fakes/photo_viewer_fakes.dart';
import '../fixtures/posts_fixtures.dart';

class _Posts extends Mock implements PostsRepository {}

class _Engagement extends Mock implements EngagementRepository {}

class _Graph extends Mock implements GraphRepository {}

class _Onboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

/// [PostPhotoScreen] over a timeline, with a post, its thread and nothing
/// from the network.
class PhotoViewerRig {
  PhotoViewerRig() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async => null,
        );
    when(() => posts.subFeatureEnabled(any())).thenReturn(true);
    when(() => posts.removedPosts).thenAnswer((_) => const Stream.empty());
    when(() => _graph.relationshipChanges)
        .thenAnswer((_) => const Stream.empty());
    when(() => _graph.cached(any())).thenReturn(null);
    when(() => _graph.relationshipFor(any()))
        .thenAnswer((_) async => gpb.Relationship(userId: 'u1'));
  }

  final PostsRepository posts = _Posts();
  final GraphRepository _graph = _Graph();
  late final _engagement = EngagementCubit(repository: _Engagement());
  late GoRouter router;

  Future<void> dispose() => _engagement.close();

  /// The viewer's location (pushed over the timeline, so the last match).
  String get location =>
      router.routerDelegate.currentConfiguration.last.matchedLocation;

  static common.AuthorSnapshot _author(String id, String name) =>
      common.AuthorSnapshot(userId: id, handle: id, displayName: name);

  pb.PostView view({
    int photos = 3,
    String text = 'A harbour at dawn.',
    String alt = '',
    String contentType = '',
  }) {
    final v = postView(1, text: text);
    v.post
      ..author = _author('harbour', 'Harbour Daily')
      ..conversationId = postId(1)
      ..createdAt = ts.Timestamp.fromDateTime(DateTime(2020, 3, 14, 9, 30))
      ..replyCount = Int64(8)
      ..repostCount = Int64(3)
      ..likeCount = Int64(42);
    for (var i = 1; i <= photos; i++) {
      v.post.media.add(
        common.MediaRef(
          url: 'https://cdn.example/p$i.jpg',
          thumbUrl: 'https://cdn.example/p${i}_t.jpg',
          width: 1600,
          height: 1200,
          altText: alt,
          contentType: contentType,
        ),
      );
    }
    return v;
  }

  /// Post [n] with one clip in it.
  pb.PostView video({
    int n = 1,
    String author = 'Rahul Nair',
    String text = 'Loop done. 14 km, two chai stops.',
    int labels = 0,
    Size size = const Size(1920, 1080),
  }) {
    final v = postView(n, text: text);
    v.post
      ..author = _author('author$n', author)
      ..conversationId = postId(n)
      ..createdAt = ts.Timestamp.fromDateTime(DateTime(2020, 3, 14, 9, 30))
      ..likeCount = Int64(96)
      ..media.add(
        common.MediaRef(
          url: 'https://cdn.example/clip$n.mp4',
          thumbUrl: 'https://cdn.example/clip${n}_t.jpg',
          width: size.width.toInt(),
          height: size.height.toInt(),
          contentType: kVideoContentType,
          videoLabels: labels,
        ),
      );
    return v;
  }

  /// The players made so far, by link.
  final Map<String, FakeVideoController> players = {};
  FakeVideoController player([int n = 1]) =>
      players['https://cdn.example/clip$n.mp4']!;

  static pb.PostView _reply(int n, String id, String name, String text) {
    final v = postView(n, text: text);
    v.post
      ..author = _author(id, name)
      ..conversationId = postId(1)
      ..replyToPostId = postId(1)
      ..replyToHandle = 'harbour'
      ..createdAt = ts.Timestamp.fromDateTime(DateTime(2020, 3, 14, 10))
      ..likeCount = Int64(n);
    return v;
  }

  Future<void> open(
    WidgetTester tester, {
    required Size size,
    pb.PostView? view,
    double textScale = 1,
    FakeViewerPhotoIo? photoIo,
    List<pb.PostView> next = const [],
    VideoDock? dock,
    FakeVideoController Function(Uri url) makePlayer = FakeVideoController.new,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final post = view ?? this.view();
    final all = {
      for (final v in [post, ...next]) v.post.postId: v,
    };
    when(
      () => posts.getPost(any()),
    ).thenAnswer((call) async => all[call.positionalArguments.first] ?? post);
    when(
      () => posts.getThread(
        any(),
        pageToken: any(named: 'pageToken'),
        pageSize: any(named: 'pageSize'),
      ),
    ).thenAnswer(
      (call) async => pb.GetThreadResponse(
        focal: all[call.positionalArguments.first] ?? post,
        replies: [
          _reply(12, 'priyas', 'Priya Suresh', 'The tree makes it.'),
          _reply(
            4,
            'rahuln',
            'Rahul Nair',
            'We ride past there on Sunday. Joining us?',
          ),
        ],
      ),
    );
    final onboarding = _Onboarding();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(
          userId: 'me',
          handle: 'me',
          displayName: 'Ira Sen',
        ),
        enabledFeatures: const {
          'posts',
          'engagement',
          'replies',
          'graph',
          'media',
          'reports',
        },
      ),
    );
    final io = photoIo ?? FakeViewerPhotoIo();
    GoRoute text(String path, String Function(GoRouterState) says) => GoRoute(
      path: path,
      builder: (_, state) => Scaffold(body: Text(says(state))),
    );
    router = GoRouter(
      routes: [
        text('/', (_) => 'Timeline'),
        GoRoute(
          path: '/post/:id/photo/:index',
          builder: (_, state) => PostPhotoScreen(
            postId: state.pathParameters['id']!,
            index: int.parse(state.pathParameters['index']!),
            photoIo: io,
            nearbyVideos: {
              for (final v in next) v.post.postId: const [0],
            },
            createVideoController: (url) =>
                players[url] = makePlayer(Uri.parse(url)),
          ),
        ),
        text('/post/:id', (s) => 'POST ${s.pathParameters['id']}'),
        text(
          '/compose',
          (s) => 'COMPOSE ${(s.extra! as ComposePhotoSeed).bytes.length}',
        ),
        text('/compose/reply/:id', (s) => 'REPLY ${s.uri}'),
        text('/u/:id', (s) => 'PROFILE ${s.pathParameters['id']}'),
      ],
    );
    addTearDown(router.dispose);
    final app = MultiRepositoryProvider(
      providers: [
        RepositoryProvider<PostsRepository>.value(value: posts),
        RepositoryProvider<GraphRepository>.value(value: _graph),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider<OnboardingBloc>.value(value: onboarding),
          BlocProvider<EngagementCubit>.value(value: _engagement),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: appLightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpWidget(
      dock == null ? app : VideoDockScope(dock: dock, child: app),
    );
    unawaited(router.push(AppRouter.postPhotoPath(postId(1), 1)));
    await settle(tester);
    expect(tester.takeException(), isNull);
  }

  /// The spinner under a photo never stops, so time runs instead of
  /// `pumpAndSettle`: the fades, the panel's reported height, the photo's
  /// move.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 600));
    }
  }
}
