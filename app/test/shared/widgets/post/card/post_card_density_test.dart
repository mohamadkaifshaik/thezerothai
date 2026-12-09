import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart' show PostKind;
import 'package:dzeroth/shared/widgets/post/card/post_action_bar.dart';
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:dzeroth/shared/widgets/post/card/post_context_label.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/helpers/geometry.dart';
import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/rigs/theme_harness.dart';

class _MockGraphRepository extends Mock implements GraphRepository {}

pb.PostView _view({bool repost = false}) => pb.PostView(
  post: repost
      ? pb.Post(
          postId: postId(2),
          kind: PostKind.POST_KIND_REPOST,
          author: common.AuthorSnapshot(userId: 'u2', handle: 'bob'),
          embedded: pb.EmbeddedPost(
            postId: postId(1),
            text: 'one line',
            author: common.AuthorSnapshot(userId: 'u1', handle: 'alice'),
          ),
        )
      : pb.Post(
          postId: postId(1),
          text: 'one line',
          author: common.AuthorSnapshot(userId: 'u1', handle: 'alice'),
        ),
);

/// List rows lose the padding
/// that doubled the whitespace already inside their 48dp tap boxes. Since the
/// R1 restyle the row follows the designs' `.post` (14 dp above the avatar
/// circle) and DzHome's 44 dp action row: 132 dp for one line, with every
/// tap target still 48dp.
void main() {
  Future<void> pumpRow(
    WidgetTester tester, {
    required bool focal,
    bool withActions = true,
    bool repost = false,
  }) => pumpThemed(
    tester,
    RepositoryProvider<GraphRepository>.value(
      value: _MockGraphRepository(),
      child: SingleChildScrollView(
        child: PostCard(
          view: _view(repost: repost),
          focal: focal,
          graphActionsEnabled: false,
          actions: withActions
              ? PostActions(onReply: () {}, onLike: () {})
              : null,
        ),
      ),
    ),
    brightness: Brightness.dark,
    size: const Size(400, 800),
  );

  testWidgets('a one-line list row with actions is 132dp, targets 48dp', (
    tester,
  ) async {
    await pumpRow(tester, focal: false);

    // 11 top + 48 author row + 21 text + 44 action row (DzHome's drawn
    // height; the tap areas still reach 48) + 8 bottom (R1: 136 with a 48 dp
    // row; before R1 8 + 48 + 20 + 48 + 0 = 124).
    expect(tester.getSize(find.byType(PostCard)).height, closeTo(132, 1));
    // The accessibility node is the 48 dp tap area around the 44 dp box.
    final handle = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Like')).rect.height,
      AppSpacing.minTapTarget,
    );
    handle.dispose();
    // The avatar circle starts 14dp down, as in the designs (R1: was 12).
    expect(
      tester.getTopLeft(find.byType(CircleAvatar)).dy -
          tester.getTopLeft(find.byType(PostCard)).dy,
      closeTo(14, 0.5),
    );
    expectNoOverflow(tester);
  });

  testWidgets('without actions: 11dp on top, 4 + 12dp below the text', (
    tester,
  ) async {
    await pumpRow(tester, focal: false, withActions: false);

    // 11 + 48 author row + 21 text + 4 spacer + 12 bottom (R1: was 8 top and
    // 92 in all).
    expect(tester.getSize(find.byType(PostCard)).height, closeTo(96, 1));
    expectNoOverflow(tester);
  });

  testWidgets('a repost label keeps the full 12dp above it', (tester) async {
    await pumpRow(tester, focal: false, repost: true);

    expect(
      tester.getTopLeft(find.byType(PostContextLabel)).dy -
          tester.getTopLeft(find.byType(PostCard)).dy,
      closeTo(AppSpacing.smd, 0.5),
    );
    expectNoOverflow(tester);
  });

  testWidgets('the open post keeps its 12dp padding', (tester) async {
    await pumpRow(tester, focal: true);

    final card = tester.getRect(find.byType(PostCard));
    final bar = tester.getRect(find.byType(PostActionBar));
    expect(card.bottom - bar.bottom, closeTo(AppSpacing.smd, 0.5));
  });
}
