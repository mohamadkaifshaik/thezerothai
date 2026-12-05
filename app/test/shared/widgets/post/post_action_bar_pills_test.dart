import 'package:dzeroth/core/icons/dz_icon.dart';
import 'package:dzeroth/core/icons/dz_icon_data.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/app_tap_area.dart';
import 'package:dzeroth/shared/widgets/post/post_action_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/dz_finders.dart';

/// X's photo viewer action row (phone): reply, repost and like as equal
/// grey pills with counts, then bookmark and share as grey circles. The bar
/// sits in an [AppTapAreaHost] with 16 dp of side room, as on the phone
/// panel, so its edge controls' rings can be reached.
Future<List<String>> _pump(
  WidgetTester tester, {
  double width = 390,
  double textScale = 1,
  bool bookmarked = false,
}) async {
  tester.view.physicalSize = Size(width, 400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final taps = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: appDarkTheme,
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 400),
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          body: AppTapAreaHost(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Align(
                alignment: Alignment.topCenter,
                child: PostActionBar(
                  layout: PostActionBarLayout.pills,
                  style: PostActionBarStyle.photoViewerPhone,
                  iconSize: AppPhotoPanel.actionIcon,
                  replyCount: 122,
                  repostCount: 61,
                  likeCount: 142,
                  shareCount: 9,
                  viewCount: 5000,
                  bookmarked: bookmarked,
                  actions: PostActions(
                    onReply: () => taps.add('reply'),
                    onRepost: () => taps.add('repost'),
                    onLike: () => taps.add('like'),
                    onBookmark: () => taps.add('bookmark'),
                    onShare: () => taps.add('share'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return taps;
}

/// The grey shape drawn behind [icon].
Finder _shapeOf(DzIconData icon) =>
    find.ancestor(of: findDz(icon), matching: find.byType(DecoratedBox)).first;

BoxDecoration _decorationOf(WidgetTester tester, DzIconData icon) =>
    tester.widget<DecoratedBox>(_shapeOf(icon)).decoration as BoxDecoration;

void main() {
  test('the photo panel tokens are X\'s', () {
    expect(AppPhotoPanel.pill, const Color(0xFF1A2127));
    expect(AppPhotoPanel.replyBar, const Color(0xFF141414));
    expect(AppPhotoPanel.pillHeight, 40.0);
  });

  testWidgets('pills: reply, repost and like are equal grey pills with '
      'counts', (tester) async {
    await _pump(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('122'), findsOneWidget);
    expect(find.text('61'), findsOneWidget);
    expect(find.text('142'), findsOneWidget);
    // No views stat and no share count in this row.
    expect(find.text('9'), findsNothing);
    expect(find.text('5K'), findsNothing);

    final pills = [DzIcons.reply, DzIcons.repost, DzIcons.like];
    final rects = [for (final i in pills) tester.getRect(_shapeOf(i))];
    for (var n = 0; n < pills.length; n++) {
      final decoration = _decorationOf(tester, pills[n]);
      expect(decoration.color, AppPhotoPanel.pill, reason: '$n');
      expect(
        decoration.borderRadius,
        BorderRadius.circular(AppRadius.pill),
        reason: '$n',
      );
      expect(rects[n].height, AppPhotoPanel.pillHeight, reason: '$n');
      expect(rects[n].width, moreOrLessEquals(rects.first.width), reason: '$n');
      // Glyph and count centred in the pill.
      final glyph = tester.getRect(findDz(pills[n]));
      final count = tester.getRect(find.text(['122', '61', '142'][n]));
      final content = glyph.expandToInclude(count);
      expect(content.center.dx, closeTo(rects[n].center.dx, 0.5));
      expect(glyph.center.dy, closeTo(rects[n].center.dy, 0.5));
    }
    // One row, 8 dp apart (the 48 dp tap areas meet), in order.
    final circles = [
      for (final i in [DzIcons.save, DzIcons.share])
        tester.getRect(_shapeOf(i)),
    ];
    final all = [...rects, ...circles];
    for (var n = 1; n < all.length; n++) {
      expect(all[n].left - all[n - 1].right, moreOrLessEquals(8), reason: '$n');
      expect(all[n].center.dy, all.first.center.dy, reason: '$n');
    }
    // The row spans the width it is given.
    expect(all.first.left, 16);
    expect(all.last.right, 390 - 16);
  });

  testWidgets('idle glyphs and counts are white on the phone viewer', (
    tester,
  ) async {
    await _pump(tester);
    for (final i in dzActionIcons) {
      expect(dzIconOf(tester, i).color, AppColors.onPhotoBackground);
    }
    expect(
      tester.widget<Text>(find.text('122')).style?.color,
      AppColors.onPhotoBackground,
    );
  });

  testWidgets('bookmark and share are 40 dp circles with no count', (
    tester,
  ) async {
    await _pump(tester, bookmarked: true);
    for (final i in [DzIcons.save, DzIcons.share]) {
      expect(tester.getSize(_shapeOf(i)), const Size(40, 40));
      final decoration = _decorationOf(tester, i);
      expect(decoration.shape, BoxShape.circle);
      expect(decoration.color, AppPhotoPanel.pill);
      // The glyph is centred.
      expect(
        tester.getCenter(findDz(i)),
        offsetMoreOrLessEquals(tester.getCenter(_shapeOf(i))),
      );
    }
    final save = tester.widget<DzIcon>(findDz(DzIcons.save));
    expect(save.fill, 1);
    expect(save.color, AppPhotoPanel.bookmarked);
  });

  testWidgets('every control has a 48 dp tap area', (tester) async {
    final taps = await _pump(tester);
    const names = ['reply', 'repost', 'like', 'bookmark', 'share'];
    for (var n = 0; n < dzActionIcons.length; n++) {
      final icon = dzActionIcons[n];
      final shape = tester.getRect(_shapeOf(icon));
      final area = tapAreaOf(tester, findDz(icon));
      expect(area.height, AppSpacing.minTapTarget, reason: names[n]);
      expect(
        area.width,
        greaterThanOrEqualTo(AppSpacing.minTapTarget),
        reason: names[n],
      );
      expect(area.center, shape.center, reason: names[n]);
      // 47 dp around the centre: above, below, before and after it.
      taps.clear();
      await tester.tapAt(shape.center.translate(0, -23.5));
      await tester.tapAt(shape.center.translate(0, 23.5));
      await tester.tapAt(shape.center.translate(-23.5, 0));
      await tester.tapAt(shape.center.translate(23.5, 0));
      expect(taps, List.filled(4, names[n]), reason: names[n]);
    }
  });

  testWidgets('320 dp at text x2: no overflow', (tester) async {
    await _pump(tester, width: 320, textScale: 2);
    expect(tester.takeException(), isNull);
    final rects = [
      for (final i in [DzIcons.reply, DzIcons.repost, DzIcons.like])
        tester.getRect(_shapeOf(i)),
    ];
    for (final r in rects) {
      expect(r.height, AppPhotoPanel.pillHeight);
      expect(r.width, moreOrLessEquals(rects.first.width));
    }
    expect(tester.getSize(_shapeOf(DzIcons.share)), const Size(40, 40));
  });
}
