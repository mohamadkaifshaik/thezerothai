import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart'
    show kGifContentType;
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/domain/compose_photo_seed.dart';
import 'package:dzeroth/features/posts/presentation/post_photo_screen.dart';
import 'package:dzeroth/features/posts/presentation/widgets/photo_bottom_panel.dart';
import 'package:dzeroth/features/posts/presentation/widgets/photo_thumb_strip.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as gpb;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/dz_finders.dart';
import '../../../support/photo_viewer_fakes.dart';
import '../../../support/posts_fixtures.dart';

class _Posts extends Mock implements PostsRepository {}

class _Engagement extends Mock implements EngagementRepository {}

class _Graph extends Mock implements GraphRepository {}

class _Onboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

const _phone = Size(390, 844);

/// The phone viewer's chrome (X's phone app): round Close and More options,
/// light status bar icons, a photo that stays put when the controls hide,
/// the thumbnail strip and the ⋮ menu with Save photo.
void main() {
  late _Posts posts;
  late _Engagement engagement;
  late _Graph graph;
  late EngagementCubit cubit;
  late GoRouter router;

  setUp(() {
    posts = _Posts();
    engagement = _Engagement();
    graph = _Graph();
    cubit = EngagementCubit(repository: engagement);
    when(() => posts.subFeatureEnabled(any())).thenReturn(true);
    when(() => posts.removedPosts).thenAnswer((_) => const Stream.empty());
    when(() => graph.cached(any())).thenReturn(null);
    when(() => graph.relationshipFor(any()))
        .thenAnswer((_) async => gpb.Relationship(userId: 'u1'));
    when(
      () => posts.getThread(
        any(),
        pageToken: any(named: 'pageToken'),
        pageSize: any(named: 'pageSize'),
      ),
    ).thenAnswer((_) => Completer<pb.GetThreadResponse>().future);
  });

  tearDown(() => cubit.close());

  pb.PostView view({
    int photos = 1,
    String text = 'A harbour at dawn.',
    String contentType = '',
  }) {
    final v = postView(1, text: text);
    v.post.author.displayName = 'Harbour Daily';
    for (var i = 0; i < photos; i++) {
      v.post.media.add(
        common.MediaRef(
          url: 'https://cdn.example/p${i + 1}.jpg',
          thumbUrl: 'https://cdn.example/p${i + 1}_t.jpg',
          width: 1600,
          height: 900,
          contentType: contentType,
        ),
      );
    }
    return v;
  }

  Future<void> open(
    WidgetTester tester,
    pb.PostView v, {
    Set<String> features = const {'posts', 'engagement', 'replies'},
    Size size = _phone,
    double textScale = 1,
    FakeViewerPhotoIo? photoIo,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    when(() => posts.getPost(any())).thenAnswer((_) async => v);
    final onboarding = _Onboarding();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(userId: 'me', handle: 'me'),
        enabledFeatures: features,
      ),
    );
    final io = photoIo ?? FakeViewerPhotoIo();
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Timeline')),
        ),
        GoRoute(
          path: '/post/:id/photo/:index',
          builder: (_, state) => PostPhotoScreen(
            postId: state.pathParameters['id']!,
            index: int.parse(state.pathParameters['index']!),
            photoIo: io,
          ),
        ),
        GoRoute(
          path: '/post/:id',
          builder: (_, state) =>
              Scaffold(body: Text('POST ${state.pathParameters['id']}')),
        ),
        GoRoute(
          path: '/compose',
          builder: (_, s) => Scaffold(
            body: Text(
              'COMPOSE ${(s.extra! as ComposePhotoSeed).bytes.length}',
            ),
          ),
        ),
        GoRoute(
          path: '/compose/reply/:id',
          builder: (_, state) =>
              Scaffold(body: Text('REPLY ${state.uri.toString()}')),
        ),
        GoRoute(
          path: '/u/:id',
          builder: (_, state) =>
              Scaffold(body: Text('PROFILE ${state.pathParameters['id']}')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<PostsRepository>.value(value: posts),
          RepositoryProvider<GraphRepository>.value(value: graph),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(value: onboarding),
            BlocProvider<EngagementCubit>.value(value: cubit),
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
      ),
    );
    unawaited(router.push(AppRouter.postPhotoPath(postId(1), 1)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<void> tapPhoto(WidgetTester tester) async {
    await tester.tapAt(tester.getCenter(find.byType(PageView)));
    // Past the double-tap window, then the fade.
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 50));
    await settle(tester);
  }

  /// The viewer's location. It was pushed over the timeline, so it is the
  /// last match (the configuration's own uri stays at the root).
  String path() =>
      router.routerDelegate.currentConfiguration.last.matchedLocation;

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('More options'));
    await settle(tester);
  }

  testWidgets('status bar icons are light over the black stage', (
    tester,
  ) async {
    await open(tester, view());
    final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find
          .descendant(
            of: find.byType(PostPhotoScreen),
            matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          )
          .first,
    );
    expect(region.value.statusBarIconBrightness, Brightness.light);
    expect(region.value.statusBarColor, Colors.transparent);
    expect(region.value.statusBarBrightness, Brightness.dark);
    // The navigation bar is left as the app set it.
    expect(region.value.systemNavigationBarColor, isNull);
    expect(region.value.systemNavigationBarIconBrightness, isNull);
  });

  testWidgets('round Close and More options, no counter, no arrows', (
    tester,
  ) async {
    await open(tester, view(photos: 3));
    final close = find.byTooltip('Close media');
    final more = find.byTooltip('More options');
    expect(tester.getSize(close), const Size.square(44));
    expect(tester.getSize(more), const Size.square(44));
    expect(
      find.descendant(of: close, matching: findDz(DzIcons.back)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: more, matching: find.byIcon(Icons.more_vert)),
      findsOneWidget,
    );
    // Top start and top end, on one line.
    expect(tester.getCenter(close).dx, lessThan(390 / 2));
    expect(tester.getCenter(more).dx, greaterThan(390 / 2));
    expect(tester.getCenter(close).dy, tester.getCenter(more).dy);
    expect(find.text('1 of 3'), findsNothing);
    expect(find.byTooltip('Next image'), findsNothing);
    expect(find.byTooltip('Previous image'), findsNothing);
  });

  testWidgets('hiding the controls does not move or resize the photo', (
    tester,
  ) async {
    await open(tester, view());
    // The panel reports its height after a frame; give a photo kept above
    // it the time to move there.
    await settle(tester);
    final before = tester.getRect(find.byType(CachedNetworkImage).first);
    // Contained on the whole screen, centred.
    expect(before.width, 390);
    expect(before.center.dy, 844 / 2);
    await tapPhoto(tester);
    expect(tester.getRect(find.byType(CachedNetworkImage).first), before);
  });

  testWidgets('the strip shows for two or more photos and not for one', (
    tester,
  ) async {
    await open(tester, view(photos: 3));
    expect(find.byType(PhotoThumbStrip), findsOneWidget);
    await open(tester, view());
    expect(find.byType(PhotoThumbStrip), findsNothing);
  });

  testWidgets('the strip hides with the controls and while zoomed', (
    tester,
  ) async {
    await open(tester, view(photos: 3));
    await tapPhoto(tester);
    final ignoring = tester
        .widgetList<IgnorePointer>(
          find.ancestor(
            of: find.byType(PhotoThumbStrip),
            matching: find.byType(IgnorePointer),
          ),
        )
        .any((w) => w.ignoring);
    expect(ignoring, isTrue);
    await tapPhoto(tester);
    final at = tester.getCenter(find.byType(PageView));
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(at);
    await settle(tester);
    expect(find.byType(PhotoThumbStrip), findsNothing);
  });

  testWidgets('a thumbnail tap turns the page and the location', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester, view(photos: 3));
    await tester.tap(find.bySemanticsLabel('Photo 3 of 3'));
    // Frame by frame, as a device draws it: the page passes 2 on its way.
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await settle(tester);
    expect(path(), endsWith('/photo/3'));
    expect(tester.widget<PageView>(find.byType(PageView)).controller!.page, 2);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Photo 3 of 3')),
      isSemantics(isSelected: true),
    );
    semantics.dispose();
  });

  testWidgets("a swipe moves the strip's current thumbnail", (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, view(photos: 3));
    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await settle(tester);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Photo 2 of 3')),
      isSemantics(isSelected: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Photo 1 of 3')),
      isSemantics(isSelected: false),
    );
    semantics.dispose();
  });

  group('the ⋮ menu', () {
    testWidgets('⋮ menu: Save photo and View post; Save saves and says so', (
      tester,
    ) async {
      final fake = FakeViewerPhotoIo(saveAvailable: true);
      await open(tester, view(), photoIo: fake);
      await openMenu(tester);
      expect(find.text('Save photo'), findsOneWidget);
      expect(findDz(DzIcons.download), findsOneWidget);
      expect(find.text('View post'), findsOneWidget);
      expect(find.textContaining('Reply'), findsNothing);
      await tester.tap(find.text('Save photo'));
      await settle(tester);
      expect(fake.saved, hasLength(1));
      expect(find.text('Saved to gallery.'), findsOneWidget);
    });

    testWidgets('a photo that cannot be loaded says it could not save', (
      tester,
    ) async {
      final fake = FakeViewerPhotoIo(
        saveAvailable: true,
        loadError: Exception(),
      );
      await open(tester, view(), photoIo: fake);
      await openMenu(tester);
      await tester.tap(find.text('Save photo'));
      await settle(tester);
      expect(fake.saved, isEmpty);
      expect(
        find.text('Could not save the photo to your gallery.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('a save that throws at once says it could not save', (
      tester,
    ) async {
      final fake = FakeViewerPhotoIo(
        saveAvailable: true,
        saveError: const FormatException('Not an image.'),
      );
      await open(tester, view(), photoIo: fake);
      await openMenu(tester);
      await tester.tap(find.text('Save photo'));
      await settle(tester);
      expect(
        find.text('Could not save the photo to your gallery.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('no Save photo where saving is unavailable', (tester) async {
      await open(tester, view(), photoIo: FakeViewerPhotoIo());
      await openMenu(tester);
      expect(find.text('Save photo'), findsNothing);
      expect(find.text('View post'), findsOneWidget);
    });

    testWidgets('a GIF item: the menu has only View post', (tester) async {
      await open(
        tester,
        view(contentType: kGifContentType),
        photoIo: FakeViewerPhotoIo(saveAvailable: true),
      );
      await openMenu(tester);
      expect(find.text('Save photo'), findsNothing);
      expect(find.text('View post'), findsOneWidget);
    });
  });

  testWidgets('320 dp at text x2 with five photos: no overflow', (
    tester,
  ) async {
    await open(
      tester,
      view(
        photos: 5,
        text:
            'A long caption about the harbour at dawn, with boats, gulls, '
            'ropes, nets and the first light on the old quay.',
      ),
      features: const {'posts', 'engagement', 'replies', 'graph', 'media'},
      size: const Size(320, 640),
      textScale: 2,
    );
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(PhotoThumbStrip), findsOneWidget);
    expect(
      tester.getSize(find.byType(PhotoBottomPanel)).height,
      lessThanOrEqualTo(640 * kPhotoPanelMaxFraction),
    );
  });
}
