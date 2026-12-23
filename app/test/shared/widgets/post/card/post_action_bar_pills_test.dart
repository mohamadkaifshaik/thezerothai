import 'package:dzeroth/core/icons/dz_icon.dart';
import 'package:dzeroth/core/icons/dz_icon_data.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/states/app_tap_area.dart';
import 'package:dzeroth/shared/widgets/post/card/post_action_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/helpers/dz_finders.dart';

/// X's photo viewer action row (phone): reply, repost and like as equal
/// grey pills with counts, then bookmark and share as grey circles. The bar
/// sits in an [AppTapAreaHost] with 16 dp of side room, as on the phone
/// panel, so its edge controls' rings can be reached.
Future<List<String>> _pump(
  WidgetTester tester, {
  double width = 390,
  double textScale = 1,
  bool bookmarked = false,
  PostActionBarLayout layout = PostActionBarLayout.pills,
  PostActionBarStyle style = PostActionBarStyle.photoViewerPhone,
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
                  layout: layout,
                  style: style,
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

/// The grey shape drawn behind [icon]: the [Material] its ink paints on.
Finder _shapeOf(DzIconData icon) =>
    find.ancestor(of: findDz(icon), matching: find.byType(Material)).first;

Material _materialOf(WidgetTester tester, DzIconData icon) =>
    tester.widget<Material>(_shapeOf(icon));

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
      final material = _materialOf(tester, pills[n]);
      expect(material.color, AppPhotoPanel.pill, reason: '$n');
      expect(material.shape, const StadiumBorder(), reason: '$n');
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
      final material = _materialOf(tester, i);
      expect(material.shape, const CircleBorder());
      expect(material.color, AppPhotoPanel.pill);
      // The glyph is centred.
      expect(
        tester.getCenter(findDz(i)),
        offsetMoreOrLessEquals(tester.getCenter(_shapeOf(i))),
      );
    }
    final save = tester.widget<DzIcon>(findDz(DzIcons.save));
    expect(save.fill, 1);
    // The app's teal when saved, as everywhere.
    expect(save.color, AppEngagement.bookmarked);
    expect(AppEngagement.bookmarked, AppPalette.tealElectric);
  });

  testWidgets('the wide viewer keeps its teal saved bookmark', (tester) async {
    await _pump(
      tester,
      bookmarked: true,
      layout: PostActionBarLayout.spread,
      style: PostActionBarStyle.photoViewer,
    );
    final save = tester.widget<DzIcon>(findDz(DzIcons.save));
    expect(save.color, AppPhotoPanel.bookmarked);
    expect(AppPhotoPanel.bookmarked, AppPalette.tealElectric);
  });

  testWidgets('the ink (hover, keyboard focus) paints on the grey shape, '
      'not under it', (tester) async {
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    await _pump(tester);
    for (final i in dzActionIcons) {
      // The nearest Material above each action's InkResponse is its grey
      // shape, so nothing opaque sits between the ink and the eye.
      final ink = find
          .ancestor(of: findDz(i), matching: find.byType(InkResponse))
          .first;
      final material = tester.widget<Material>(
        find.ancestor(of: ink, matching: find.byType(Material)).first,
      );
      expect(material.color, AppPhotoPanel.pill);
    }
    // A focused pill paints the focus highlight on that Material.
    final like = tester.element(findDz(DzIcons.like));
    Focus.of(like).requestFocus();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      Material.of(like) as RenderObject,
      paints..circle(color: Theme.of(like).focusColor),
    );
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
