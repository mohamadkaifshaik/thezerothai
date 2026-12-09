import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/shared/widgets/post/media/post_media.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/rigs/theme_harness.dart';

List<common.MediaRef> _images(int n) => [
  for (var i = 0; i < n; i++)
    common.MediaRef(mediaId: 'm$i', altText: '', width: 900, height: 1600),
];

/// A row of several images always opens on its first image. In a feed that
/// keeps its scroll offset (a PageStorageKey, as Home's tabs have), the row
/// used to read the feed's saved vertical offset as its own and open on its
/// last image.
void main() {
  testWidgets('a row built after the feed scrolled opens on image 1', (
    tester,
  ) async {
    await pumpThemed(
      tester,
      ListView.builder(
        key: const PageStorageKey('feed'),
        itemCount: 30,
        itemBuilder: (context, i) => i % 5 == 4
            ? PostMedia(
                key: ValueKey('row$i'),
                media: _images(4),
                showPageIndicator: true,
              )
            : SizedBox(height: 300, child: Text('post $i')),
      ),
      size: const Size(400, 800),
    );

    // Scroll far enough that later rows are built fresh, and let the feed
    // save its offset (it does when a scroll ends).
    await tester.drag(find.byType(ListView).first, const Offset(0, -3000));
    await tester.pumpAndSettle();

    final rows = find.descendant(
      of: find.byType(PostMedia),
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
      ),
    );
    expect(rows, findsWidgets);
    for (final row in rows.evaluate()) {
      final state = (row as StatefulElement).state as ScrollableState;
      expect(state.position.pixels, 0, reason: 'opens on image 1');
    }
    expect(find.text('1/4'), findsWidgets);
    expect(find.text('4/4'), findsNothing);
  });
}
