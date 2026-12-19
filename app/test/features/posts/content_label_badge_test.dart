import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dzeroth/features/posts/domain/content_label.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/post_content_label_badge.dart';

void main() {
  test('PostContentLabel maps to/from wire values', () {
    for (final label in PostContentLabel.values) {
      expect(PostContentLabel.fromWire(label.wire), label);
    }
  });

  test('mediaHasAiDisclosure checks isAiGenerated, bit 8, and post fallback', () {
    expect(
      mediaHasAiDisclosure(common.MediaRef(isAiGenerated: true)),
      isTrue,
    );
    expect(
      mediaHasAiDisclosure(common.MediaRef(videoLabels: 8)),
      isTrue,
    );
    expect(
      mediaHasAiDisclosure(common.MediaRef(), postMadeWithAi: true),
      isTrue,
    );
    expect(mediaHasAiDisclosure(common.MediaRef()), isFalse);
  });

  testWidgets('PostContentLabelBadge renders pill for set label and nothing for UNSPECIFIED', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              PostContentLabelBadge(label: pb.ContentLabel.CONTENT_LABEL_FACT),
              PostContentLabelBadge(
                label: pb.ContentLabel.CONTENT_LABEL_UNSPECIFIED,
              ),
              AiGeneratedBadge(),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Fact'), findsOneWidget);
    expect(find.text('No label'), findsNothing);
    expect(find.text('AI-generated'), findsOneWidget);
  });
}
