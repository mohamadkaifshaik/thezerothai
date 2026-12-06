import 'package:bloc_test/bloc_test.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/search/presentation/bloc/explore_feed_state.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore_feed_tile.dart';
import 'package:dzeroth/shared/widgets/post/gif_badge.dart';
import 'package:dzeroth/shared/widgets/post/post_views_stat.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/explore_feed_fixtures.dart';
import '../../../../support/theme_harness.dart';

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

void main() {
  late _MockOnboarding onboarding;

  setUp(() => onboarding = _MockOnboarding());

  const tileKey = ValueKey('tile-under-test');

  /// A tile of 120 x 160 dp in a session with [features] enabled; the tile is
  /// wrapped in [PostViewsVisibility] when [showViews] is set.
  Future<void> pumpTile(
    WidgetTester tester,
    ExploreFeedEntry entry, {
    bool? showViews,
    Set<String> features = const {'post_views'},
    double textScale = 1.0,
    Size size = const Size(120, 160),
    VoidCallback? onOpen,
    VoidCallback? onLongPress,
  }) async {
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(enabledFeatures: features),
    );
    Widget tile = SizedBox(
      key: tileKey,
      width: size.width,
      height: size.height,
      child: ExploreFeedTile(
        entry: entry,
        onOpen: onOpen ?? () {},
        onLongPress: onLongPress ?? () {},
      ),
    );
    if (showViews != null) {
      tile = PostViewsVisibility(show: showViews, child: tile);
    }
    await pumpThemed(
      tester,
      BlocProvider<OnboardingBloc>.value(
        value: onboarding,
        child: Center(child: tile),
      ),
      textScale: textScale,
    );
  }

  final countText = find.text('1.4M');

  group('views hidden (the default)', () {
    testWidgets('a video with a view count shows the play glyph, no count', (
      tester,
    ) async {
      final entry = exploreEntryOf(
        exploreMediaPost(1, contentType: 'video/mp4', viewCount: 1400000),
      );
      await pumpTile(tester, entry);
      expect(countText, findsNothing);
      expect(find.byType(PostViewsStat), findsNothing);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    });

    testWidgets('a GIF shows the GIF badge and no play glyph', (tester) async {
      final entry = exploreEntryOf(
        exploreMediaPost(1, contentType: 'image/gif', viewCount: 1400000),
      );
      await pumpTile(tester, entry);
      expect(find.byType(GifBadge), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsNothing);
      expect(countText, findsNothing);
    });

    testWidgets('a photo shows neither glyph nor badge', (tester) async {
      final entry = exploreEntryOf(exploreMediaPost(1, viewCount: 1400000));
      await pumpTile(tester, entry);
      expect(find.byIcon(Icons.play_arrow), findsNothing);
      expect(find.byType(GifBadge), findsNothing);
      expect(countText, findsNothing);
    });
  });

  group('views shown', () {
    Rect tileRect(WidgetTester tester) => tester.getRect(find.byKey(tileKey));

    // The test font's glyphs are as wide as they are tall, so the count is
    // far wider here than on a device: it must start at the bottom-left corner,
    // lie in the bottom half and stay inside the tile.
    void expectCountInBottomLeft(WidgetTester tester) {
      final tile = tileRect(tester);
      final icon = tester.getRect(find.byIcon(Icons.visibility_outlined));
      final count = tester.getRect(countText);
      final stat = icon.expandToInclude(count);
      expect(stat.left - tile.left, lessThanOrEqualTo(AppSpacing.xs + 0.01));
      expect(tile.bottom - stat.bottom, lessThanOrEqualTo(AppSpacing.xs + 8));
      expect(stat.top, greaterThanOrEqualTo(tile.center.dy));
      expect(stat.right, lessThanOrEqualTo(tile.right));
      expect(stat.center.dx, lessThan(tile.center.dx));
      expect(icon.right, lessThanOrEqualTo(count.left));
    }

    testWidgets('the count sits bottom-left on a bottom scrim', (tester) async {
      final entry = exploreEntryOf(
        exploreMediaPost(1, contentType: 'video/mp4', viewCount: 1400000),
      );
      await pumpTile(tester, entry, showViews: true);
      expect(countText, findsOneWidget);
      expectCountInBottomLeft(tester);
      // The count replaces the play glyph.
      expect(find.byIcon(Icons.play_arrow), findsNothing);
      // The scrim: a vertical gradient over the tile's bottom part.
      final scrim = find.byKey(const ValueKey('explore-tile-scrim'));
      expect(scrim, findsOneWidget);
      final decoration =
          tester.widget<DecoratedBox>(scrim).decoration as BoxDecoration;
      expect(decoration.gradient, isA<LinearGradient>());
      final scrimRect = tester.getRect(scrim);
      final tile = tileRect(tester);
      expect(scrimRect.bottom, tile.bottom);
      expect(scrimRect.height, closeTo(tile.height * 0.4, 0.5));
      expect(scrimRect.width, tile.width);
      // The count lies on the scrim.
      expect(scrimRect.contains(tester.getRect(countText).center), isTrue);
    });

    testWidgets('at text scale 1.3 the count stays inside the tile', (
      tester,
    ) async {
      final entry = exploreEntryOf(exploreMediaPost(1, viewCount: 1400000));
      await pumpTile(tester, entry, showViews: true, textScale: 1.3);
      expect(countText, findsOneWidget);
      expectCountInBottomLeft(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a GIF keeps its badge beside the count, bottom-right', (
      tester,
    ) async {
      final entry = exploreEntryOf(
        exploreMediaPost(1, contentType: 'image/gif', viewCount: 1400000),
      );
      // Wider than the grid's tiles: the test font's glyphs are very wide.
      await pumpTile(
        tester,
        entry,
        showViews: true,
        size: const Size(240, 320),
      );
      expect(countText, findsOneWidget);
      expect(find.byType(GifBadge), findsOneWidget);
      final tile = tester.getRect(find.byKey(tileKey));
      final badge = tester.getRect(find.byType(GifBadge));
      final stat = tester
          .getRect(find.byIcon(Icons.visibility_outlined))
          .expandToInclude(tester.getRect(countText));
      expect(badge.right, closeTo(tile.right - AppSpacing.xs, 0.01));
      expect(badge.bottom, closeTo(tile.bottom - AppSpacing.xs, 0.01));
      expect(badge.overlaps(stat), isFalse);
      expect(stat.right, lessThan(badge.left));
    });

    testWidgets('no count without the post_views feature', (tester) async {
      final entry = exploreEntryOf(exploreMediaPost(1, viewCount: 1400000));
      await pumpTile(tester, entry, showViews: true, features: const {});
      expect(countText, findsNothing);
    });

    testWidgets('no count when the server sent none', (tester) async {
      final entry = exploreEntryOf(exploreMediaPost(1));
      await pumpTile(tester, entry, showViews: true);
      expect(find.byType(PostViewsStat), findsNothing);
      expect(find.byKey(const ValueKey('explore-tile-scrim')), findsNothing);
    });
  });

  group('image', () {
    testWidgets('a photo loads only its thumbnail', (tester) async {
      final entry = exploreEntryOf(exploreMediaPost(7));
      await pumpTile(tester, entry);
      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      expect(image.imageUrl, 'https://m.test/7-t.webp');
      expect(image.fit, BoxFit.cover);
    });

    testWidgets('a sensitive video shows the placeholder, no network image', (
      tester,
    ) async {
      final entry = exploreEntryOf(
        exploreMediaPost(
          1,
          contentType: 'video/mp4',
          videoLabels: 4,
          viewCount: 1400000,
        ),
      );
      await pumpTile(tester, entry);
      expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
      expect(find.byType(CachedNetworkImage), findsNothing);
    });

    testWidgets('the tile has square corners', (tester) async {
      final entry = exploreEntryOf(exploreMediaPost(1));
      await pumpTile(tester, entry);
      expect(find.byType(ClipRRect), findsNothing);
    });
  });

  group('semantics and taps', () {
    testWidgets('a video is named for its author', (tester) async {
      final handle = tester.ensureSemantics();
      final entry = exploreEntryOf(
        exploreMediaPost(1, contentType: 'video/mp4'),
      );
      await pumpTile(tester, entry);
      expect(find.bySemanticsLabel('Open video by Ada'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('an image is named for its author', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpTile(tester, exploreEntryOf(exploreMediaPost(1)));
      expect(find.bySemanticsLabel('Open image by Ada'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('without a display name the handle names the author', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final entry = exploreEntryOf(
        exploreMediaPost(1, displayName: '  ', handle: 'ada_l'),
      );
      await pumpTile(tester, entry);
      expect(find.bySemanticsLabel('Open image by ada_l'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('without a name the label has no by clause', (tester) async {
      final handle = tester.ensureSemantics();
      final entry = exploreEntryOf(
        exploreMediaPost(1, displayName: '', handle: ''),
      );
      await pumpTile(tester, entry);
      expect(find.bySemanticsLabel('Open image'), findsOneWidget);
      handle.dispose();
    });

    testWidgets(
      'a tap keeps its click, a long press adds no haptic of its own',
      (tester) async {
        final calls = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method.startsWith('SystemSound') ||
                call.method.startsWith('HapticFeedback')) {
              calls.add(call.method);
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
        await pumpTile(tester, exploreEntryOf(exploreMediaPost(1)));
        await tester.tap(find.byKey(tileKey));
        expect(calls, ['SystemSound.play']);
        calls.clear();
        await tester.longPress(find.byKey(tileKey));
        expect(calls, isEmpty);
      },
    );

    testWidgets('it is a button; a tap opens, a long press long-presses', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var opened = 0;
      var pressed = 0;
      await pumpTile(
        tester,
        exploreEntryOf(exploreMediaPost(1)),
        onOpen: () => opened++,
        onLongPress: () => pressed++,
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Open image by Ada')),
        isSemantics(
          label: 'Open image by Ada',
          isButton: true,
          hasTapAction: true,
          hasLongPressAction: true,
        ),
      );
      await tester.tap(find.byKey(tileKey));
      expect(opened, 1);
      expect(pressed, 0);
      await tester.longPress(find.byKey(tileKey));
      expect(pressed, 1);
      expect(opened, 1);
      handle.dispose();
    });
  });
}
