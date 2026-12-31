import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:dzeroth/shared/widgets/post/card/timeline_gap_row.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../../support/fixtures/posts_fixtures.dart';

class _MockGraphRepository extends Mock implements GraphRepository {}

/// What a screen reader presses: its tap goes through the semantics, never
/// through the pixels.
void main() {
  testWidgets('the avatar and the name of a post open the profile', (
    tester,
  ) async {
    final now = DateTime.now().toUtc();
    final graph = _MockGraphRepository();
    when(() => graph.cached(any())).thenReturn(null);
    final opened = <String>[];
    await tester.pumpWidget(
      RepositoryProvider<GraphRepository>.value(
        value: graph,
        child: MaterialApp(
          theme: appLightTheme,
          home: Scaffold(
            body: PostCard(
              view: pb.PostView(
                post: pb.Post(
                  postId: postId(7),
                  text: 'hello',
                  author: common.AuthorSnapshot(
                    userId: 'u-ann',
                    handle: 'ann',
                    displayName: 'Ann',
                  ),
                  createdAt: Timestamp.fromDateTime(
                    now.subtract(const Duration(minutes: 5)),
                  ),
                ),
              ),
              viewerUserId: 'u0abcdefghijklmnopqrstuvw2',
              now: now,
              onOpenProfile: opened.add,
            ),
          ),
        ),
      ),
    );

    tester.semantics.tap(find.semantics.byLabel('Open profile of @ann'));
    tester.semantics.tap(find.semantics.byLabel(RegExp(r'^Ann, .*@ann')).first);
    expect(opened, ['u-ann', 'u-ann']);
  });

  testWidgets('"Show more posts" loads them', (tester) async {
    var asked = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        home: Scaffold(
          body: TimelineGapRow(loading: false, onTap: () => asked++),
        ),
      ),
    );
    tester.semantics.tap(find.semantics.byLabel('Show more posts'));
    expect(asked, 1);
  });
}
