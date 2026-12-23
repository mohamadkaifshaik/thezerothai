import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/helpers/geometry.dart';
import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/rigs/theme_harness.dart';

class _MockGraphRepository extends Mock implements GraphRepository {}

pb.PostView _view(String text) => pb.PostView(
  post: pb.Post(
    postId: postId(1),
    text: text,
    author: common.AuthorSnapshot(
      userId: 'u1',
      handle: 'alice',
      displayName: 'Alice A',
    ),
  ),
);

/// acceptance: the post body is 15 sp on a 22 dp line, in both themes, and nothing overflows at text
/// scale 1.3.
void main() {
  Future<void> pumpCard(WidgetTester tester, MatrixEnv env, String text) =>
      pumpThemed(
        tester,
        RepositoryProvider<GraphRepository>.value(
          value: _MockGraphRepository(),
          child: SingleChildScrollView(
            child: PostCard(view: _view(text), graphActionsEnabled: false),
          ),
        ),
        brightness: env.brightness,
        size: env.size,
        textScale: env.textScale,
      );

  forEachThemeAndWidth(
    'post body line pitch is 22dp at scale 1.0 and nothing overflows',
    (tester, env) async {
      await pumpCard(tester, env, 'one\ntwo\nthree');

      final height = tester.getSize(find.byType(PostRichText)).height;
      final pitch = height / 3;
      expect(pitch, closeTo(22 * env.textScale, 1.0));
      expectNoOverflow(tester);
    },
    textScales: const [1.0, 1.3],
  );

  testWidgets('the body style is 15 / 22', (tester) async {
    await pumpCard(
      tester,
      const MatrixEnv(
        brightness: Brightness.light,
        size: Size(400, 800),
        textScale: 1,
      ),
      'hello',
    );
    final style = tester.widget<PostRichText>(find.byType(PostRichText)).style!;
    expect(style.fontSize, 15);
    expect(style.height, closeTo(22 / 15, 0.001));
    // dz.css `.acts` glyph (R1 restyle; was 16).
    expect(AppIconSize.action, 18);
  });
}
