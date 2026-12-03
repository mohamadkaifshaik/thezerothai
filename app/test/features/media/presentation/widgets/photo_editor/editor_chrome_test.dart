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

  testWidgets('the size slider: the track ends are min and max', (
    tester,
  ) async {
    var value = 5.0;
    await pump(
      tester,
      SizedBox(
        height: 240,
        child: EditorSizeSlider(
          value: value,
          min: 0,
          max: 10,
          label: 'Brush size',
          onChanged: (v) => value = v,
        ),
      ),
    );
    final rect = tester.getRect(find.byType(EditorSizeSlider));
    // The painted track runs from 14 below the top to 14 above the bottom.
    await tester.tapAt(Offset(rect.center.dx, rect.top + 14));
    expect(value, closeTo(10, 1e-9));
    await tester.tapAt(Offset(rect.center.dx, rect.bottom - 14));
    expect(value, closeTo(0, 1e-9));
    await tester.tapAt(rect.center);
    expect(value, closeTo(5, 1e-9));
  });

  testWidgets('the size slider fits an unbounded height', (tester) async {
    await pump(
      tester,
      SingleChildScrollView(
        child: EditorSizeSlider(
          value: 1,
          min: 0,
          max: 2,
          label: 'Text size',
          onChanged: (_) {},
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(EditorSizeSlider)).height, 240);
  });

  testWidgets('the top bar centres the title without leading buttons', (
    tester,
  ) async {
    await pump(
      tester,
      SizedBox(
        width: 400,
        child: EditorTopBar(
          title: 'Alt text',
          actionLabel: 'Done',
          onAction: () {},
        ),
      ),
    );
    final bar = tester.getRect(find.byType(EditorTopBar));
    final title = tester.getRect(find.text('Alt text'));
    expect(title.center.dx, closeTo(bar.center.dx, 0.5));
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
