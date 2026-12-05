import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/domain/reply_start.dart';
import 'package:dzeroth/features/posts/presentation/post_photo_screen.dart';
import 'package:dzeroth/features/posts/presentation/widgets/photo_bottom_panel.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as gpb;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart'
    show ReplyPermission;
import 'package:dzeroth/core/icons/dz_icon.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/shared/widgets/post/post_action_bar.dart';
import 'package:dzeroth/shared/widgets/primitives/app_avatar.dart';
import 'package:dzeroth/shared/widgets/user/follow_button.dart';
import 'package:dzeroth/shared/widgets/user/follow_pill.dart';
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/dz_finders.dart';
import '../../../support/posts_fixtures.dart';

class _Posts extends Mock implements PostsRepository {}

class _Engagement extends Mock implements EngagementRepository {}

class _Graph extends Mock implements GraphRepository {}

class _Onboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

const _phone = Size(390, 844);

/// Past the phone breakpoint, below the details pane: the X-style panel.
const _wide = Size(700, 900);
const _longText =
    'A long caption about the harbour at dawn, with boats, gulls, ropes, '
    'nets, a cold wind off the water and the first light on the old quay, '
    'told over more than two lines at phone width so it must be clamped.';

/// The viewer's bottom panel from 600 dp (X's phone app): author row, clamped
/// text, action row and the "Post your reply" bar; and below 600 dp the phone
/// viewer of screen 37 (header bar, ALT, footer, More options).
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
    String text = 'A harbour at dawn.',
    String authorId = 'u1',
    bool liked = false,
    bool reposted = false,
    bool verified = false,
    bool subscriber = false,
    ReplyPermission? permission,
    List<String> alts = const [''],
  }) {
    final v = postView(1, text: text, authorId: authorId);
    v.post.author
      ..displayName = 'Harbour Daily'
      ..verified = verified
      ..subscriptionVerified = subscriber;
    for (var i = 0; i < alts.length; i++) {
      v.post.media.add(
        common.MediaRef(
          url: 'https://cdn.example/p${i + 1}.jpg',
          thumbUrl: 'https://cdn.example/p${i + 1}_t.jpg',
          width: 1600,
          height: 900,
          altText: alts[i],
        ),
      );
    }
    v
      ..likedByViewer = liked
      ..repostedByViewer = reposted;
    if (permission != null) v.viewerReplyPermission = permission;
    return v;
  }

  Future<void> open(
    WidgetTester tester,
    pb.PostView v, {
    Set<String> features = const {'posts', 'engagement', 'replies'},
    Size size = _wide,
    double textScale = 1,
    ShareLinks? shareLinks,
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
          ),
        ),
        GoRoute(
          path: '/post/:id',
          builder: (_, state) =>
              Scaffold(body: Text('POST ${state.pathParameters['id']}')),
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
    final app = MultiRepositoryProvider(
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
    );
    await tester.pumpWidget(
      shareLinks == null ? app : ShareLinksScope(links: shareLinks, child: app),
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
    // The panel reports a new height after a frame; the photo then moves.
    await tester.pump(const Duration(milliseconds: 600));
  }

  group('author row', () {
    testWidgets('shows the name, the grey handle and the badge', (
      tester,
    ) async {
      await open(tester, view(verified: true));
      expect(find.text('Harbour Daily'), findsOneWidget);
      expect(find.text('@hu1'), findsOneWidget);
      expect(find.byIcon(Icons.verified), findsOneWidget);
      final handle = tester.widget<Text>(find.text('@hu1'));
      expect(handle.style?.color, AppPhotoPanel.muted);
      final name = tester.widget<Text>(find.text('Harbour Daily'));
      expect(name.style?.fontWeight, FontWeight.w700);
    });

    testWidgets('no badge for an unverified author', (tester) async {
      await open(tester, view());
      expect(find.byIcon(Icons.verified), findsNothing);
    });

    testWidgets('a brand has the teal tick, a subscriber the blue one, at '
        'the panel size', (tester) async {
      await open(tester, view(verified: true, subscriber: true));
      expect(
        tester.widget<VerifiedBadge>(find.byType(VerifiedBadge)).kind,
        VerifiedKind.brand,
      );
      await open(tester, view(subscriber: true));
      final badge = tester.widget<VerifiedBadge>(find.byType(VerifiedBadge));
      expect(badge.kind, VerifiedKind.person);
      expect(badge.size, AppIconSize.sm);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.verified)).color,
        AppPhotoPanel.verified,
      );
    });

    testWidgets('a tap on the name opens the profile', (tester) async {
      await open(tester, view());
      await tester.tap(find.text('Harbour Daily'));
      await settle(tester);
      expect(find.text('PROFILE u1'), findsOneWidget);
    });

    testWidgets('Follow is the shared button, shown with graph on for '
        'another author', (tester) async {
      await open(
        tester,
        view(),
        features: const {'posts', 'engagement', 'replies', 'graph'},
      );
      expect(find.byType(FollowButton), findsOneWidget);
      expect(find.text('Follow'), findsOneWidget);
    });

    testWidgets('on a cache miss the relationship is loaded, a pill-sized gap '
        'shows meanwhile', (tester) async {
      final pending = Completer<gpb.Relationship>();
      when(() => graph.relationshipFor(any()))
          .thenAnswer((_) => pending.future);
      await open(
        tester,
        view(),
        features: const {'posts', 'engagement', 'replies', 'graph'},
      );
      expect(find.byType(FollowButton), findsNothing);
      final gap = tester.getSize(
        find.byKey(const ValueKey('follow-placeholder')),
      );
      expect(gap, const Size(77, 32));
      pending.complete(gpb.Relationship(userId: 'u1'));
      await settle(tester);
      expect(find.byKey(const ValueKey('follow-placeholder')), findsNothing);
      expect(find.byType(FollowButton), findsOneWidget);
    });

    testWidgets('a followed author shows Following from the load', (
      tester,
    ) async {
      when(() => graph.relationshipFor(any())).thenAnswer(
        (_) async => gpb.Relationship(
          userId: 'u1',
          followState: gpb.FollowState.FOLLOW_STATE_FOLLOWING,
        ),
      );
      await open(
        tester,
        view(),
        features: const {'posts', 'engagement', 'replies', 'graph'},
      );
      expect(find.text('Following'), findsOneWidget);
    });

    testWidgets('a failed load draws no pill', (tester) async {
      when(() => graph.relationshipFor(any())).thenThrow(Exception('offline'));
      await open(
        tester,
        view(),
        features: const {'posts', 'engagement', 'replies', 'graph'},
      );
      expect(find.byType(FollowButton), findsNothing);
      expect(find.byKey(const ValueKey('follow-placeholder')), findsNothing);
    });

    testWidgets('a cached relationship needs no load', (tester) async {
      when(() => graph.cached(any()))
          .thenReturn(gpb.Relationship(userId: 'u1'));
      await open(
        tester,
        view(),
        features: const {'posts', 'engagement', 'replies', 'graph'},
      );
      verifyNever(() => graph.relationshipFor(any()));
      expect(find.byType(FollowButton), findsOneWidget);
    });

    testWidgets('Follow is hidden on the viewer\'s own post', (tester) async {
      await open(
        tester,
        view(authorId: 'me'),
        features: const {'posts', 'engagement', 'replies', 'graph'},
      );
      expect(find.byType(FollowButton), findsNothing);
    });

    testWidgets('Follow is hidden when graph is off', (tester) async {
      await open(tester, view());
      expect(find.byType(FollowButton), findsNothing);
    });
  });

  testWidgets('View post has its own glyph, not the Reply one', (tester) async {
    await open(tester, view());
    expect(find.byIcon(Icons.open_in_new), findsOneWidget);
    // Reply in the row is the design's own icon, so the Material chat glyph
    // is gone and View post's is the only chat-like one.
    expect(find.byIcon(Icons.chat_bubble_outline), findsNothing);
    expect(findDz(DzIcons.reply), findsOneWidget);
  });

  group('post text', () {
    testWidgets('short text is shown whole, with no Show more', (tester) async {
      await open(tester, view());
      expect(find.text('A harbour at dawn.'), findsOneWidget);
      expect(find.text('Show more'), findsNothing);
    });

    testWidgets('long text is clamped to two lines; Show more expands it '
        'in place', (tester) async {
      await open(tester, view(text: _longText));
      var text = tester.widget<Text>(find.text(_longText));
      expect(text.maxLines, 2);
      expect(text.style?.color, AppColors.onPhotoBackground);
      expect(text.style?.fontSize, 15);
      expect(find.text('Show more'), findsOneWidget);
      // The teal accent of the app, not X blue.
      expect(
        tester.widget<Text>(find.text('Show more')).style?.color,
        AppPalette.tealElectric,
      );

      await tester.tap(find.text('Show more'));
      await tester.pump();
      text = tester.widget<Text>(find.text(_longText));
      expect(text.maxLines, isNull);
      expect(find.text('Show more'), findsNothing);
    });

    testWidgets('a post with no text draws no text line', (tester) async {
      await open(tester, view(text: ' '));
      expect(find.text('Show more'), findsNothing);
      // Only the author row, actions and reply bar remain.
      expect(find.textContaining('harbour'), findsNothing);
    });
  });

  group('action row', () {
    // The viewer has its own chat glyph (View post) beside the row's.
    Finder inRow(IconData icon) => find.descendant(
      of: find.byType(PostActionBar),
      matching: byActionIcon(icon),
    );
    Color iconColor(WidgetTester tester, IconData icon) =>
        tester.widget<DzIcon>(inRow(icon)).color!;

    testWidgets('idle: outline glyphs in grey, 22 dp', (tester) async {
      await open(tester, view());
      for (final icon in [
        Icons.chat_bubble_outline,
        Icons.repeat,
        Icons.favorite_border,
      ]) {
        expect(iconColor(tester, icon), AppPhotoPanel.muted);
        expect(tester.widget<DzIcon>(inRow(icon)).size, 22);
      }
    });

    testWidgets('liked is a pink filled heart', (tester) async {
      await open(tester, view(liked: true));
      expect(byActionIcon(Icons.favorite_border), findsNothing);
      expect(iconColor(tester, Icons.favorite), AppPhotoPanel.liked);
      expect(AppPhotoPanel.liked, const Color(0xFFF91880));
    });

    testWidgets('reposted is green', (tester) async {
      await open(tester, view(reposted: true));
      expect(iconColor(tester, Icons.repeat), AppPhotoPanel.reposted);
      expect(AppPhotoPanel.reposted, const Color(0xFF00BA7C));
    });

    testWidgets('X order: reply, repost, like, then share, spread evenly', (
      tester,
    ) async {
      await open(tester, view());
      double x(IconData icon) => tester.getCenter(inRow(icon)).dx;
      expect(x(Icons.chat_bubble_outline), lessThan(x(Icons.repeat)));
      expect(x(Icons.repeat), lessThan(x(Icons.favorite_border)));
      final reply = x(Icons.repeat) - x(Icons.chat_bubble_outline);
      final repost = x(Icons.favorite_border) - x(Icons.repeat);
      expect(reply, closeTo(repost, 1));
    });

    testWidgets('without the engagement flag there is no action row', (
      tester,
    ) async {
      await open(tester, view(), features: const {'posts', 'replies'});
      expect(byActionIcon(Icons.favorite_border), findsNothing);
      expect(find.text('Post your reply'), findsOneWidget);
    });
  });

  group('Post your reply', () {
    testWidgets('the field opens the reply composer', (tester) async {
      await open(tester, view());
      await tester.tap(find.text('Post your reply'));
      await settle(tester);
      expect(
        find.text('REPLY ${AppRouter.composeReplyPath(postId(1))}'),
        findsOneWidget,
      );
    });

    testWidgets('Photo opens it with the photo picker', (tester) async {
      await open(
        tester,
        view(),
        features: const {'posts', 'engagement', 'replies', 'media'},
      );
      await tester.tap(find.byTooltip('Add photo'));
      await settle(tester);
      expect(
        find.text(
          'REPLY ${AppRouter.composeReplyPath(postId(1), start: ReplyStart.photo)}',
        ),
        findsOneWidget,
      );
    });

    testWidgets('GIF opens it with the GIF path', (tester) async {
      await open(
        tester,
        view(),
        features: const {'posts', 'engagement', 'replies', 'media', 'gif'},
      );
      await tester.tap(find.byTooltip('Add GIF'));
      await settle(tester);
      expect(
        find.text(
          'REPLY ${AppRouter.composeReplyPath(postId(1), start: ReplyStart.gif)}',
        ),
        findsOneWidget,
      );
    });

    testWidgets('Emoji opens it (the field focused)', (tester) async {
      await open(tester, view());
      await tester.tap(find.byTooltip('Add emoji'));
      await settle(tester);
      expect(
        find.text(
          'REPLY ${AppRouter.composeReplyPath(postId(1), start: ReplyStart.emoji)}',
        ),
        findsOneWidget,
      );
    });

    testWidgets('GIF is hidden without the gif flag, Photo without media', (
      tester,
    ) async {
      await open(
        tester,
        view(),
        features: const {'posts', 'engagement', 'replies', 'media'},
      );
      expect(find.byTooltip('Add photo'), findsOneWidget);
      expect(find.byTooltip('Add GIF'), findsNothing);
    });

    testWidgets('a sub-feature the posts gate saw disabled hides the button', (
      tester,
    ) async {
      when(() => posts.subFeatureEnabled('gif')).thenReturn(false);
      await open(
        tester,
        view(),
        features: const {'posts', 'engagement', 'replies', 'media', 'gif'},
      );
      expect(find.byTooltip('Add photo'), findsOneWidget);
      expect(find.byTooltip('Add GIF'), findsNothing);
      when(() => posts.subFeatureEnabled('media')).thenReturn(false);
      await open(
        tester,
        view(),
        features: const {'posts', 'engagement', 'replies', 'media', 'gif'},
      );
      expect(find.byTooltip('Add photo'), findsNothing);
      expect(find.byTooltip('Add GIF'), findsNothing);
    });

    testWidgets('no media flag: neither Photo nor GIF', (tester) async {
      await open(tester, view());
      expect(find.byTooltip('Add photo'), findsNothing);
      expect(find.byTooltip('Add GIF'), findsNothing);
      expect(find.byTooltip('Add emoji'), findsOneWidget);
    });

    testWidgets('the pill and the buttons use the X tokens', (tester) async {
      await open(
        tester,
        view(),
        features: const {'posts', 'engagement', 'replies', 'media', 'gif'},
      );
      expect(AppPhotoPanel.replyField, const Color(0xFF202327));
      expect(AppPhotoPanel.accent, AppPalette.tealElectric);
      final photo = tester.widget<Icon>(find.byIcon(Icons.image_outlined));
      expect(photo.color, AppPhotoPanel.accent);
      // Photo, GIF and Emoji: the teal accent token.
      for (final icon in [
        Icons.image_outlined,
        Icons.gif_box_outlined,
        Icons.emoji_emotions_outlined,
      ]) {
        final glyph = find.byIcon(icon);
        expect(glyph, findsOneWidget);
        expect(tester.widget<Icon>(glyph).color, AppPalette.tealElectric);
      }
      final pill = tester
          .widgetList<DecoratedBox>(
            find.ancestor(
              of: find.text('Post your reply'),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((d) => d.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((d) => d.color == AppPhotoPanel.replyField);
      expect(pill.borderRadius, BorderRadius.circular(AppRadius.pill));
    });

    testWidgets('hidden when the reply policy says not allowed', (
      tester,
    ) async {
      await open(
        tester,
        view(permission: ReplyPermission.REPLY_PERMISSION_NOT_ALLOWED),
      );
      expect(find.text('Post your reply'), findsNothing);
      expect(find.byTooltip('Add emoji'), findsNothing);
    });

    testWidgets('hidden when the replies sub-feature is off', (tester) async {
      await open(tester, view(), features: const {'posts', 'engagement'});
      expect(find.text('Post your reply'), findsNothing);
    });

    testWidgets('hidden when the posts flag is off', (tester) async {
      await open(tester, view(), features: const {'engagement', 'replies'});
      expect(find.text('Post your reply'), findsNothing);
    });
  });

  group('small screens and large text', () {
    const all = {'posts', 'engagement', 'replies', 'graph', 'media', 'gif'};
    for (final scale in const [1.0, 2.0]) {
      testWidgets('320 dp at text x$scale: no overflow, ALT open', (
        tester,
      ) async {
        await open(
          tester,
          view(text: _longText, verified: true, alts: const ['Boats.']),
          features: all,
          size: const Size(320, 640),
          textScale: scale,
        );
        // The phone panel (X): Follow in the author row, ALT by the caption.
        expect(find.byType(FollowButton), findsOneWidget);
        expect(find.byKey(const ValueKey('photo-alt-chip')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('photo-alt-chip')));
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Show more'), findsNothing);
        expect(find.text('Alt text: Boats.'), findsOneWidget);
        // The panel never takes more than 60% of the screen.
        final panel = tester.getSize(find.byType(PhotoBottomPanel));
        expect(panel.height, lessThanOrEqualTo(640 * 0.6 + 0.5));
        // The photo keeps a positive box above it.
        final photo = tester.getRect(find.byType(CachedNetworkImage).first);
        expect(photo.height, greaterThan(0));
        expect(
          photo.bottom,
          lessThanOrEqualTo(
            tester.getTopLeft(find.byType(PhotoBottomPanel)).dy + 0.5,
          ),
        );
      });
    }

    testWidgets('a very long caption stays clamped, no overflow', (
      tester,
    ) async {
      await open(
        tester,
        view(text: List.filled(60, _longText).join(' ')),
        features: all,
        size: const Size(320, 640),
        textScale: 2,
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(PhotoBottomPanel)).height,
        lessThanOrEqualTo(640 * 0.6 + 0.5),
      );
    });

    testWidgets('a landscape phone (640 x 320) has no overflow and a photo', (
      tester,
    ) async {
      await open(
        tester,
        view(text: _longText, verified: true),
        features: all,
        size: const Size(640, 320),
      );
      await tester.tap(find.text('Show more'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(PhotoBottomPanel)).height,
        lessThanOrEqualTo(320 * 0.6 + 0.5),
      );
      final photo = tester.getRect(find.byType(CachedNetworkImage).first);
      expect(photo.height, greaterThan(40));
      expect(photo.width, greaterThan(40));
    });
  });

  group('part of the controls', () {
    testWidgets('a tap on the picture hides the panel and a tap brings it '
        'back', (tester) async {
      await open(tester, view());
      expect(find.text('Post your reply'), findsOneWidget);
      double opacity() => tester
          .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
          .map((o) => o.opacity)
          .reduce((a, b) => a < b ? a : b);
      expect(opacity(), 1);
      await tester.tapAt(tester.getCenter(find.byType(PageView)));
      await tester.pump(const Duration(milliseconds: 400));
      await settle(tester);
      expect(opacity(), 0);
    });
  });

  // Screen 37 "Photo viewer": a header bar ("N of M", Close, More options),
  // round previous/next on the stage, and a footer with the alt text card,
  // avatar + "Name · caption" + ALT, and reply, repost, like, save.
  group('phone (screen 37)', () {
    Future<void> openPhone(
      WidgetTester tester,
      pb.PostView v, {
      Set<String> features = const {'posts', 'engagement', 'replies'},
    }) => open(tester, v, features: features, size: _phone);

    Finder inRow(IconData icon) => find.descendant(
      of: find.byType(PostActionBar),
      matching: byActionIcon(icon),
    );

    testWidgets('the header: "1 of 2" in bold 15 white between Close and '
        'More options, on the 60% scrim', (tester) async {
      await openPhone(tester, view(alts: const ['', '']));
      final label = tester.widget<Text>(find.text('1 of 2'));
      expect(label.style?.fontSize, AppPostsLayout.photoHeaderLabel);
      expect(label.style?.fontWeight, FontWeight.w700);
      expect(label.style?.color, AppColors.onPhotoBackground);
      final bar = tester
          .widgetList<ColoredBox>(
            find.ancestor(
              of: find.text('1 of 2'),
              matching: find.byType(ColoredBox),
            ),
          )
          .first;
      expect(bar.color, AppPalette.photoScrim);
      final close = tester.getCenter(find.byTooltip('Close media'));
      final more = tester.getCenter(find.byTooltip('More options'));
      final mid = tester.getCenter(find.text('1 of 2'));
      expect(close.dx, lessThan(mid.dx));
      expect(more.dx, greaterThan(mid.dx));
      expect(close.dy, closeTo(mid.dy, 1));
      expect(more.dy, closeTo(mid.dy, 1));
      // The wide layouts' pill counter and View post button are not drawn.
      expect(find.text('1 / 2'), findsNothing);
      expect(find.byTooltip('View post'), findsNothing);
    });

    testWidgets('previous/next: hidden at the ends, they turn the page', (
      tester,
    ) async {
      await openPhone(tester, view(alts: const ['', '', '']));
      expect(find.byTooltip('Previous image'), findsNothing);
      expect(tester.getSize(find.byTooltip('Next image')).width, 44);
      await tester.tap(find.byTooltip('Next image'));
      await settle(tester);
      expect(find.text('2 of 3'), findsOneWidget);
      expect(find.byTooltip('Previous image'), findsOneWidget);
      expect(find.byTooltip('Next image'), findsOneWidget);
      await tester.tap(find.byTooltip('Next image'));
      await settle(tester);
      expect(find.text('3 of 3'), findsOneWidget);
      expect(find.byTooltip('Next image'), findsNothing);
      await tester.tap(find.byTooltip('Previous image'));
      await settle(tester);
      expect(find.text('2 of 3'), findsOneWidget);
      // At the stage's edges, 8 dp in.
      expect(tester.getTopLeft(find.byTooltip('Previous image')).dx, 8);
      expect(tester.getTopRight(find.byTooltip('Next image')).dx, 390 - 8);
    });

    testWidgets('the author row: name and badge, the handle under it, '
        'Follow on the right', (tester) async {
      await openPhone(
        tester,
        view(verified: true),
        features: const {'posts', 'engagement', 'replies', 'graph'},
      );
      final name = tester.getCenter(find.text('Harbour Daily'));
      expect(tester.getCenter(find.text('@hu1')).dy, greaterThan(name.dy));
      expect(
        tester.getCenter(find.byIcon(Icons.verified)).dy,
        closeTo(name.dy, 1),
      );
      expect(
        tester.getCenter(find.byType(FollowButton)).dx,
        greaterThan(name.dx),
      );
      final avatar = find.descendant(
        of: find.byType(PhotoBottomPanel),
        matching: find.byType(AppAvatar),
      );
      expect(tester.getSize(avatar.first), const Size.square(40));
    });

    testWidgets('Follow is the grey photo-viewer pill', (tester) async {
      await openPhone(
        tester,
        view(),
        features: const {'posts', 'engagement', 'replies', 'graph'},
      );
      expect(
        tester.widget<FollowPill>(find.byType(FollowPill)).photoViewer,
        isTrue,
      );
    });

    testWidgets('a verified author has the badge after the name', (
      tester,
    ) async {
      await openPhone(tester, view(verified: true));
      expect(find.byIcon(Icons.verified), findsOneWidget);
      expect(find.textContaining('Harbour Daily'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byIcon(Icons.verified)).dx,
        greaterThan(tester.getTopLeft(find.textContaining('Harbour')).dx),
      );
    });

    testWidgets('a subscriber has the blue tick after the name', (
      tester,
    ) async {
      await openPhone(tester, view(subscriber: true));
      final badge = tester.widget<VerifiedBadge>(find.byType(VerifiedBadge));
      expect(badge.kind, VerifiedKind.person);
      expect(badge.size, AppIconSize.sm);
      expect(find.textContaining('Harbour Daily'), findsOneWidget);
    });

    testWidgets('the avatar and the name open the profile', (tester) async {
      await openPhone(tester, view());
      await tester.tap(find.bySemanticsLabel('Open profile of Harbour Daily'));
      await settle(tester);
      expect(find.text('PROFILE u1'), findsOneWidget);
      router.pop();
      await settle(tester);
      await tester.tapOnText(find.textRange.ofSubstring('Harbour Daily'));
      await settle(tester);
      expect(find.text('PROFILE u1'), findsOneWidget);
    });

    testWidgets('the caption is clamped to two lines with no Show more; a '
        'tap opens the post', (tester) async {
      await openPhone(tester, view(text: _longText));
      expect(tester.widget<Text>(find.text(_longText)).maxLines, 2);
      expect(find.text('Show more'), findsNothing);
      await tester.tap(find.text(_longText));
      await settle(tester);
      expect(find.text('POST ${postId(1)}'), findsOneWidget);
    });

    testWidgets('the caption tap area is 48 dp; its ring opens the post, '
        'the author row keeps its own taps', (tester) async {
      await openPhone(tester, view());
      final caption = find.text('A harbour at dawn.');
      expect(
        tapAreaOf(tester, caption).height,
        greaterThanOrEqualTo(AppSpacing.minTapTarget),
      );
      final box = tester.getRect(caption);
      // Just above and just below the one-line text box, in its ring.
      for (final at in [
        box.topCenter.translate(0, -6),
        box.bottomCenter.translate(0, 6),
      ]) {
        await openPhone(tester, view());
        await tester.tapAt(at);
        await settle(tester);
        expect(find.text('POST ${postId(1)}'), findsOneWidget, reason: '$at');
      }
      // The author row's bottom edge, inside the caption's ring: the author
      // row takes it.
      await openPhone(tester, view());
      final author = find
          .ancestor(
            of: find.text('Harbour Daily'),
            matching: find.byType(InkWell),
          )
          .first;
      final bottom = tester.getRect(author).bottom;
      expect(bottom, greaterThan(box.top - AppSpacing.minTapTarget / 2));
      await tester.tapAt(Offset(box.center.dx, bottom - 2));
      await settle(tester);
      expect(find.text('PROFILE u1'), findsOneWidget);
    });

    group('ALT', () {
      Finder chip() => find.byKey(const ValueKey('photo-alt-chip'));
      Finder card() => find.byKey(const ValueKey('photo-alt-card'));

      testWidgets('no chip for a photo without alt text', (tester) async {
        await openPhone(tester, view());
        expect(chip(), findsNothing);
        expect(find.text('ALT'), findsNothing);
      });

      testWidgets('the chip toggles the alt text card above the row', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await openPhone(tester, view(alts: const ['Boats at the quay.']));
        expect(chip(), findsOneWidget);
        expect(card(), findsNothing);
        // Beside the caption, at the end of its row.
        final caption = find.text('A harbour at dawn.');
        expect(
          tester.getCenter(chip()).dy,
          closeTo(tester.getCenter(caption).dy, 1),
        );
        expect(
          tester.getCenter(chip()).dx,
          greaterThan(tester.getCenter(caption).dx),
        );
        expect(
          tester.getSemantics(find.bySemanticsLabel('Alt text')),
          isSemantics(
            isButton: true,
            hasToggledState: true,
            isToggled: false,
            hasTapAction: true,
          ),
        );

        await tester.tap(chip());
        await settle(tester);
        expect(find.text('Alt text: Boats at the quay.'), findsOneWidget);
        final box = tester.widget<DecoratedBox>(card());
        final decoration = box.decoration as BoxDecoration;
        expect(decoration.color, AppPalette.navy2);
        expect(
          decoration.borderRadius,
          BorderRadius.circular(AppPostsLayout.photoAltCardRadius),
        );
        // Above the author row.
        expect(
          tester.getBottomLeft(card()).dy,
          lessThan(tester.getTopLeft(chip()).dy),
        );
        expect(
          tester.getSemantics(find.bySemanticsLabel('Alt text')),
          isSemantics(
            isButton: true,
            hasToggledState: true,
            isToggled: true,
            hasTapAction: true,
          ),
        );

        await tester.tap(chip());
        await settle(tester);
        expect(card(), findsNothing);
        semantics.dispose();
      });

      testWidgets('the chip follows the photo on screen', (tester) async {
        await openPhone(tester, view(alts: const ['First alt.', '']));
        await tester.tap(chip());
        await settle(tester);
        expect(find.text('Alt text: First alt.'), findsOneWidget);
        await tester.tap(find.byTooltip('Next image'));
        await settle(tester);
        expect(find.text('2 of 2'), findsOneWidget);
        expect(chip(), findsNothing);
        expect(card(), findsNothing);
      });

      testWidgets('a photo with alt text but no caption still has the chip', (
        tester,
      ) async {
        await openPhone(tester, view(text: ' ', alts: const ['Boats.']));
        expect(chip(), findsOneWidget);
        expect(find.bySemanticsLabel('Open post'), findsNothing);
      });

      testWidgets('the chip is 30 tall with a 1.5 white border', (
        tester,
      ) async {
        await openPhone(tester, view(alts: const ['Boats.']));
        final box = find.descendant(
          of: chip(),
          matching: find.byType(Container),
        );
        expect(tester.getSize(box).height, 30);
        final decoration =
            tester.widget<Container>(box).decoration! as BoxDecoration;
        final border = decoration.border! as Border;
        expect(border.top.width, 1.5);
        expect(border.top.color, AppColors.onPhotoBackground);
      });
    });

    group('actions', () {
      testWidgets('the action row is X\'s pills with counts', (tester) async {
        await openPhone(tester, view());
        final bar = tester.widget<PostActionBar>(find.byType(PostActionBar));
        expect(bar.layout, PostActionBarLayout.pills);
        expect(bar.showCounts, isTrue);
        expect(bar.style, PostActionBarStyle.photoViewerPhone);
      });

      testWidgets('the outer rings of the row\'s first and last controls '
          'take taps', (tester) async {
        const links = ShareLinks(origin: 'https://example.test');
        Future<void> openRow() =>
            open(tester, view(), size: _phone, shareLinks: links);
        await openRow();
        final share = tester.getCenter(inRow(Icons.ios_share));
        // 3.5 dp past the circle's edge: in the panel's side padding,
        // outside the row and its scroll view.
        expect(share.dx + 23.5, greaterThan(_phone.width - AppSpacing.md));
        await tester.tapAt(share.translate(23.5, 0));
        await settle(tester);
        expect(find.text('Share post'), findsOneWidget);

        // The reply pill is wider than 48 dp, so 23.5 dp from its centre is
        // on the pill itself (it has no side ring of its own).
        await openRow();
        final reply = find
            .ancestor(
              of: inRow(Icons.chat_bubble_outline),
              matching: find.byType(DecoratedBox),
            )
            .first;
        await tester.tapAt(tester.getCenter(reply).translate(-23.5, 0));
        await settle(tester);
        expect(
          find.text('REPLY ${AppRouter.composeReplyPath(postId(1))}'),
          findsOneWidget,
        );
      });

      testWidgets('liked is the viewer\'s filled like colour', (tester) async {
        await openPhone(tester, view(liked: true));
        expect(
          tester.widget<DzIcon>(inRow(Icons.favorite)).color,
          AppPhotoPanel.liked,
        );
      });

      testWidgets('Reply opens the reply composer', (tester) async {
        await openPhone(tester, view());
        await tester.tap(inRow(Icons.chat_bubble_outline));
        await settle(tester);
        expect(
          find.text('REPLY ${AppRouter.composeReplyPath(postId(1))}'),
          findsOneWidget,
        );
      });

      testWidgets('without the engagement flag there is no action row', (
        tester,
      ) async {
        await openPhone(tester, view(), features: const {'posts', 'replies'});
        expect(find.byType(PostActionBar), findsNothing);
      });
    });

    group('reply bar', () {
      const all = {'posts', 'engagement', 'replies', 'media', 'gif'};

      testWidgets('the reply bar has Photo, Emoji and Expand, no GIF', (
        tester,
      ) async {
        await openPhone(tester, view(), features: all);
        expect(find.text('Post your reply'), findsOneWidget);
        expect(find.byTooltip('Add photo'), findsOneWidget);
        expect(find.byTooltip('Add emoji'), findsOneWidget);
        expect(find.byTooltip('Expand reply'), findsOneWidget);
        expect(find.byTooltip('Add GIF'), findsNothing);
        // In that order, white.
        double x(String tooltip) =>
            tester.getCenter(find.byTooltip(tooltip)).dx;
        expect(x('Add photo'), lessThan(x('Add emoji')));
        expect(x('Add emoji'), lessThan(x('Expand reply')));
        for (final icon in [
          Icons.image_outlined,
          Icons.emoji_emotions_outlined,
          Icons.open_in_full,
        ]) {
          expect(
            tester.widget<Icon>(find.byIcon(icon)).color,
            AppColors.onPhotoBackground,
          );
        }
        final box = tester
            .widgetList<DecoratedBox>(
              find.ancestor(
                of: find.text('Post your reply'),
                matching: find.byType(DecoratedBox),
              ),
            )
            .map((d) => d.decoration)
            .whereType<BoxDecoration>()
            .firstWhere((d) => d.color == AppPhotoPanel.replyBar);
        expect(box.borderRadius, BorderRadius.circular(AppRadius.pill));
        final mine = find.descendant(
          of: find
              .ancestor(
                of: find.text('Post your reply'),
                matching: find.byType(Row),
              )
              .first,
          matching: find.byType(AppAvatar),
        );
        expect(tester.getSize(mine), const Size.square(32));

        for (final (tooltip, start) in [
          ('Add photo', ReplyStart.photo),
          ('Add emoji', ReplyStart.emoji),
          ('Expand reply', ReplyStart.text),
        ]) {
          await openPhone(tester, view(), features: all);
          await tester.tap(find.byTooltip(tooltip));
          await settle(tester);
          expect(
            find.text(
              'REPLY ${AppRouter.composeReplyPath(postId(1), start: start)}',
            ),
            findsOneWidget,
            reason: tooltip,
          );
        }
        expect(
          AppRouter.composeReplyPath(postId(1), start: ReplyStart.text),
          AppRouter.composeReplyPath(postId(1)),
        );
      });

      testWidgets('the field opens the reply composer', (tester) async {
        await openPhone(tester, view());
        await tester.tap(find.text('Post your reply'));
        await settle(tester);
        expect(
          find.text('REPLY ${AppRouter.composeReplyPath(postId(1))}'),
          findsOneWidget,
        );
      });

      testWidgets('no media flag: Emoji and Expand only', (tester) async {
        await openPhone(tester, view());
        expect(find.byTooltip('Add photo'), findsNothing);
        expect(find.byTooltip('Add emoji'), findsOneWidget);
        expect(find.byTooltip('Expand reply'), findsOneWidget);
      });

      testWidgets('no reply bar when the reply policy says not allowed', (
        tester,
      ) async {
        await openPhone(
          tester,
          view(permission: ReplyPermission.REPLY_PERMISSION_NOT_ALLOWED),
        );
        expect(find.text('Post your reply'), findsNothing);
        expect(find.byTooltip('Expand reply'), findsNothing);
      });
    });

    testWidgets('a pill scrolled under the padding takes no tap', (
      tester,
    ) async {
      // A long alt text opened: the panel scrolls well past its cap.
      await open(
        tester,
        view(
          text: _longText,
          verified: true,
          alts: [List.filled(4, _longText).join(' ')],
        ),
        features: const {'posts', 'engagement', 'replies', 'graph', 'media'},
        size: const Size(320, 640),
        textScale: 2,
      );
      await tester.tap(find.byKey(const ValueKey('photo-alt-chip')));
      await settle(tester);
      final scroll = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(PhotoBottomPanel),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      // Only the reply bar comes after the pills, so they can never be
      // scrolled up under the 24 dp top padding; they do pass under the
      // 8 dp bottom padding (here at scroll 0 they are far below it).
      final bottom = tester.getBottomLeft(find.byType(PhotoBottomPanel)).dy;
      final pill = find
          .ancestor(
            of: inRow(Icons.chat_bubble_outline),
            matching: find.byType(DecoratedBox),
          )
          .first;
      // Bring the reply pill's centre into the bottom padding.
      final at = bottom - AppSpacing.sm / 2;
      final delta = tester.getCenter(pill).dy - at;
      expect(delta, greaterThan(0));
      expect(
        scroll.position.pixels + delta,
        lessThanOrEqualTo(scroll.position.maxScrollExtent),
      );
      scroll.position.jumpTo(scroll.position.pixels + delta);
      await tester.pump();
      final target = Offset(tester.getCenter(pill).dx, at);
      expect(tester.getRect(pill).contains(target), isTrue);
      await tester.tapAt(target);
      await settle(tester);
      expect(
        find.text('REPLY ${AppRouter.composeReplyPath(postId(1))}'),
        findsNothing,
      );
      expect(find.byType(PhotoBottomPanel), findsOneWidget);
    });

    testWidgets('the panel draws the bottom scrim', (tester) async {
      await openPhone(tester, view());
      final scrims = tester
          .widgetList<DecoratedBox>(
            find.ancestor(
              of: find.text('Harbour Daily'),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((d) => d.decoration)
          .whereType<BoxDecoration>()
          .where((d) => d.gradient == AppGradients.photoScrimBottom);
      expect(scrims, isNotEmpty);
    });

    group('More options', () {
      Future<void> openMenu(WidgetTester tester) async {
        await tester.tap(find.byTooltip('More options'));
        await settle(tester);
      }

      testWidgets('View post pushes the post', (tester) async {
        await openPhone(tester, view());
        await openMenu(tester);
        expect(find.byIcon(Icons.open_in_new), findsOneWidget);
        await tester.tap(find.text('View post'));
        await settle(tester);
        expect(find.text('POST ${postId(1)}'), findsOneWidget);
      });

      testWidgets('the reply starts follow the flags', (tester) async {
        await openPhone(
          tester,
          view(),
          features: const {'posts', 'engagement', 'replies', 'media', 'gif'},
        );
        await openMenu(tester);
        // Reply itself is in the action row.
        expect(find.text('Reply'), findsNothing);
        expect(find.text('Reply with a photo'), findsOneWidget);
        expect(find.text('Reply with a GIF'), findsOneWidget);
        await tester.tap(find.text('Reply with a GIF'));
        await settle(tester);
        expect(
          find.text(
            'REPLY ${AppRouter.composeReplyPath(postId(1), start: ReplyStart.gif)}',
          ),
          findsOneWidget,
        );
      });

      testWidgets('no media flag: only the emoji start', (tester) async {
        await openPhone(tester, view());
        await openMenu(tester);
        expect(find.text('Reply with a photo'), findsNothing);
        expect(find.text('Reply with a GIF'), findsNothing);
        await tester.tap(find.text('Reply with an emoji'));
        await settle(tester);
        expect(
          find.text(
            'REPLY ${AppRouter.composeReplyPath(postId(1), start: ReplyStart.emoji)}',
          ),
          findsOneWidget,
        );
      });

      testWidgets('without the action row, Reply is in the menu', (
        tester,
      ) async {
        await openPhone(tester, view(), features: const {'posts', 'replies'});
        await openMenu(tester);
        await tester.tap(find.text('Reply'));
        await settle(tester);
        expect(
          find.text('REPLY ${AppRouter.composeReplyPath(postId(1))}'),
          findsOneWidget,
        );
      });

      testWidgets('no reply starts when the reply policy says not allowed', (
        tester,
      ) async {
        await openPhone(
          tester,
          view(permission: ReplyPermission.REPLY_PERMISSION_NOT_ALLOWED),
          features: const {'posts', 'replies', 'media'},
        );
        await openMenu(tester);
        expect(find.text('View post'), findsOneWidget);
        expect(find.textContaining('Reply'), findsNothing);
      });
    });
  });
}
