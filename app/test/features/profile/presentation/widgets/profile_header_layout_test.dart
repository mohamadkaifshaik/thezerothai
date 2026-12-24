import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/domain/graph_list_extra.dart';
import 'package:dzeroth/features/moderation/data/moderation_repository.dart';
import 'package:dzeroth/features/profile/domain/profile_scene.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_header.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_scene.dart';
import 'package:dzeroth/shared/widgets/user/follow_pill.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import '../../../../support/helpers/ui_tooltip_finder.dart';

class MockGraphRepository extends Mock implements GraphRepository {}

class MockModerationRepository extends Mock implements ModerationRepository {}

/// The restyled profile header: own / other / blocked, the counts links, long
/// text, themes and widths, and the semantics that must not change.
void main() {
  late MockGraphRepository graphRepository;
  Object? lastExtra;

  setUp(() {
    graphRepository = MockGraphRepository();
    lastExtra = null;
    when(() => graphRepository.cached(any())).thenReturn(null);
  });

  identity.Profile profileOf({
    String name = 'Alice Archer',
    String handle = 'alice',
    String bio = 'Designer. Walks, coffee and typography.',
  }) => identity.Profile(
    userId: 'u-alice',
    handle: handle,
    displayName: name,
    bio: bio,
    postsCount: Int64(12),
    followersCount: Int64(128),
    followingCount: Int64(54),
  );

  Future<GoRouter> open(
    WidgetTester tester, {
    identity.Profile? profile,
    bool isOwnProfile = false,
    bool graphEnabled = true,
    bool blocking = false,
    VoidCallback? onEditProfile,
    Brightness brightness = Brightness.dark,
    Size size = const Size(390, 844),
    double textScale = 1,
    int? hosted,
    VoidCallback? onMessage,
    VoidCallback? onBack,
    double topInset = 0,
    ShareLinks? shareLinks,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = profile ?? profileOf();
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: SingleChildScrollView(
              child: ProfileHeader(
                profile: p,
                isOwnProfile: isOwnProfile,
                graphEnabled: graphEnabled,
                relationship: graphEnabled && !isOwnProfile
                    ? graph.Relationship(userId: 'u-alice', blocking: blocking)
                    : null,
                onEditProfile: onEditProfile,
                plansHosted: hosted,
                onMessage: onMessage,
                onBack: onBack,
                topInset: topInset,
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/profile/:handle/following',
          builder: (_, state) {
            lastExtra = state.extra;
            return const Text('following page');
          },
        ),
        GoRoute(
          path: '/profile/:handle/followers',
          builder: (_, state) {
            lastExtra = state.extra;
            return const Text('followers page');
          },
        ),
      ],
    );
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<GraphRepository>.value(value: graphRepository),
          RepositoryProvider<ModerationRepository>.value(
            value: MockModerationRepository(),
          ),
          RepositoryProvider<UnexpectedErrorReporter>.value(value: (e, s) {}),
        ],
        child: MaterialApp.router(
          theme: buildAppTheme(brightness: brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: shareLinks == null
                ? child!
                : ShareLinksScope(links: shareLinks, child: child!),
          ),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  // The labels in the order a screen reader walks them (traversal order: the
  // geometric order plus the sort keys), not the tree's paint order, which is
  // what `visitChildren` gives and a platform never reads.
  void collect(SemanticsNode node, List<String> out) {
    if (node.label.isNotEmpty) out.add(node.label.replaceAll('\n', ' | '));
    for (final child in node.debugListChildrenInOrder(
      DebugSemanticsDumpOrder.traversalOrder,
    )) {
      collect(child, out);
    }
  }

  List<String> semanticLabels(WidgetTester tester) {
    final labels = <String>[];
    tester.binding.rootPipelineOwner.visitChildren((owner) {
      final root = owner.semanticsOwner?.rootSemanticsNode;
      if (root != null) collect(root, labels);
    });
    return labels;
  }

  group('own vs other', () {
    testWidgets('own profile: Edit profile (pill outlined) and no Follow', (
      tester,
    ) async {
      var edits = 0;
      await open(tester, isOwnProfile: true, onEditProfile: () => edits++);

      expect(find.text('Follow'), findsNothing);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      final button = find.widgetWithText(AppPillButton, 'Edit profile');
      expect(button, findsOneWidget);
      expect(
        tester.getSize(button).height,
        greaterThanOrEqualTo(AppSpacing.minTapTarget),
      );
      await tester.tap(button);
      expect(edits, 1);
    });

    testWidgets('own profile without the flag callback: no Edit profile', (
      tester,
    ) async {
      await open(tester, isOwnProfile: true);

      expect(find.text('Edit profile'), findsNothing);
    });

    testWidgets('other profile: Follow and the menu, never Edit profile', (
      tester,
    ) async {
      await open(tester, onEditProfile: () {});

      expect(find.text('Follow'), findsOneWidget);
      expect(find.byType(PopupMenuButton<String>), findsOneWidget);
      expect(find.text('Edit profile'), findsNothing);
    });

    testWidgets('other profile with the graph flag off: no Follow', (
      tester,
    ) async {
      await open(tester, graphEnabled: false);

      expect(find.text('Follow'), findsNothing);
      // The counts are profile data, not graph actions.
      expect(find.text('54 following'), findsOneWidget);
    });

    testWidgets('a blocked profile shows the banner, Unblock, no counts', (
      tester,
    ) async {
      await open(tester, blocking: true);

      expect(find.text('You blocked @alice'), findsOneWidget);
      expect(find.text('Unblock'), findsOneWidget);
      expect(find.text('Follow'), findsNothing);
      expect(find.textContaining('followers'), findsNothing);
      expect(find.textContaining('following'), findsNothing);
      expect(find.byType(PopupMenuButton<String>), findsOneWidget);
    });
  });

  group('counts', () {
    testWidgets('Following and Followers navigate with the profile id', (
      tester,
    ) async {
      final router = await open(tester);

      await tester.tap(find.text('54 following'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRouter.followingPath('alice'));
      expect(find.text('following page'), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('128 followers'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRouter.followersPath('alice'));
    });

    for (final (brand, subscriber) in [(false, true), (true, false)]) {
      testWidgets('the counts pass verified=$brand '
          'subscriptionVerified=$subscriber to the lists', (tester) async {
        final router = await open(
          tester,
          profile: profileOf()
            ..verified = brand
            ..subscriptionVerified = subscriber,
        );
        final extra = isA<GraphListExtra>()
            .having((e) => e.userId, 'userId', 'u-alice')
            .having((e) => e.displayName, 'displayName', 'Alice Archer')
            .having((e) => e.verified, 'verified', brand)
            .having(
              (e) => e.subscriptionVerified,
              'subscriptionVerified',
              subscriber,
            );

        await tester.tap(find.text('54 following'));
        await tester.pumpAndSettle();
        expect(find.text('following page'), findsOneWidget);
        expect(lastExtra, extra);

        router.pop();
        await tester.pumpAndSettle();
        await tester.tap(find.text('128 followers'));
        await tester.pumpAndSettle();
        expect(find.text('followers page'), findsOneWidget);
        expect(lastExtra, extra);
      });
    }

    testWidgets('one of each reads in the singular, big numbers are short '
        'but spoken in full', (tester) async {
      final handle = tester.ensureSemantics();
      await open(
        tester,
        profile: profileOf()..followersCount = Int64.ONE,
        hosted: 1,
      );
      expect(find.text('1 follower'), findsOneWidget);
      expect(find.text('1 plan hosted'), findsOneWidget);

      await open(
        tester,
        profile: profileOf()..followersCount = Int64(1234567),
        hosted: 14,
      );
      expect(find.text('1.23M followers'), findsOneWidget);
      expect(find.bySemanticsLabel('1234567 followers'), findsOneWidget);
      expect(find.text('14 plans hosted'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('plans hosted: only once there is one', (tester) async {
      await open(tester);
      expect(find.textContaining('hosted'), findsNothing);
      await open(tester, hosted: 0);
      expect(find.textContaining('hosted'), findsNothing);
    });

    testWidgets('count links are at least 48 dp', (tester) async {
      await open(tester);

      for (final label in ['54 following', '128 followers']) {
        final link = find.ancestor(
          of: find.text(label),
          matching: find.byType(InkWell),
        );
        final size = tester.getSize(link.first);
        expect(size.height, greaterThanOrEqualTo(AppSpacing.minTapTarget));
        expect(size.width, greaterThanOrEqualTo(AppSpacing.minTapTarget));
      }
    });
  });

  group('semantics', () {
    testWidgets('other profile: the labels in reading order, each once', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester);

      // The buttons on the drawing, the identity (name, handle, bio,
      // counts), then the actions. Each count is announced once.
      expect(semanticLabels(tester), [
        'More options',
        'Alice Archer',
        '@alice',
        'Designer. Walks, coffee and typography.',
        '128 followers',
        '54 following',
        'Follow',
      ]);
      handle.dispose();
    });

    testWidgets('own profile: the labels in reading order', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, isOwnProfile: true, onEditProfile: () {});

      expect(semanticLabels(tester), [
        'Settings',
        'Alice Archer',
        '@alice',
        'Designer. Walks, coffee and typography.',
        '128 followers',
        '54 following',
        'Edit profile',
      ]);
      handle.dispose();
    });

    testWidgets('blocked profile: the labels in reading order', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, blocking: true);

      expect(semanticLabels(tester), [
        'More options',
        'Alice Archer',
        '@alice',
        'Designer. Walks, coffee and typography.',
        'You blocked @alice',
        'Unblock',
      ]);
      handle.dispose();
    });

    testWidgets('the decorative band adds nothing to semantics', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester, isOwnProfile: true, onEditProfile: () {});

      expect(
        find.descendant(
          of: find.byType(ProfileHeader),
          matching: find.byType(ExcludeSemantics),
        ),
        findsWidgets,
      );
      handle.dispose();
    });
  });

  group('the drawing and the photo', () {
    for (final brightness in Brightness.values) {
      for (final (width, cover, photo, over, gutter) in const [
        (390.0, 120.0, 88.0, 36.0, 16.0),
        (1000.0, 150.0, 104.0, 44.0, 20.0),
      ]) {
        testWidgets(
          '${brightness.name} at ${width.toInt()}: the account\'s drawing, '
          'the photo over its lower edge',
          (tester) async {
            await open(
              tester,
              brightness: brightness,
              size: Size(width, 900),
              isOwnProfile: true,
              onEditProfile: () {},
            );

            final band = tester.getRect(find.byType(AppScene));
            expect(band, Rect.fromLTWH(0, 0, width, cover));
            expect(
              tester.widget<AppScene>(find.byType(AppScene)).kind,
              profileScene('u-alice'),
            );
            final avatar = tester.getRect(find.byType(AppAvatar));
            expect(avatar.size, Size.square(photo));
            expect(avatar.top, cover - over);
            expect(avatar.left, gutter);
            // Its initials stand in for a missing photo.
            expect(find.text('AA'), findsOneWidget);
            // The page's own surface around the photo, then the name.
            final name = tester.getRect(find.text('Alice Archer'));
            expect(name.left, gutter);
            expect(name.top, greaterThan(avatar.bottom));
          },
        );
      }
    }

    testWidgets('the drawing runs under the status bar', (tester) async {
      await open(tester, topInset: 40, onBack: () {});

      expect(tester.getRect(find.byType(AppScene)).height, 160);
      expect(
        tester.getRect(find.byUiTooltip('Back')).top,
        greaterThanOrEqualTo(40),
      );
    });

    testWidgets('own profile: Share and Settings on the drawing, a quiet '
        'Edit profile beside the photo', (tester) async {
      await open(
        tester,
        isOwnProfile: true,
        onEditProfile: () {},
        shareLinks: ShareLinks(origin: 'https://dzeroth.com'),
      );

      final cover = tester.getRect(find.byType(AppScene));
      final share = tester.getRect(find.byUiTooltip('Share profile'));
      final settings = tester.getRect(find.byUiTooltip('Settings'));
      expect(share.right, lessThan(settings.left));
      expect(settings.bottom, lessThan(cover.bottom));

      final button = find.byType(AppPillButton);
      expect(
        tester.widget<AppPillButton>(button).variant,
        AppButtonVariant.outline,
      );
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      final ink = find.descendant(of: button, matching: find.byType(Material));
      expect(tester.getSize(ink.first).height, 36);
      expect(tester.getRect(ink.first).right, 390 - 16);
      expect(tester.getRect(ink.first).top, greaterThan(cover.bottom));
    });

    testWidgets('another person: Back and the menu on the drawing, Message '
        'then Follow, the one filled button', (tester) async {
      var backs = 0;
      await open(tester, onMessage: () {}, onBack: () => backs++);

      expect(find.byUiTooltip('Settings'), findsNothing);
      final cover = tester.getRect(find.byType(AppScene));
      expect(
        tester.getRect(find.byType(PopupMenuButton<String>)).bottom,
        lessThan(cover.bottom),
      );
      await tester.tap(find.byUiTooltip('Back'));
      expect(backs, 1);

      final message = tester.getRect(find.byType(MessageButton));
      final follow = find.byType(FollowPill);
      expect(message.right, lessThan(tester.getRect(follow).left));
      final fill = tester
          .widgetList<DecoratedBox>(
            find.descendant(of: follow, matching: find.byType(DecoratedBox)),
          )
          .first
          .decoration;
      expect((fill as BoxDecoration).color, AppPalette.tealElectric);
    });
  });

  testWidgets('a status, short or long, is read whole', (tester) async {
    // 30 characters is the most the server takes.
    for (final status in ['Life Of Pi', 'Out walking, back online later']) {
      await open(
        tester,
        profile: profileOf()..profileStatus = status,
        size: const Size(320, 640),
        textScale: 2,
      );
      final text = find.text(status);
      expect(text, findsOneWidget);
      expect(
        tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
        isFalse,
      );
    }
  });

  group('themes and widths', () {
    for (final brightness in Brightness.values) {
      for (final size in const [Size(390, 844), Size(1440, 900)]) {
        testWidgets(
          '${brightness.name} at ${size.width.toInt()}: own and other render',
          (tester) async {
            await open(
              tester,
              brightness: brightness,
              size: size,
              isOwnProfile: true,
              onEditProfile: () {},
            );
            expect(find.text('Alice Archer'), findsOneWidget);
            expect(find.text('Edit profile'), findsOneWidget);
            expect(tester.takeException(), isNull);

            await open(tester, brightness: brightness, size: size);
            expect(find.text('Follow'), findsOneWidget);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    for (final brightness in Brightness.values) {
      testWidgets(
        '${brightness.name}: very long name, handle and bio at 2.0 text '
        'scale and 320 dp do not overflow',
        (tester) async {
          final long = profileOf(
            name: 'Alexandria Montgomery-Featherstonehaugh the Third',
            handle: 'a_very_long_handle_that_keeps_going_and_going_12345',
            bio:
                'A very long bio without any breaks that goes on to the '
                'maximum length of one hundred and sixty characters, '
                'Supercalifragilisticexpialidocious_and_more_and_more_x',
          );
          for (final own in [true, false]) {
            await open(
              tester,
              profile: long,
              isOwnProfile: own,
              onEditProfile: own ? () {} : null,
              brightness: brightness,
              size: const Size(320, 640),
              textScale: 2,
            );
            expect(tester.takeException(), isNull);
          }
          // Blocked too: the banner wraps.
          await open(
            tester,
            profile: long,
            blocking: true,
            brightness: brightness,
            size: const Size(320, 640),
            textScale: 2,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  testWidgets('building the header makes no RPC of its own', (tester) async {
    await open(tester);

    verifyNever(() => graphRepository.profileRelationshipFor(any()));
  });
}
