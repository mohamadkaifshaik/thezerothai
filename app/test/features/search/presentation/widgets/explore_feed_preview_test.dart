import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/share/native_share.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/features/search/presentation/bloc/explore_feed_cubit.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore_feed_grid.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore_feed_tile.dart';
import 'package:dzeroth/gen/dzeroth/engagement/v1/engagement.pb.dart' as eng;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/explore_feed_fixtures.dart';
import '../../../../support/fake_explore_feed_repository.dart';

class _MockEngagementRepository extends Mock implements EngagementRepository {}

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _FakeNativeShare implements NativeShare {
  @override
  bool get isAvailable => false;

  @override
  Future<NativeShareStatus> shareUrl(String url, {Rect? anchor}) async =>
      NativeShareStatus.completed;
}

const _allFlags = {'engagement'};

void main() {
  late _MockEngagementRepository repo;
  late _MockOnboarding onboarding;
  late FakeExploreFeedRepository feed;
  late ExploreFeedCubit cubit;
  late EngagementCubit engagement;
  late List<String> pushed;
  late List<MethodCall> haptics;

  setUp(() {
    repo = _MockEngagementRepository();
    onboarding = _MockOnboarding();
    feed = FakeExploreFeedRepository();
    cubit = ExploreFeedCubit(repository: feed);
    engagement = EngagementCubit(repository: repo);
    pushed = [];
    haptics = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') haptics.add(call);
          return null;
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    await cubit.close();
    await engagement.close();
  });

  eng.PostEngagement answer({bool liked = false, bool reposted = false}) =>
      eng.PostEngagement(likedByViewer: liked, repostedByViewer: reposted);

  void stubLike([Future<eng.PostEngagement> Function()? handler]) {
    when(
      () => repo.like(
        postId: any(named: 'postId'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) => (handler ?? () async => answer(liked: true))());
    when(
      () => repo.unlike(
        postId: any(named: 'postId'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async => answer());
    when(
      () => repo.repost(
        postId: any(named: 'postId'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async => answer(reposted: true));
  }

  /// The grid with [posts] loaded, in an app shell with the providers the real
  /// app has above its router.
  Future<void> pumpGrid(
    WidgetTester tester,
    List<pb.PostView> posts, {
    Set<String> features = _allFlags,
    Size size = const Size(360, 800),
    double textScale = 1.0,
    bool disableAnimations = false,
    bool shareLinks = true,
  }) async {
    feed.pages[null] = ExploreFeedPage(
      items: [
        for (final p in posts)
          ExploreFeedItem(post: p, source: ExploreFeedSource.recommended),
      ],
    );
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(enabledFeatures: features),
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            body: CustomScrollView(
              slivers: [ExploreFeedBody(cubit: cubit, onOpenEntry: (_) {})],
            ),
          ),
        ),
        GoRoute(
          path: '/u/:id',
          builder: (context, state) {
            pushed.add(state.uri.toString());
            return const Scaffold(body: Text('profile page'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ShareLinksScope(
        links: shareLinks
            ? ShareLinks(
                origin: 'https://dzeroth.com',
                nativeShare: _FakeNativeShare(),
              )
            : null,
        child: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(value: onboarding),
            BlocProvider<EngagementCubit>.value(value: engagement),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: buildAppTheme(brightness: Brightness.light),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
                disableAnimations: disableAnimations,
              ),
              child: child!,
            ),
          ),
        ),
      ),
    );
    await cubit.start();
    await tester.pumpAndSettle();
  }

  Future<void> openPreview(WidgetTester tester, {int tile = 0}) async {
    await tester.longPress(find.byType(ExploreFeedTile).at(tile));
    await tester.pumpAndSettle();
  }

  Finder item(String label) => find.bySemanticsLabel(label);
  Finder preview() => find.byKey(const ValueKey('explore-feed-preview'));

  group('the menu', () {
    testWidgets('opens with the five items and the author', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpGrid(tester, [exploreMediaPost(1)]);
      expect(preview(), findsNothing);
      await openPreview(tester);
      expect(preview(), findsOneWidget);
      for (final label in [
        'Like',
        'Share',
        'View profile',
        'Repost',
        'Not interested',
      ]) {
        expect(item(label), findsOneWidget, reason: label);
      }
      expect(find.text('Ada'), findsOneWidget);
      expect(find.text('@ada'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('every item is a button at least 48 dp tall', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpGrid(tester, [exploreMediaPost(1)]);
      await openPreview(tester);
      for (final label in [
        'Like',
        'Share',
        'View profile',
        'Repost',
        'Not interested',
      ]) {
        expect(
          tester.getSemantics(item(label)),
          isSemantics(label: label, isButton: true, hasTapAction: true),
        );
        final size = tester.getSize(
          find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
        );
        expect(size.height, greaterThanOrEqualTo(48), reason: label);
      }
      handle.dispose();
    });

    testWidgets('with engagement off, Like and Repost are absent', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpGrid(tester, [exploreMediaPost(1)], features: const {});
      await openPreview(tester);
      expect(item('Like'), findsNothing);
      expect(item('Repost'), findsNothing);
      expect(item('Share'), findsOneWidget);
      expect(item('View profile'), findsOneWidget);
      expect(item('Not interested'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a light haptic tick on open, and nothing on close', (
      tester,
    ) async {
      await pumpGrid(tester, [exploreMediaPost(1)]);
      await openPreview(tester);
      // Exactly one tick: the tile's own long-press feedback is off.
      expect(haptics.map((c) => c.arguments), [
        'HapticFeedbackType.selectionClick',
      ]);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(haptics, hasLength(1));
    });
  });

  group('Like and Repost', () {
    testWidgets('Like calls the repository once with the post id', (
      tester,
    ) async {
      stubLike();
      final post = exploreMediaPost(1);
      await pumpGrid(tester, [post]);
      await openPreview(tester);
      await tester.tap(find.text('Like'));
      await tester.pumpAndSettle();
      verify(
        () => repo.like(
          postId: post.post.postId,
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).called(1);
      verifyNever(
        () => repo.unlike(
          postId: any(named: 'postId'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      );
      expect(preview(), findsNothing);
    });

    testWidgets('a liked post offers Unlike, which unlikes once', (
      tester,
    ) async {
      stubLike();
      final post = exploreMediaPost(1)..likedByViewer = true;
      await pumpGrid(tester, [post]);
      await openPreview(tester);
      expect(find.text('Like'), findsNothing);
      await tester.tap(find.text('Unlike'));
      await tester.pumpAndSettle();
      verify(
        () => repo.unlike(
          postId: post.post.postId,
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).called(1);
      verifyNever(
        () => repo.like(
          postId: any(named: 'postId'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      );
    });

    testWidgets('Repost reposts once, and a reposted post offers Undo repost', (
      tester,
    ) async {
      stubLike();
      final post = exploreMediaPost(1);
      await pumpGrid(tester, [post]);
      await openPreview(tester);
      await tester.tap(find.text('Repost'));
      await tester.pumpAndSettle();
      verify(
        () => repo.repost(
          postId: post.post.postId,
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).called(1);
      expect(preview(), findsNothing);
      // The session overlay now knows it is reposted.
      await openPreview(tester);
      expect(find.text('Undo repost'), findsOneWidget);
    });

    testWidgets('a failed like is told in a snackbar, never swallowed', (
      tester,
    ) async {
      stubLike(() async => throw const UnknownApiException('boom'));
      await pumpGrid(tester, [exploreMediaPost(1)]);
      await openPreview(tester);
      await tester.tap(find.text('Like'));
      await tester.pumpAndSettle();
      expect(preview(), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(engagement.state.failure, isNull);
    });
  });

  group('Share, View profile and Not interested', () {
    testWidgets('Share closes the preview and opens the share menu', (
      tester,
    ) async {
      await pumpGrid(tester, [exploreMediaPost(1)]);
      await openPreview(tester);
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      expect(preview(), findsNothing);
      expect(find.text('Copy link'), findsOneWidget);
    });

    testWidgets('without share links there is no Share item', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpGrid(tester, [exploreMediaPost(1)], shareLinks: false);
      await openPreview(tester);
      expect(item('Share'), findsNothing);
      handle.dispose();
    });

    testWidgets("View profile closes the preview and opens the author's page", (
      tester,
    ) async {
      await pumpGrid(tester, [exploreMediaPost(7)]);
      await openPreview(tester);
      await tester.tap(find.text('View profile'));
      await tester.pumpAndSettle();
      expect(preview(), findsNothing);
      expect(pushed, ['/u/u7']);
      expect(find.text('profile page'), findsOneWidget);
    });

    testWidgets('Not interested closes and drops the tile, asking nothing', (
      tester,
    ) async {
      await pumpGrid(tester, [exploreMediaPost(1), exploreMediaPost(2)]);
      final hidden = exploreMediaPost(1).post.postId;
      await openPreview(tester);
      await tester.tap(find.text('Not interested'));
      await tester.pumpAndSettle();
      expect(preview(), findsNothing);
      expect(
        cubit.state.entries.map((e) => e.tile.postId),
        isNot(contains(hidden)),
      );
      expect(cubit.state.entries, hasLength(1));
      expect(find.byType(ExploreFeedTile), findsOneWidget);
      verifyZeroInteractions(repo);
    });
  });

  group('dismissing', () {
    testWidgets('Back closes it', (tester) async {
      await pumpGrid(tester, [exploreMediaPost(1)]);
      await openPreview(tester);
      expect(preview(), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(preview(), findsNothing);
      expect(find.byType(ExploreFeedTile), findsOneWidget);
    });

    testWidgets('a tap outside closes it, doing nothing', (tester) async {
      await pumpGrid(tester, [exploreMediaPost(1)]);
      await openPreview(tester);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(preview(), findsNothing);
      verifyZeroInteractions(repo);
      expect(cubit.state.entries, hasLength(1));
    });

    testWidgets('a tap under the status bar or the gesture bar closes it', (
      tester,
    ) async {
      // Insets in physical pixels; the rig draws at 1 px per dp.
      tester.view.padding = const FakeViewPadding(top: 40, bottom: 30);
      for (final at in const [Offset(180, 10), Offset(180, 790)]) {
        await pumpGrid(tester, [exploreMediaPost(1)]);
        await openPreview(tester);
        expect(preview(), findsOneWidget);
        await tester.tapAt(at);
        await tester.pumpAndSettle();
        expect(preview(), findsNothing, reason: '$at');
      }
      verifyZeroInteractions(repo);
    });
  });

  group('the media', () {
    testWidgets('a picture shows its thumbnail', (tester) async {
      await pumpGrid(tester, [exploreMediaPost(1)]);
      await openPreview(tester);
      expect(
        find.descendant(
          of: preview(),
          matching: find.byType(CachedNetworkImage),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.volume_off), findsNothing);
    });

    testWidgets('a video shows its still with a mute glyph', (tester) async {
      await pumpGrid(tester, [exploreMediaPost(1, contentType: 'video/mp4')]);
      await openPreview(tester);
      expect(
        find.descendant(
          of: preview(),
          matching: find.byType(CachedNetworkImage),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: preview(), matching: find.byIcon(Icons.volume_off)),
        findsOneWidget,
      );
    });

    testWidgets('a sensitive video shows the placeholder, not the thumbnail', (
      tester,
    ) async {
      await pumpGrid(tester, [
        exploreMediaPost(1, contentType: 'video/mp4', videoLabels: 1),
      ]);
      await openPreview(tester);
      expect(
        find.descendant(
          of: preview(),
          matching: find.byType(CachedNetworkImage),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: preview(),
          matching: find.byIcon(Icons.visibility_off_outlined),
        ),
        findsOneWidget,
      );
    });
  });

  group('motion and size', () {
    testWidgets('it animates in by default', (tester) async {
      await pumpGrid(tester, [exploreMediaPost(1)]);
      await openPreview(tester);
      final route = ModalRoute.of(tester.element(find.text('Like')))!;
      expect(route.transitionDuration, greaterThan(Duration.zero));
    });

    testWidgets('with reduced motion the transition has no duration', (
      tester,
    ) async {
      await pumpGrid(tester, [exploreMediaPost(1)], disableAnimations: true);
      await tester.longPress(find.byType(ExploreFeedTile).first);
      await tester.pump();
      await tester.pump();
      expect(preview(), findsOneWidget);
      final route = ModalRoute.of(tester.element(find.text('Like')))!;
      expect(route.transitionDuration, Duration.zero);
      expect(route.reverseTransitionDuration, Duration.zero);
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('fits a 360 x 640 phone at text scale $scale', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await pumpGrid(
          tester,
          [exploreMediaPost(1, displayName: 'Ada Lovelace-Byron of Somewhere')],
          size: const Size(360, 640),
          textScale: scale,
        );
        await openPreview(tester);
        expect(tester.takeException(), isNull);
        expect(preview(), findsOneWidget);
        // Everything is reachable: the menu may scroll, never overflow.
        final card = tester.getRect(preview());
        expect(card.left, greaterThanOrEqualTo(0));
        expect(card.right, lessThanOrEqualTo(360));
        await tester.ensureVisible(find.text('Not interested'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    }
  });
}
