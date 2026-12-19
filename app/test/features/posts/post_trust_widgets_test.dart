import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/post_trust_widgets.dart';

void main() {
  testWidgets('FeedReasonChip renders label and opens explainer sheet on tap', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              FeedReasonChip(reason: pb.FeedReason.FEED_REASON_FOLLOWED),
              FeedReasonChip(reason: pb.FeedReason.FEED_REASON_UNSPECIFIED),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Following'), findsOneWidget);
    await tester.tap(find.text('Following'));
    await tester.pumpAndSettle();
    expect(find.text('Why am I seeing this?'), findsOneWidget);
    expect(
      find.text('You are seeing this post because you follow this account.'),
      findsOneWidget,
    );
  });

  testWidgets('ReplyLimitsNotice renders factual notice', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ReplyLimitsNotice()),
      ),
    );
    expect(find.text('This account limits who can reply'), findsOneWidget);
  });

  testWidgets('HiddenByAuthorReplyRow starts collapsed and reveals on tap', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: HiddenByAuthorReplyRow(child: Text('Actual reply text')),
        ),
      ),
    );
    expect(find.text('Hidden by author'), findsOneWidget);
    expect(find.text('Actual reply text'), findsNothing);

    await tester.tap(find.text('Hidden by author'));
    await tester.pumpAndSettle();
    expect(find.text('Actual reply text'), findsOneWidget);

    await tester.tap(find.text('Collapse'));
    await tester.pumpAndSettle();
    expect(find.text('Actual reply text'), findsNothing);
  });
}
