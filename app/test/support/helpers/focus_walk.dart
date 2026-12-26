import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dzeroth/core/widgets/layout/app_focus_reveal.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'contrast.dart';

/// One place Tab stops at.
class FocusStop {
  const FocusStop(this.name, this.rect, this.seen, {this.covered = false});

  /// The widgets around it, the nearest first.
  final String name;
  final Rect rect;

  /// The pixels its keyboard focus changes by 3:1 or more (WCAG 1.4.11).
  final int seen;

  /// Its middle is under something else (the floating bar of a phone) or past
  /// the edge of its list or the window.
  final bool covered;

  /// Seen all along at least the shorter side of a small button.
  bool get isSeen => seen >= 40;

  @override
  String toString() =>
      '$name at $rect: $seen pixels${covered ? ', covered' : ''}';
}

/// Presses Tab through the page, up to [limit] stops or until it comes round
/// again, and measures how the keyboard focus of each is drawn.
///
/// What is measured is the difference between the two highlight modes, so
/// neither the scrolling to a stop nor its content counts. Text fields are
/// left out: their border shows the focus in both modes.
Future<List<FocusStop>> walkFocus(WidgetTester tester, {int limit = 90}) async {
  final manager = FocusManager.instance;
  final strategy = manager.highlightStrategy;
  final stops = <FocusStop>[];
  final visited = <FocusNode>{};
  try {
    for (var i = 0; i < limit; i++) {
      manager.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final node = manager.primaryFocus;
      // `AppWidget` has it above every page; the rigs build their own app.
      AppFocusReveal.reveal(node);
      // A list around a list, then the bar, take a frame each.
      for (var frame = 0; frame < 4; frame++) {
        await tester.pump();
      }
      await _still(tester);
      final context = node?.context;
      // A page without a control has the focus itself.
      if (node == null || node is FocusScopeNode) break;
      if (context == null || !visited.add(node)) break;
      if (context.findAncestorStateOfType<EditableTextState>() != null ||
          context.widget is EditableText) {
        continue;
      }
      final view = tester.view.physicalSize / tester.view.devicePixelRatio;
      final area = node.rect.inflate(6).intersect(Offset.zero & view);
      final rect = node.rect;
      final covered = !_isOnTop(tester, node);
      if (area.isEmpty || area.width < 1 || area.height < 1) {
        stops.add(FocusStop(_name(context), rect, 0, covered: true));
        continue;
      }
      final shown = await _shoot(tester, area);
      manager.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
      await _still(tester);
      final hidden = await _shoot(tester, area);
      var seen = _changed(hidden, shown);
      if (seen < 40) {
        // A sign of its own may show in both modes: without the focus, then.
        manager.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
        node.unfocus();
        await _still(tester);
        seen = math.max(seen, _changed(await _shoot(tester, area), shown));
        node.requestFocus();
        await _still(tester);
      }
      stops.add(FocusStop(_name(context), rect, seen, covered: covered));
    }
  } finally {
    manager.highlightStrategy = strategy;
  }
  return stops;
}

bool _isOnTop(WidgetTester tester, FocusNode node) {
  final box = node.context?.findRenderObject();
  return tester
      .hitTestOnBinding(node.rect.center)
      .path
      .any((entry) => entry.target == box);
}

/// Past the fades of the highlight; not `pumpAndSettle`, for a page with
/// something that never stops.
Future<void> _still(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

Future<ByteData> _shoot(WidgetTester tester, Rect area) async =>
    (await tester.runAsync(() async {
      final view = tester.binding.renderViews.first;
      final ratio = tester.view.devicePixelRatio;
      // ignore: invalid_use_of_protected_member
      final layer = view.debugLayer! as OffsetLayer;
      final image = await layer.toImage(
        Rect.fromLTWH(
          area.left * ratio,
          area.top * ratio,
          area.width * ratio,
          area.height * ratio,
        ),
      );
      final bytes = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      image.dispose();
      return bytes!;
    }))!;

int _changed(ByteData a, ByteData b) {
  Color at(ByteData d, int i) =>
      Color.fromARGB(255, d.getUint8(i), d.getUint8(i + 1), d.getUint8(i + 2));
  var count = 0;
  for (var i = 0; i < a.lengthInBytes; i += 4) {
    if (a.getUint32(i) == b.getUint32(i)) continue;
    if (contrast(at(a, i), at(b, i)) >= 3) count++;
  }
  return count;
}

const _plain = {
  'Actions', 'Align', 'Builder', 'Center', 'Column', 'ConstrainedBox', //
  'CustomPaint', 'DecoratedBox', 'ExcludeSemantics', 'Expanded', 'Flexible',
  'Focus', 'GestureDetector', 'IconButton', 'Ink', 'InkResponse', 'InkWell',
  'KeyedSubtree', 'Material', 'MouseRegion', 'Opacity', 'Padding', 'Row',
  'Semantics', 'SizedBox', 'Stack', 'Tooltip',
};

String _name(BuildContext context) {
  final names = <String>[];
  context.visitAncestorElements((element) {
    final name = '${element.widget.runtimeType}';
    if (!name.startsWith('_InkResponse') &&
        !_plain.contains(name) &&
        !name.startsWith('_') &&
        !name.startsWith('Raw')) {
      names.add(name);
    }
    return names.length < 3;
  });
  return names.join(' < ');
}
