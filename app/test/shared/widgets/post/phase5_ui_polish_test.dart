import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/shared/widgets/post/media/double_tap_like_overlay.dart';
import 'package:dzeroth/shared/widgets/post/card/post_action_bar.dart';
import 'package:dzeroth/shared/widgets/post/media/post_media.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('DoubleTapLikeOverlay', () {
    testWidgets('fires onDoubleTapLike and plays heart burst animation', (
      tester,
    ) async {
      var likes = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: appLightTheme,
          home: Scaffold(
            body: Center(
              child: DoubleTapLikeOverlay(
                onDoubleTapLike: () => likes++,
                child: const SizedBox(width: 200, height: 200),
              ),
            ),
          ),
        ),
      );

      final center = tester.getCenter(find.byType(DoubleTapLikeOverlay));
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 100));

      expect(likes, 1);
      expect(
        find.byKey(const ValueKey('double-tap-heart-burst')),
        findsOneWidget,
      );

      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('double-tap-heart-burst')),
        findsNothing,
      );
    });
  });

  group('PostActionBar odometer counters', () {
    testWidgets('updates like count smoothly via AnimatedSwitcher', (
      tester,
    ) async {
      var count = 5;
      late StateSetter setLocalState;
      await tester.pumpWidget(
        MaterialApp(
          theme: appLightTheme,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                setLocalState = setState;
                return PostActionBar(
                  likeCount: count,
                  actions: PostActions(onLike: () {}),
                );
              },
            ),
          ),
        ),
      );

      expect(find.text('5'), findsOneWidget);
      setLocalState(() => count = 6);
      await tester.pumpAndSettle();
      expect(find.text('6'), findsOneWidget);
    });
  });

  group('PostMedia Hero transitions', () {
    testWidgets('wraps photo tile in Hero when enableHero is true', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appLightTheme,
          home: Scaffold(
            body: SizedBox(
              width: 300,
              child: PostMedia(
                postId: '1000000000000000001',
                enableHero: true,
                media: [
                  common.MediaRef(
                    url: 'https://example.com/a.jpg',
                    thumbUrl: 'https://example.com/a_t.jpg',
                    width: 800,
                    height: 600,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      final hero = tester.widget<Hero>(find.byType(Hero));
      expect(hero.tag, postPhotoHeroTag('1000000000000000001', 0));
    });
  });
}
