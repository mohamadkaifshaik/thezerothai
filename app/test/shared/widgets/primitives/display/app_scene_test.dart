import 'package:dzeroth/core/icons/svg_path_parser.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('every drawing has shapes, and every shape is a path', () {
    for (final kind in AppSceneKind.values) {
      final shapes = sceneShapes(kind);
      expect(shapes, isNotEmpty, reason: kind.name);
      for (final shape in shapes) {
        expect(
          tryParseSvgPath(shape.path),
          isNotNull,
          reason: '${kind.name}: ${shape.path}',
        );
        expect(
          shape.fill != null || shape.stroke != null,
          isTrue,
          reason: '${kind.name} draws nothing for ${shape.path}',
        );
      }
    }
  });

  test('a drawing covers its box and keeps its shape', () {
    // Wide: the width decides, the top and bottom are cut alike.
    expect(
      sceneCover(const Size(400, 100)),
      const Rect.fromLTWH(0, -100, 400, 300),
    );
    // Tall: the height decides.
    expect(
      sceneCover(const Size(100, 300)),
      const Rect.fromLTWH(-150, 0, 400, 300),
    );
  });

  testWidgets('is decoration unless it is given a label', (tester) async {
    final handle = tester.ensureSemantics();
    Widget host(Widget child) => Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: SizedBox.square(dimension: 76, child: child)),
    );
    await tester.pumpWidget(host(const AppScene(AppSceneKind.lake)));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(AppScene)), const Size(76, 76));
    expect(find.semantics.byLabel(RegExp('.+')), findsNothing);
    await tester.pumpWidget(
      host(const AppScene(AppSceneKind.lake, semanticLabel: 'A lake')),
    );
    expect(find.bySemanticsLabel('A lake'), findsOneWidget);
    handle.dispose();
  });
}
