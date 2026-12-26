import '../../../../../support/helpers/dz_finders.dart';

import 'package:dzeroth/core/icons/dz_icon.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_chrome.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_controls.dart';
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

  for (final (wide, width) in [(false, 390.0), (true, 280.0)]) {
    testWidgets('the 11 swatches, ${wide ? 'six across' : 'in one row'}', (
      tester,
    ) async {
      int? picked;
      await pump(
        tester,
        SizedBox(
          width: width,
          child: EditorSwatches(
            label: 'Brush colour',
            wide: wide,
            selected: kEditorPalette[2].argb,
            onSelected: (argb) => picked = argb,
          ),
        ),
      );
      final tops = {
        for (final colour in kEditorPalette)
          tester.getTopLeft(find.bySemanticsLabel(colour.name)).dy,
      };
      expect(tops, hasLength(wide ? 2 : 1));
      await tester.tap(find.bySemanticsLabel('Blue'));
      expect(picked, 0xff007aff);
    });
  }

  testWidgets('the size slider: towards the end is bigger', (tester) async {
    var value = 5.0;
    await pump(
      tester,
      StatefulBuilder(
        builder: (context, setState) => SizedBox(
          width: 240,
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
    await tester.drag(find.byType(EditorSizeSlider), const Offset(60, 0));
    await tester.pump();
    expect(value, greaterThan(5));
    await tester.drag(find.byType(EditorSizeSlider), const Offset(-400, 0));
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
        width: 240,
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
    // The painted track starts and ends 14 inside.
    await tester.tapAt(Offset(rect.right - 14, rect.center.dy));
    expect(value, closeTo(10, 1e-9));
    await tester.tapAt(Offset(rect.left + 14, rect.center.dy));
    expect(value, closeTo(0, 1e-9));
    await tester.tapAt(rect.center);
    expect(value, closeTo(5, 1e-9));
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
        icon: DzIcons.undo,
        label: 'Undo',
        selected: true,
        onPressed: null,
      ),
    );
    final icon = tester.widget<DzIcon>(findDz(DzIcons.undo));
    expect(icon.color, Colors.black);
    expect(tester.getSize(find.byType(EditorRoundButton)), const Size(48, 48));
  });

  testWidgets('the trash target reads Drag here to delete', (tester) async {
    await pump(tester, const TrashTarget(active: true));
    expect(find.bySemanticsLabel('Drag here to delete'), findsOneWidget);
  });
}
