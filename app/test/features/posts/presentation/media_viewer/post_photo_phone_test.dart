import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/overlays/sheet_option_row.dart';
import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart'
    show kGifContentType, kVideoContentType;
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/domain/compose_photo_seed.dart';
import 'package:dzeroth/features/posts/presentation/media_viewer/post_photo_screen.dart';
import 'package:dzeroth/features/posts/presentation/media_viewer/photo_bottom_panel.dart';
import 'package:dzeroth/features/posts/presentation/media_viewer/photo_thumb_strip.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as gpb;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/helpers/dz_finders.dart';
import '../../../../support/fakes/photo_viewer_fakes.dart';
import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/helpers/geometry.dart';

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
    // Resolve chrome calls in the same fake clock that issued them. The
    // system-bar tests replace this handler with their recording handler.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async => null,
        );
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
    List<String>? types,
  }) {
    final v = postView(1, text: text);
    v.post.author.displayName = 'Harbour Daily';
    // [types]: one item of each content type, in order (a mixed post).
    final kinds = types ?? List.filled(photos, contentType);
    for (var i = 0; i < kinds.length; i++) {
      v.post.media.add(
        common.MediaRef(
          url: 'https://cdn.example/p${i + 1}.jpg',
          thumbUrl: 'https://cdn.example/p${i + 1}_t.jpg',
          width: 1600,
          height: 900,
          contentType: kinds[i],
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

  testWidgets('the photo decodes at twice its fitted size, not the original '
      '(F8)', (tester) async {
    await open(tester, view());
    final shown = tester
        .widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage))
        .where((i) => i.imageUrl == 'https://cdn.example/p1.jpg');
    expect(shown, isNotEmpty);
    // 1600 x 900 fitted to a 390 dp wide phone at 1x is 390 px wide: decode
    // 780 px (sharp to 2x zoom) instead of all 1600.
    for (final image in shown) {
      expect(image.memCacheWidth, 780);
    }
  });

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

  testWidgets('wider than a phone the viewer leaves the status bar alone', (
    tester,
  ) async {
    await open(tester, view(), size: const Size(700, 900));
    expect(
      find.descendant(
        of: find.byType(PostPhotoScreen),
        matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
      ),
      findsNothing,
    );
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
      find.descendant(of: close, matching: find.byIcon(Icons.arrow_back)),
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

  testWidgets("Close and More options sit X's 20 dp in from the sides", (
    tester,
  ) async {
    await open(tester, view());
    final close = tester.getRect(find.byTooltip('Close media'));
    final more = tester.getRect(find.byTooltip('More options'));
    expect(close.left, 20);
    expect(390 - more.right, 20);
    // 10 dp down from the safe area's top (0 here), as before.
    expect(close.top, 10);
    expect(more.top, 10);
  });

  testWidgets('a page turn is announced as "Photo N of M"', (tester) async {
    await open(tester, view(photos: 3));
    tester.takeAnnouncements();
    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await settle(tester);
    expect(
      tester.takeAnnouncements().map((a) => a.message),
      contains('Photo 2 of 3'),
    );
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
    // Finish the shared SystemChrome release inside this test's fake clock.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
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
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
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

    testWidgets("X's menu: near-black, no border, regular labels, under ⋮", (
      tester,
    ) async {
      await open(
        tester,
        view(),
        photoIo: FakeViewerPhotoIo(saveAvailable: true),
      );
      await openMenu(tester);
      final menu = find
          .ancestor(of: find.text('View post'), matching: find.byType(Material))
          .first;
      final material = tester.widget<Material>(menu);
      expect(material.color, const Color(0xFF0B0B0C));
      final shape = material.shape! as RoundedRectangleBorder;
      expect(shape.side, BorderSide.none);
      for (final label in ['Save photo', 'View post']) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(label),
        );
        expect(paragraph.text.style?.fontWeight, FontWeight.w400);
      }
      // It drops below the button instead of covering it, flush under the
      // circle as on X.
      final button = tester.getRect(find.byTooltip('More options'));
      expect(tester.getRect(menu).top, greaterThanOrEqualTo(button.bottom));
      expect(tester.getRect(menu).top, closeTo(button.bottom, 1));
    });

    testWidgets('the entry chosen runs even if Save turns up while the menu '
        'is open', (tester) async {
      final fake = FakeViewerPhotoIo(saveAvailable: true)
        ..canSaveGate = Completer<bool>();
      await open(tester, view(), photoIo: fake);
      await openMenu(tester);
      expect(find.text('Save photo'), findsNothing);
      fake.canSaveGate!.complete(true);
      await tester.pump();
      await tester.tap(find.text('View post'));
      await settle(tester);
      expect(fake.saved, isEmpty);
      expect(find.text('POST ${postId(1)}'), findsOneWidget);
    });

    testWidgets('a save still says how it went after the viewer closed', (
      tester,
    ) async {
      final fake = FakeViewerPhotoIo(saveAvailable: true)
        ..saveGate = Completer<void>();
      await open(tester, view(), photoIo: fake);
      await openMenu(tester);
      await tester.tap(find.text('Save photo'));
      await settle(tester);
      await tester.tap(find.byTooltip('Close media'));
      await settle(tester);
      expect(find.byType(PostPhotoScreen), findsNothing);
      fake.saveGate!.complete();
      await settle(tester);
      expect(fake.saved, hasLength(1));
      expect(find.text('Saved to gallery.'), findsOneWidget);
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

  group('swipe to close and the hold sheet', () {
    const sheetFeatures = {'posts', 'engagement', 'replies', 'media'};
    final photo = find.byType(PageView);

    FakeViewerPhotoIo everything({Object? loadError}) => FakeViewerPhotoIo(
      saveAvailable: true,
      shareAvailable: true,
      loadError: loadError,
    );

    Future<void> hold(WidgetTester tester) async {
      await tester.longPress(photo);
      await settle(tester);
    }

    testWidgets('a swipe down past 120 dp closes the viewer', (tester) async {
      await open(tester, view());
      await tester.drag(photo, const Offset(0, 200));
      await settle(tester);
      expect(find.text('Timeline'), findsOneWidget);
      expect(find.byType(PostPhotoScreen), findsNothing);
    });

    testWidgets('a swipe up closes it too', (tester) async {
      await open(tester, view());
      await tester.drag(photo, const Offset(0, -200));
      await settle(tester);
      expect(find.text('Timeline'), findsOneWidget);
    });

    testWidgets('a short swipe springs back', (tester) async {
      await open(tester, view());
      await settle(tester);
      final image = find.byType(CachedNetworkImage).first;
      final before = tester.getRect(image);
      final gesture = await tester.startGesture(tester.getCenter(photo));
      await gesture.moveBy(const Offset(0, 20));
      await gesture.moveBy(const Offset(0, 40));
      await tester.pump();
      // The photo follows the finger.
      expect(tester.getRect(image).top, greaterThan(before.top));
      await gesture.up();
      await settle(tester);
      expect(find.byType(PostPhotoScreen), findsOneWidget);
      expect(tester.getRect(image), before);
    });

    testWidgets('a short drag (the tester helper) springs back', (
      tester,
    ) async {
      await open(tester, view());
      await settle(tester);
      final image = find.byType(CachedNetworkImage).first;
      final before = tester.getRect(image);
      await tester.drag(photo, const Offset(0, 60));
      await settle(tester);
      expect(find.byType(PostPhotoScreen), findsOneWidget);
      expect(tester.getRect(image), before);
    });

    testWidgets('a fast flick closes it', (tester) async {
      await open(tester, view());
      await tester.fling(photo, const Offset(0, 60), 1000);
      await settle(tester);
      expect(find.text('Timeline'), findsOneWidget);
    });

    testWidgets('under reduced motion the photo stays put but a swipe '
        'still closes', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await open(tester, view());
      final image = find.byType(CachedNetworkImage).first;
      final before = tester.getRect(image);
      final gesture = await tester.startGesture(tester.getCenter(photo));
      await gesture.moveBy(const Offset(0, 20));
      await gesture.moveBy(const Offset(0, 40));
      await tester.pump();
      expect(tester.getRect(image), before);
      await gesture.up();
      await settle(tester);
      expect(find.byType(PostPhotoScreen), findsOneWidget);
      await tester.drag(photo, const Offset(0, 200));
      await settle(tester);
      expect(find.text('Timeline'), findsOneWidget);
    });

    testWidgets('zoomed in, a vertical drag pans and never closes', (
      tester,
    ) async {
      await open(tester, view());
      final at = tester.getCenter(photo);
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(at);
      await settle(tester);
      await tester.drag(photo, const Offset(0, 300));
      await settle(tester);
      expect(find.byType(PostPhotoScreen), findsOneWidget);
      await tester.fling(photo, const Offset(0, 300), 3000);
      await settle(tester);
      expect(find.byType(PostPhotoScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('a page turn onto a video during the spring-back leaves the '
        'stage black', (tester) async {
      await open(tester, view(types: const ['', kVideoContentType]));
      await settle(tester);
      final gesture = await tester.startGesture(tester.getCenter(photo));
      await gesture.moveBy(const Offset(0, 20));
      await gesture.moveBy(const Offset(0, 40));
      await tester.pump();
      await gesture.up();
      // The spring-back has started; the arrow turns the page under it.
      await tester.pump(const Duration(milliseconds: 16));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await settle(tester);
      expect(path(), endsWith('/photo/2'));
      final stage = tester.widget<Scaffold>(
        find
            .descendant(
              of: find.byType(PostPhotoScreen),
              matching: find.byType(Scaffold),
            )
            .first,
      );
      expect(stage.backgroundColor, AppColors.photoBackground);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('a sideways swipe still turns the page', (tester) async {
      await open(tester, view(photos: 3));
      await tester.drag(photo, const Offset(-300, 0));
      await settle(tester);
      expect(path(), endsWith('/photo/2'));
      expect(find.byType(PostPhotoScreen), findsOneWidget);
    });

    testWidgets('closing by swipe with the controls hidden restores the '
        'system bars', (tester) async {
      final uiModes = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
            uiModes.add(call.arguments as String);
          } else if (call.method == 'SystemChrome.setEnabledSystemUIOverlays') {
            uiModes.add('manual ${call.arguments}');
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await open(tester, view());
      await tapPhoto(tester);
      expect(uiModes.last, 'SystemUiMode.immersiveSticky');
      await tester.drag(photo, const Offset(0, 200));
      await settle(tester);
      expect(find.text('Timeline'), findsOneWidget);
      expect(uiModes.last, startsWith('manual'));
      expect(uiModes.last, contains('SystemUiOverlay.top'));
      expect(uiModes.last, contains('SystemUiOverlay.bottom'));
    });

    testWidgets('Post Photo with the controls hidden brings the system bars '
        'back before the composer', (tester) async {
      final uiModes = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
            uiModes.add(call.arguments as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await open(
        tester,
        view(),
        features: sheetFeatures,
        photoIo: everything(),
      );
      await tapPhoto(tester);
      expect(uiModes.last, 'SystemUiMode.immersiveSticky');
      await hold(tester);
      await tester.tap(find.text('Post Photo'));
      await settle(tester);
      expect(find.text('COMPOSE 4'), findsOneWidget);
      expect(uiModes.last, 'SystemUiMode.edgeToEdge');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('holding the photo opens the sheet and keeps the controls', (
      tester,
    ) async {
      await open(
        tester,
        view(),
        features: sheetFeatures,
        photoIo: everything(),
      );
      await hold(tester);
      expect(find.text('Post Photo'), findsOneWidget);
      expect(find.text('Save Photo'), findsOneWidget);
      expect(find.text('Share'), findsOneWidget);
      expect(findDz(DzIcons.compose), findsOneWidget);
      expect(findDz(DzIcons.share), findsOneWidget);
      // The sheet's barrier covers the viewer while it is up; once it is
      // dismissed, the controls are still there (the hold did not hide them).
      await tester.tapAt(const Offset(195, 40));
      await settle(tester);
      expect(find.text('Post Photo'), findsNothing);
      expect(find.byTooltip('Close media').hitTestable(), findsOneWidget);
    });

    testWidgets("the sheet's rows are the app's sheet rows: 56 dp apart, as "
        "the video viewer's", (tester) async {
      await open(
        tester,
        view(),
        features: sheetFeatures,
        photoIo: everything(),
      );
      await hold(tester);
      Rect row(String label) => tester.getRect(
        find.ancestor(
          of: find.text(label),
          matching: find.byType(SheetOptionRow),
        ),
      );
      expect(row('Post Photo').height, 56);
      expect(row('Save Photo').top - row('Post Photo').top, 56);
      expect(row('Share').top - row('Save Photo').top, 56);
      // The video viewer's inset: the icons 16 dp in.
      for (final icon in [DzIcons.compose, DzIcons.download, DzIcons.share]) {
        expect(tester.getRect(findDz(icon)).left, 16);
      }
      // The viewers' black sheet.
      final sheet = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(sheet.color, AppPhotoPanel.menu);
    });

    testWidgets('a mixed post: Save and the hold sheet follow the item', (
      tester,
    ) async {
      Future<void> closeMenu() async {
        await tester.tapAt(const Offset(195, 400));
        await settle(tester);
      }

      await open(
        tester,
        view(types: const ['', kGifContentType, '']),
        features: sheetFeatures,
        photoIo: everything(),
      );
      await openMenu(tester);
      expect(find.text('Save photo'), findsOneWidget);
      await closeMenu();
      // Page 2 is the GIF: no Save photo, and a hold opens nothing.
      await tester.drag(photo, const Offset(-300, 0));
      await settle(tester);
      expect(path(), endsWith('/photo/2'));
      await openMenu(tester);
      expect(find.text('Save photo'), findsNothing);
      expect(find.text('View post'), findsOneWidget);
      await closeMenu();
      await hold(tester);
      expect(find.byType(BottomSheet), findsNothing);
      // Page 3 is a photo again.
      await tester.drag(photo, const Offset(-300, 0));
      await settle(tester);
      expect(path(), endsWith('/photo/3'));
      await openMenu(tester);
      expect(find.text('Save photo'), findsOneWidget);
      await closeMenu();
      await hold(tester);
      expect(find.text('Post Photo'), findsOneWidget);
    });

    testWidgets('while the photo loads for Post Photo, another hold opens '
        'nothing', (tester) async {
      final fake = everything()..bytesGate = Completer<void>();
      await open(tester, view(), features: sheetFeatures, photoIo: fake);
      await hold(tester);
      await tester.tap(find.text('Post Photo'));
      await settle(tester);
      await hold(tester);
      expect(find.byType(BottomSheet), findsNothing);
      fake.bytesGate!.complete();
      await settle(tester);
      expect(fake.loads, 1);
      expect(find.text('COMPOSE 4'), findsOneWidget);
    });

    testWidgets('Post Photo opens a new post with the photo', (tester) async {
      await open(
        tester,
        view(),
        features: sheetFeatures,
        photoIo: everything(),
      );
      await hold(tester);
      await tester.tap(find.text('Post Photo'));
      await settle(tester);
      expect(find.text('COMPOSE 4'), findsOneWidget);
      expect(path(), AppRouter.composePath);
    });

    testWidgets('Share shares the photo', (tester) async {
      final fake = everything();
      await open(tester, view(), features: sheetFeatures, photoIo: fake);
      await hold(tester);
      await tester.tap(find.text('Share'));
      await settle(tester);
      expect(fake.shared, hasLength(1));
      expect(find.byType(PostPhotoScreen), findsOneWidget);
    });

    testWidgets('Save Photo saves and says so', (tester) async {
      final fake = everything();
      await open(tester, view(), features: sheetFeatures, photoIo: fake);
      await hold(tester);
      await tester.tap(find.text('Save Photo'));
      await settle(tester);
      expect(fake.saved, hasLength(1));
      expect(find.text('Saved to gallery.'), findsOneWidget);
    });

    testWidgets('a photo that cannot be loaded says so', (tester) async {
      final fake = everything(loadError: Exception());
      await open(tester, view(), features: sheetFeatures, photoIo: fake);
      await hold(tester);
      await tester.tap(find.text('Post Photo'));
      await settle(tester);
      expect(find.text('Could not load the photo.'), findsOneWidget);
      expect(find.textContaining('COMPOSE'), findsNothing);
      expect(tester.takeException(), isNull);
      // Share says the same and shares nothing.
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
      await hold(tester);
      await tester.tap(find.text('Share'));
      await settle(tester);
      expect(fake.shared, isEmpty);
      expect(find.text('Could not load the photo.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a GIF item: holding opens nothing', (tester) async {
      await open(
        tester,
        view(contentType: kGifContentType),
        features: sheetFeatures,
        photoIo: everything(),
      );
      await hold(tester);
      expect(find.text('Post Photo'), findsNothing);
      expect(find.text('Share'), findsNothing);
      // Nor does the hold hide the controls.
      expect(find.byTooltip('Close media').hitTestable(), findsOneWidget);
    });

    testWidgets('no Save Photo where saving is unavailable; no Post Photo '
        'without media', (tester) async {
      await open(
        tester,
        view(),
        photoIo: FakeViewerPhotoIo(shareAvailable: true),
      );
      await hold(tester);
      expect(find.text('Share'), findsOneWidget);
      expect(find.text('Save Photo'), findsNothing);
      expect(find.text('Post Photo'), findsNothing);
    });

    testWidgets('a hold with nothing to offer opens nothing and keeps the '
        'controls', (tester) async {
      await open(tester, view(), photoIo: FakeViewerPhotoIo());
      await hold(tester);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byTooltip('Close media').hitTestable(), findsOneWidget);
    });

    testWidgets('the photo offers the hold to screen readers', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(
        tester,
        view(photos: 2),
        features: sheetFeatures,
        photoIo: everything(),
      );
      final node = tester.getSemantics(find.bySemanticsLabel('Image 1 of 2'));
      expect(
        node,
        isSemantics(
          hasTapAction: true,
          hasLongPressAction: true,
          customActions: [const CustomSemanticsAction(label: 'Next photo')],
        ),
      );
      semantics.dispose();
    });
  });

  testWidgets("the reply bar is X's: 55 dp tall, 8 dp from the sides, "
      'outlined', (tester) async {
    await open(tester, view());
    await settle(tester);
    final bar = find.byKey(const ValueKey('photo-reply-bar'));
    final rect = tester.getRect(bar);
    expect(rect.height, 55);
    expect(rect.left, 8);
    expect(390 - rect.right, 8);
    final decoration =
        tester.widget<DecoratedBox>(bar).decoration as BoxDecoration;
    expect(decoration.color, AppPhotoPanel.replyBar);
    final border = decoration.border! as Border;
    expect(border.top.color, const Color(0xFF2F3336));
    expect(border.isUniform, isTrue);
    // Its buttons keep 48 dp tap areas.
    expectMinTarget(tester, find.byTooltip('Expand reply'));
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
