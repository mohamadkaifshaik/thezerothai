import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_chrome.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The shared pieces of the editor's chrome.
void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: child),
      ),
    ),
  );

  testWidgets('the palette rail: ✕ first, then 11 swatches', (tester) async {
    int? picked;
    var closed = false;
    await pump(
      tester,
      SizedBox(
        height: 800,
        child: PaletteRail(
          selected: 2,
          onSelected: (i) => picked = i,
          onClose: () => closed = true,
        ),
      ),
    );
    for (final colour in kEditorPalette) {
      expect(find.bySemanticsLabel(colour.name), findsOneWidget);
    }
    await tester.tap(find.bySemanticsLabel('Blue'));
    expect(picked, 8);
    await tester.tap(find.bySemanticsLabel('Close'));
    expect(closed, isTrue);
  });

  testWidgets('the size slider: up is bigger', (tester) async {
    var value = 5.0;
    await pump(
      tester,
      StatefulBuilder(
        builder: (context, setState) => SizedBox(
          height: 240,
          child: EditorSizeSlider(
            value: value,
            min: 0,
            max: 10,
            label: 'Brush size',
            tapered: true,
            onChanged: (v) => setState(() => value = v),
          ),
        ),
      ),
    );
    await tester.drag(find.byType(EditorSizeSlider), const Offset(0, -60));
    await tester.pump();
    expect(value, greaterThan(5));
    await tester.drag(find.byType(EditorSizeSlider), const Offset(0, 400));
    await tester.pump();
    expect(value, 0);
    expect(find.bySemanticsLabel('Brush size'), findsOneWidget);
  });

  testWidgets('a selected round button is white with a black icon', (
    tester,
  ) async {
    await pump(
      tester,
      const EditorRoundButton(
        icon: Icons.undo,
        label: 'Undo',
        selected: true,
        onPressed: null,
      ),
    );
    final icon = tester.widget<Icon>(find.byIcon(Icons.undo));
    expect(icon.color, Colors.black);
    expect(tester.getSize(find.byType(EditorRoundButton)), const Size(56, 56));
  });

  testWidgets('the trash target reads Drag here to delete', (tester) async {
    await pump(tester, const TrashTarget(active: true));
    expect(find.bySemanticsLabel('Drag here to delete'), findsOneWidget);
  });
}
