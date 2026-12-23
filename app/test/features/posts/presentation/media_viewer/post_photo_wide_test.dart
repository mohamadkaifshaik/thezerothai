import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/engagement/presentation/widgets/post_engagement_bar.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart'
    show kGifContentType;
import 'package:dzeroth/features/posts/presentation/media_viewer/photo_bottom_panel.dart';
import 'package:dzeroth/features/posts/presentation/media_viewer/photo_thumb_strip.dart';
import 'package:dzeroth/features/posts/presentation/media_viewer/viewer_post_pane.dart';
import 'package:dzeroth/shared/widgets/post/media/post_media.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/photo_viewer_fakes.dart';
import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/rigs/photo_viewer_rig.dart';

/// The photo viewer on tablets and desktop: the photo has its own space, the
/// controls stand around it, and the post with its replies is beside it.
void main() {
  late PhotoViewerRig rig;
  setUp(() => rig = PhotoViewerRig());
  tearDown(() => rig.dispose());

  const tablet = Size(1024, 768);
  const desktop = Size(1440, 900);
  const portrait = Size(744, 1133);

  Finder pane() => find.byType(ViewerPostPane);
  Finder more() => find.descendant(
    of: find.byType(PhotoMoreMenu),
    matching: find.byTooltip('More options'),
  );
  Finder inPane(Finder f) => find.descendant(of: pane(), matching: f);
  Rect photo(WidgetTester tester) =>
      tester.getRect(find.byKey(const ValueKey('photo-0')));

  for (final (size, width) in [(tablet, 344.0), (desktop, 384.0)]) {
    testWidgets('${size.width.toInt()}: the photo has its own space beside the '
        'post', (tester) async {
      await rig.open(tester, size: size);
      expect(tester.getSize(pane()).width, width);
      expect(find.text('1 of 3'), findsOneWidget);
      final strip = tester.getRect(find.byType(PhotoThumbStrip));
      final area = photo(tester);
      // Under the top row, over the thumbnails, left of the post.
      final close = tester.getRect(find.byTooltip('Close media'));
      expect(area.top, greaterThanOrEqualTo(close.bottom));
      expect(area.bottom, lessThanOrEqualTo(strip.top));
      expect(area.right, lessThanOrEqualTo(tester.getRect(pane()).left));
      expect(tester.getRect(more()).bottom, lessThanOrEqualTo(area.top));
      expect(find.byType(PhotoBottomPanel), findsNothing);
    });
  }

  testWidgets('the post beside the photo: Follow, text, replies and the reply '
      'bar, and not the photo again', (tester) async {
    await rig.open(tester, size: tablet);
    expect(inPane(find.text('Follow')), findsOneWidget);
    expect(inPane(find.textContaining('A harbour at dawn.')), findsOneWidget);
    expect(inPane(find.textContaining('The tree makes it.')), findsOneWidget);
    expect(inPane(find.text('Post your reply')), findsOneWidget);
    expect(inPane(find.byType(PostMedia)), findsNothing);
    // No page header: the viewer has its own Close.
    expect(inPane(find.text('Post')), findsNothing);
    // Black in a light app too.
    expect(
      Theme.of(tester.element(inPane(find.text('Post your reply')))).brightness,
      Brightness.dark,
    );
  });

  testWidgets('Hide post gives the photo the window and keeps one row under '
      'it; Show post brings the post back', (tester) async {
    await rig.open(tester, size: tablet);
    final beside = photo(tester).width;
    await tester.tap(find.text('Hide post'));
    await rig.settle(tester);
    expect(pane(), findsNothing);
    expect(photo(tester).width, greaterThan(beside));
    // Who posted it, the thumbnails and the actions, side by side.
    final name = tester.getRect(find.text('Harbour Daily'));
    final strip = tester.getRect(find.byType(PhotoThumbStrip));
    final actions = tester.getRect(find.byType(PostEngagementBar));
    expect(name.right, lessThan(strip.left));
    expect(strip.right, lessThan(actions.left));
    expect(photo(tester).bottom, lessThanOrEqualTo(strip.top));
    await tester.tap(find.text('Show post'));
    await rig.settle(tester);
    expect(pane(), findsOneWidget);
  });

  testWidgets('a click on the photo leaves only the photo', (tester) async {
    await rig.open(tester, size: tablet);
    await tester.tapAt(photo(tester).center);
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 50));
    await rig.settle(tester);
    expect(photo(tester), Offset.zero & tablet);
  });

  testWidgets('a thumbnail turns the page', (tester) async {
    await rig.open(tester, size: desktop);
    await tester.tap(find.byKey(const ValueKey('photo-thumb-2')));
    await rig.settle(tester);
    expect(find.text('3 of 3'), findsOneWidget);
    expect(find.byTooltip('Next image'), findsNothing);
    expect(rig.location, AppRouter.postPhotoPath(postId(1), 3));
  });

  testWidgets('one photo has no counter, arrows or thumbnails', (tester) async {
    await rig.open(tester, size: tablet, view: rig.view(photos: 1));
    expect(find.text('1 of 1'), findsNothing);
    expect(find.byType(PhotoThumbStrip), findsNothing);
    expect(find.byTooltip('Next image'), findsNothing);
  });

  testWidgets('ALT shows the alt text over the thumbnails, off the photo', (
    tester,
  ) async {
    await rig.open(
      tester,
      size: tablet,
      view: rig.view(photos: 2, alt: 'Boats at rest.'),
    );
    expect(find.text('Alt text: Boats at rest.'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('photo-alt-chip')));
    await rig.settle(tester);
    final card = tester.getRect(find.byKey(const ValueKey('photo-alt-card')));
    expect(find.text('Alt text: Boats at rest.'), findsOneWidget);
    expect(card.top, greaterThanOrEqualTo(photo(tester).bottom));
    expect(
      card.bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(PhotoThumbStrip)).top),
    );
  });

  testWidgets('no ALT without alt text', (tester) async {
    await rig.open(tester, size: tablet);
    expect(find.byKey(const ValueKey('photo-alt-chip')), findsNothing);
  });

  group('the menu', () {
    Future<void> openMenu(WidgetTester tester) async {
      await tester.tap(more());
      await rig.settle(tester);
    }

    testWidgets('Save photo, Post photo, Share and View post', (tester) async {
      final io = FakeViewerPhotoIo(saveAvailable: true, shareAvailable: true);
      await rig.open(tester, size: tablet, photoIo: io);
      await openMenu(tester);
      for (final label in ['Save photo', 'Post photo', 'Share', 'View post']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      await tester.tap(find.text('Save photo'));
      await rig.settle(tester);
      expect(io.saved, hasLength(1));
      expect(find.text('Saved to gallery.'), findsOneWidget);
      await openMenu(tester);
      await tester.tap(find.text('Share'));
      await rig.settle(tester);
      expect(io.shared, hasLength(1));
      await openMenu(tester);
      await tester.tap(find.text('Post photo'));
      await rig.settle(tester);
      expect(find.text('COMPOSE 4'), findsOneWidget);
    });

    testWidgets('in a browser Save photo downloads it', (tester) async {
      final io = FakeViewerPhotoIo(downloadAvailable: true);
      await rig.open(tester, size: desktop, photoIo: io);
      await openMenu(tester);
      await tester.tap(find.text('Save photo'));
      await rig.settle(tester);
      expect(io.downloaded, hasLength(1));
      expect(io.saved, isEmpty);
      expect(find.text('Photo downloaded.'), findsOneWidget);
    });

    testWidgets('a phone in a browser keeps its menu as it is', (tester) async {
      await rig.open(
        tester,
        size: const Size(390, 844),
        photoIo: FakeViewerPhotoIo(
          downloadAvailable: true,
          shareAvailable: true,
        ),
      );
      await openMenu(tester);
      expect(find.text('View post'), findsOneWidget);
      for (final label in ['Save photo', 'Post photo', 'Share']) {
        expect(find.text(label), findsNothing, reason: label);
      }
    });

    testWidgets('a GIF, shown as a still, only has View post', (tester) async {
      await rig.open(
        tester,
        size: tablet,
        view: rig.view(photos: 1, contentType: kGifContentType),
        photoIo: FakeViewerPhotoIo(saveAvailable: true, shareAvailable: true),
      );
      await openMenu(tester);
      expect(find.text('View post'), findsOneWidget);
      expect(find.text('Save photo'), findsNothing);
      expect(find.text('Post photo'), findsNothing);
      expect(find.text('Share'), findsNothing);
    });
  });

  testWidgets('the arrow keys move the caret while a reply is typed, and turn '
      'the page otherwise', (tester) async {
    await rig.open(tester, size: tablet);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await rig.settle(tester);
    expect(find.text('2 of 3'), findsOneWidget);
    await tester.enterText(inPane(find.byType(EditableText)), 'Nice');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await rig.settle(tester);
    expect(find.text('2 of 3'), findsOneWidget);
  });

  testWidgets('a tall tablet keeps the post panel under the photo, with the '
      'thumbnails over it', (tester) async {
    await rig.open(tester, size: portrait);
    expect(pane(), findsNothing);
    final panel = tester.getRect(find.byType(PhotoBottomPanel));
    final strip = tester.getRect(find.byType(PhotoThumbStrip));
    expect(strip.bottom, lessThanOrEqualTo(panel.top));
    expect(photo(tester).bottom, lessThanOrEqualTo(strip.top));
    expect(find.text('Show post'), findsOneWidget);
  });

  testWidgets('a phone on its side: no thumbnail row, and the photo keeps its '
      'height', (tester) async {
    await rig.open(tester, size: const Size(844, 390));
    expect(find.byType(PhotoThumbStrip), findsNothing);
    expect(photo(tester).height, 390);
  });

  for (final size in [const Size(600, 900), const Size(840, 700), desktop]) {
    testWidgets('${size.width.toInt()} at 200 % text: nothing overflows', (
      tester,
    ) async {
      await rig.open(
        tester,
        size: size,
        textScale: 2,
        view: rig.view(photos: 2, alt: 'Boats at rest in the early light.'),
      );
      await tester.tap(find.byKey(const ValueKey('photo-alt-chip')));
      await rig.settle(tester);
      expect(tester.takeException(), isNull);
      if (size.width >= 840) {
        await tester.tap(find.text('Hide post'));
        await rig.settle(tester);
        expect(tester.takeException(), isNull);
      }
    });
  }
}
