import 'package:dzeroth/core/icons/dz_icon.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/post/card/post_action_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/helpers/dz_finders.dart';

Future<void> _pump(
  WidgetTester tester, {
  bool bookmarked = false,
  required PostActionBarStyle style,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: appDarkTheme,
      home: Scaffold(
        body: PostActionBar(
          layout: PostActionBarLayout.spread,
          style: style,
          iconSize: AppPhotoPanel.actionIcon,
          replyCount: 122,
          likeCount: 142,
          bookmarked: bookmarked,
          actions: PostActions(
            onReply: () {},
            onRepost: () {},
            onLike: () {},
            onBookmark: () {},
            onShare: () {},
          ),
        ),
      ),
    ),
  );
}

/// The actions on the photo and video viewers' black.
void main() {
  test('the photo panel tokens are X\'s', () {
    expect(AppPhotoPanel.pill, const Color(0xFF1A2127));
    expect(AppPhotoPanel.replyBar, const Color(0xFF141414));
    expect(AppPhotoPanel.pillHeight, 40.0);
  });

  testWidgets(
    'idle glyphs and counts are white under a photo on wide windows',
    (tester) async {
      await _pump(tester, style: PostActionBarStyle.photoViewerWide);
      for (final i in [DzIcons.reply, DzIcons.repost, DzIcons.like]) {
        expect(dzIconOf(tester, i).color, AppColors.onPhotoBackground);
      }
      expect(
        tester.widget<Text>(find.text('122')).style?.color,
        AppColors.onPhotoBackground,
      );
    },
  );

  testWidgets('a saved bookmark is teal', (tester) async {
    await _pump(
      tester,
      bookmarked: true,
      style: PostActionBarStyle.photoViewer,
    );
    final save = tester.widget<DzIcon>(findDz(DzIcons.save));
    expect(save.color, AppPhotoPanel.bookmarked);
    expect(AppPhotoPanel.bookmarked, AppPalette.tealElectric);
  });
}
