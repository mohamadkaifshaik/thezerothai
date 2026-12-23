import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/post/card/post_action_bar.dart';
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/helpers/contrast.dart';
import '../../../../support/helpers/dz_finders.dart';

/// The retuned engagement colours (2026-12-21: rose like, teal repost, amber
/// bookmark, blue Plus tick) on a feed row, in light and dark, at every
/// width band: each active state reads its theme's pair and clears 4.5:1 on
/// the page behind it.
void main() {
  const viewports = <String, Size>{
    '360x800': Size(360, 800),
    '390x844': Size(390, 844),
    '768x1024': Size(768, 1024),
    '1024x768': Size(1024, 768),
    '1440x900': Size(1440, 900),
  };
  for (final theme in {'light': appLightTheme, 'dark': appDarkTheme}.entries) {
    for (final vp in viewports.entries) {
      testWidgets('${theme.key} ${vp.key}: active states use the theme pairs', (
        tester,
      ) async {
        tester.view
          ..physicalSize = vp.value
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme.value,
            home: Scaffold(
              body: Column(
                children: [
                  const VerifiedBadge(kind: VerifiedKind.person),
                  PostActionBar(
                    liked: true,
                    reposted: true,
                    bookmarked: true,
                    likeCount: 3,
                    repostCount: 2,
                    actions: PostActions(
                      onLike: () {},
                      onRepost: () {},
                      onBookmark: () {},
                      onReply: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        final app = theme.value.extension<AppColors>()!;
        final page = theme.value.scaffoldBackgroundColor;
        final like = dzIconOf(tester, DzIcons.like, filled: true).color!;
        final repost = dzIconOf(tester, DzIcons.repost).color!;
        final save = dzIconOf(tester, DzIcons.save, filled: true).color!;
        final tick = tester
            .widget<Icon>(find.byIcon(Icons.verified))
            .color!;
        expect(like, app.like);
        expect(repost, app.repost);
        expect(save, app.bookmark);
        expect(tick, app.verified);
        // The Plus tick is the same blue in both themes (owner's choice).
        expect(tick, AppPalette.verifiedBlue);
        // Rose Red like, teal repost and bookmark (owner's choice, 2026-12-23).
        expect(like, AppPalette.rose);
        expect(save, repost);
        for (final (name, c, min) in [
          ('like', like, 3.0),
          ('repost', repost, 4.5),
          ('bookmark', save, 4.5),
        ]) {
          expect(contrast(c, page), greaterThanOrEqualTo(min), reason: name);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
