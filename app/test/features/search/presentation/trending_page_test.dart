import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/presentation/explore_trending_screen.dart';
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fakes/fake_search_repository.dart';
import '../../../support/fixtures/posts_fixtures.dart';
import '../../../support/rigs/search_field_rig.dart';
import '../../../support/rigs/context_pane_rig.dart';

/// "Talked about today": when the list was made, and the newest post at its
/// end.
void main() {
  Future<ContextPaneRig> open(
    WidgetTester tester, {
    DateTime? computedAt,
    SearchPostsPage Function()? posts,
  }) async {
    final rig = ContextPaneRig(
      search: FakeSearchRepository()
        ..trendsResult = TrendsResult(
          trends: [searchTrend('coffee', 1400, 1)],
          computedAt: computedAt,
          latest: Trend(tag: 'metro'),
        )
        ..postsHandler = (_, _, _) => posts?.call() ?? const SearchPostsPage(),
    );
    await rig.pump(
      tester,
      location: '/explore/trending',
      width: 390,
      page: (_) => const ExploreTrendingScreen(),
    );
    await tester.pumpAndSettle();
    return rig;
  }

  testWidgets('the newest post stands under Just posted', (tester) async {
    final rig = await open(
      tester,
      posts: () => SearchPostsPage(posts: [postView(1, text: 'Metro at 6 AM')]),
    );
    expect(find.text('Just posted'), findsOneWidget);
    expect(find.byType(PostCard), findsOneWidget);
    expect(find.text('#metro'), findsNothing);
    expect(rig.search.calls.where((c) => c.startsWith('posts:')), [
      'posts:#metro:SEARCH_TAB_LATEST',
    ]);
  });

  testWidgets('no post, or a failure: the hashtag itself', (tester) async {
    await open(tester);
    expect(find.text('#metro'), findsOneWidget);
    expect(find.text('Just posted'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await open(tester, posts: () => throw Exception('down'));
    expect(find.text('#metro'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('says when the list was made', (tester) async {
    final now = DateTime.now();
    await open(
      tester,
      computedAt: DateTime(now.year, now.month, now.day, 0, 1),
    );
    // The clock's own space before AM.
    expect(find.textContaining(RegExp(r'^Updated 12:01\sAM$')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await open(
      tester,
      computedAt: DateTime(now.year, now.month, now.day - 1, 9),
    );
    expect(
      find.textContaining(RegExp(r'^Updated yesterday, 9:00\sAM$')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    await open(tester, computedAt: DateTime(2024, 3, 5, 9));
    expect(find.text('Updated Mar 5, 2024'), findsOneWidget);
  });
}
