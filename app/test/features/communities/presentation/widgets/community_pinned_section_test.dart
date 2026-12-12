import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/communities/presentation/widgets/community_pinned_section.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fixtures/posts_fixtures.dart';

/// The pinned section above a community feed: one "Pinned" label per post,
/// newest pin first, and nothing at all without pins.
void main() {
  Future<void> pump(WidgetTester tester, List<int> ids) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: Brightness.light),
        home: Scaffold(
          body: SingleChildScrollView(
            child: CommunityPinnedSection(
              posts: [for (final id in ids) postView(id)],
              viewerUserId: 'viewer',
              graphEnabled: false,
              reportsEnabled: false,
              engagementEnabled: false,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('labels each pinned post, in pin order', (tester) async {
    await pump(tester, [3, 2]);
    expect(find.bySemanticsLabel('Pinned post'), findsNWidgets(2));
    final first = tester.getTopLeft(
      find.byKey(ValueKey('community-pinned-${postId(3)}')),
    );
    final second = tester.getTopLeft(
      find.byKey(ValueKey('community-pinned-${postId(2)}')),
    );
    expect(first.dy, lessThan(second.dy));
  });

  testWidgets('no pins: nothing', (tester) async {
    await pump(tester, []);
    expect(
      find.byKey(const ValueKey('community-pinned-section')),
      findsNothing,
    );
  });
}
