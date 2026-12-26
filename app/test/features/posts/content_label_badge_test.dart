import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dzeroth/features/posts/domain/content_label.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/post_content_label_badge.dart';

import '../../support/helpers/contrast.dart';

void main() {
  test('PostContentLabel maps to/from wire values', () {
    for (final label in PostContentLabel.values) {
      expect(PostContentLabel.fromWire(label.wire), label);
    }
  });

  test(
    'mediaHasAiDisclosure checks isAiGenerated, bit 8, and post fallback',
    () {
      expect(
        mediaHasAiDisclosure(common.MediaRef(isAiGenerated: true)),
        isTrue,
      );
      expect(mediaHasAiDisclosure(common.MediaRef(videoLabels: 8)), isTrue);
      expect(
        mediaHasAiDisclosure(common.MediaRef(), postMadeWithAi: true),
        isTrue,
      );
      expect(mediaHasAiDisclosure(common.MediaRef()), isFalse);
    },
  );

  testWidgets(
    'PostContentLabelBadge renders pill for set label and nothing for UNSPECIFIED',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                PostContentLabelBadge(
                  label: pb.ContentLabel.CONTENT_LABEL_FACT,
                ),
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
      expect(find.text('Made with AI'), findsOneWidget);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets('the AI label over a picture reads on any picture in the '
        '${brightness.name} theme', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(brightness: brightness),
          home: const Scaffold(body: AiGeneratedBadge(onDarkOverlay: true)),
        ),
      );
      final ink = tester.widget<Text>(find.text('Made with AI')).style!.color!;
      final patch =
          (tester
                      .widget<Container>(
                        find.descendant(
                          of: find.byType(AiGeneratedBadge),
                          matching: find.byType(Container),
                        ),
                      )
                      .decoration!
                  as BoxDecoration)
              .color!;
      for (final picture in const [
        Color(0xFF000000),
        Color(0xFF808080),
        Color(0xFFFFFFFF),
      ]) {
        expect(
          contrast(ink, Color.alphaBlend(patch, picture)),
          greaterThanOrEqualTo(4.5),
          reason: 'over $picture',
        );
      }
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('Rumor is drawn as a caution, not in the brand colour '
        '(${brightness.name})', (tester) async {
      final theme = buildAppTheme(brightness: brightness);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: PostContentLabelBadge(
              label: pb.ContentLabel.CONTENT_LABEL_RUMOR,
            ),
          ),
        ),
      );
      final colors = theme.extension<AppColors>()!;
      final ink = tester.widget<Text>(find.text('Rumor')).style!.color!;
      final fill =
          (tester
                      .widget<Container>(
                        find.descendant(
                          of: find.byType(PostContentLabelBadge),
                          matching: find.byType(Container),
                        ),
                      )
                      .decoration!
                  as BoxDecoration)
              .color!;
      expect((ink, fill), (colors.warning, colors.warningTint));
      expect(contrast(ink, fill), greaterThanOrEqualTo(4.5));
    });
  }
}
