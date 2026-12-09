import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/embedded_post_card.dart';
import 'package:dzeroth/shared/widgets/post/media/post_media.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/rigs/theme_harness.dart';

const _text =
    'A quoted post long enough to run past four lines in a narrow '
    'card, so the clamp shows: one two three four five six seven eight nine '
    'ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen '
    'nineteen twenty twenty-one twenty-two twenty-three twenty-four.';

/// The quoted post reads like a feed post: the same body and header type,
/// and at most four lines of text.
void main() {
  testWidgets('a quote uses the feed post body type, clamped to 4 lines', (
    tester,
  ) async {
    await pumpThemed(
      tester,
      Padding(
        padding: const EdgeInsets.all(16),
        child: EmbeddedPostCard(
          embedded: pb.EmbeddedPost(
            postId: '1',
            text: _text,
            author: common.AuthorSnapshot(
              userId: 'u1',
              handle: 'quinn',
              displayName: 'Quinn',
            ),
          ),
        ),
      ),
      size: const Size(360, 800),
    );
    final theme = Theme.of(tester.element(find.byType(EmbeddedPostCard)));
    final body = tester.widget<Text>(find.text(_text));
    expect(body.maxLines, 4);
    expect(body.style, AppTextStyles.dzBody(theme));
    final handle = tester.widget<Text>(find.text('@quinn'));
    expect(
      handle.style,
      AppTextStyles.dzBody(theme)
          .copyWith(color: theme.colorScheme.onSurfaceVariant),
    );
    // Clamped: the text is cut, four body lines high.
    final line =
        AppTextStyles.dzBody(theme).height! *
        AppTextStyles.dzBody(theme).fontSize!;
    expect(tester.getSize(find.text(_text)).height, closeTo(line * 4, 1));
  });

  for (final (width, cap) in [(360.0, true), (800.0, false)]) {
    testWidgets('a quoted tall video at ${width.toInt()} dp: '
        '${cap ? 'held to 400 dp' : 'the tablet keeps its own size'}', (
      tester,
    ) async {
      addTearDown(() => tester.takeException()); // test images never load
      await pumpThemed(
        tester,
        SingleChildScrollView(
          child: EmbeddedPostCard(
            embedded: pb.EmbeddedPost(
              postId: '1',
              text: 'a clip',
              author: common.AuthorSnapshot(userId: 'u1', handle: 'quinn'),
              media: [
                common.MediaRef(
                  url: 'https://cdn.example/m/v.mp4',
                  thumbUrl: 'https://cdn.example/m/v_t.jpg',
                  width: 1080,
                  height: 1920,
                  contentType: 'video/mp4',
                ),
              ],
            ),
          ),
        ),
        size: Size(width, 900),
      );
      expect(
        tester.widget<PostMedia>(find.byType(PostMedia)).maxHeight,
        cap ? AppSize.postMediaPhoneMaxHeight : null,
      );
    });
  }
}
