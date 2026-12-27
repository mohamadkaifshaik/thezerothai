import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dzeroth/core/icons/dz_icon.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'contrast.dart';

/// The texts and icons of the page that are too faint on what is behind them:
/// WCAG 1.4.3 (text 4.5:1, large text 3:1) and 1.4.11 (icons 3:1).
///
/// The colour behind is the most common one in the box of the text in the
/// picture of the page. Not checked: what is over a picture, what a dialog
/// dims, what is partly covered or fading, and controls that are off (exempt).
Future<List<String>> faintInk(WidgetTester tester) async {
  final picture = await _Picture.of(tester);
  final faint = <String>[];
  void check(Element element, Color color, double least, String what) {
    final box = element.renderObject;
    if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return;
    if (_isBehind(element) || _isOff(element, color)) return;
    if (_isFading(box) || _isCovered(tester, box)) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final behind = picture.fillOf(rect);
    if (behind == null) return;
    final ink = Color.alphaBlend(color, behind);
    final ratio = contrast(ink, behind);
    // The same colour: it is hidden on purpose, or under something else.
    if (ratio >= least || ratio < 1.05 || !picture.shows(rect, ink)) return;
    faint.add(
      '${ratio.toStringAsFixed(2)}:1, not $least:1: $what, '
      '${_hex(ink)} on ${_hex(behind)}, in ${_place(element)}',
    );
  }

  for (final element in find.byType(RichText).evaluate()) {
    final text = element.renderObject! as RenderParagraph;
    text.text.visitChildren((span) {
      if (span is! TextSpan || (span.text ?? '').trim().isEmpty) return true;
      final style = (text.text.style ?? const TextStyle()).merge(span.style);
      final size = text.textScaler.scale(style.fontSize ?? 14);
      final bold = (style.fontWeight ?? FontWeight.w400).value >= 700;
      check(
        element,
        style.color ?? const Color(0xFF000000),
        size >= 24 || bold && size >= 18.66 ? 3 : 4.5,
        '"${span.text!.trim()}"',
      );
      return true;
    });
  }
  for (final element in find.byType(DzIcon).evaluate()) {
    final icon = element.widget as DzIcon;
    final color = icon.color ?? IconTheme.of(element).color;
    if (color != null) check(element, color, 3, 'an icon');
  }
  return faint;
}

/// What a screen reader cannot say well: a control without a name or without
/// a role ("button"), and a picture without a description.
Future<List<String>> unspoken(WidgetTester tester) async {
  final handle = tester.ensureSemantics();
  await tester.pump();
  final problems = <String>[];
  void visit(SemanticsNode node) {
    final data = node.getSemanticsData();
    final flags = data.flagsCollection;
    if (!flags.isHidden && !node.isMergedIntoParent) {
      final says = [
        data.label,
        data.value,
        data.tooltip,
        data.hint,
      ].where((text) => text.isNotEmpty).join(', ').replaceAll('\n', ', ');
      final size = '${node.rect.width.round()} x ${node.rect.height.round()}';
      final acts = data.hasAction(SemanticsAction.tap);
      if (acts && says.isEmpty) {
        problems.add('a control of $size has no name');
      } else if (flags.isImage && says.isEmpty) {
        problems.add('a picture of $size has no description');
      } else if (acts && !_hasRole(flags) && !_barriers.contains(says)) {
        problems.add('"$says" can be pressed and does not say that');
      }
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  handle.dispose();
  return problems;
}

/// Flutter's own names of the space around a dialog, a sheet and a menu.
const _barriers = {'Scrim', 'Close', 'Dismiss', 'Dismiss menu'};

bool _hasRole(SemanticsFlags flags) =>
    flags.isButton ||
    flags.isLink ||
    flags.isTextField ||
    flags.isSlider ||
    flags.isInMutuallyExclusiveGroup ||
    flags.isChecked != ui.CheckedState.none ||
    flags.isToggled != ui.Tristate.none;

/// Under a dialog, a sheet or a menu, also one of a navigator further up.
bool _isBehind(BuildContext context) {
  var route = ModalRoute.of(context);
  while (route != null) {
    if (!route.isCurrent) return true;
    final above = route.navigator?.context;
    route = above == null ? null : ModalRoute.of(above);
  }
  return false;
}

bool _isOff(Element element, Color color) {
  if (color == Theme.of(element).disabledColor ||
      color == element.appColors.disabledPillLabel) {
    return true;
  }
  var off = false;
  element.visitAncestorElements((above) {
    final widget = above.widget;
    off =
        widget is Semantics && widget.properties.enabled == false ||
        // A page behind an overlay that is not a route (signing out).
        widget is ExcludeFocus && widget.excluding;
    return !off;
  });
  return off;
}

/// On its way in or out: judged when it is there.
bool _isFading(RenderObject object) {
  for (RenderObject? at = object; at != null; at = at.parent) {
    if (at is RenderOpacity && at.opacity < 1) return true;
    if (at is RenderAnimatedOpacity && at.opacity.value < 1) return true;
  }
  return false;
}

/// Some of it is under something else (a bar, a badge) or cut off.
bool _isCovered(WidgetTester tester, RenderBox box) {
  for (RenderObject? at = box; at != null; at = at.parent) {
    // No pointer finds it, whatever is over it.
    if (at is RenderIgnorePointer && at.ignoring) return false;
    // Off, and dimmed by whatever took its pointers.
    if (at is RenderAbsorbPointer && at.absorbing) return true;
  }
  final size = box.size;
  return [
    size.centerLeft(const Offset(1, 0)),
    size.center(Offset.zero),
    size.centerRight(const Offset(-1, 0)),
    size.bottomCenter(const Offset(0, -1)),
  ].any(
    (point) => !tester
        .hitTestOnBinding(box.localToGlobal(point))
        .path
        .any((entry) => entry.target == box),
  );
}

String _place(Element element) {
  final names = <String>[];
  element.visitAncestorElements((above) {
    final name = '${above.widget.runtimeType}'.split('<').first;
    if (_ours.hasMatch(name)) names.add(name);
    return names.length < 3;
  });
  return names.join(' < ');
}

/// The widgets worth naming: rows, cards, pages.
final _ours = RegExp(
  r'^(?!_)(\w*(Row|Card|Screen|Page|Sheet|Dialog|Bar|Button|Pill|Tile|Avatar|'
  r'Panel|Header|Rail|Badge|Field|Strip|Line|View|Bubble|Frame))$',
);

String _hex(Color color) =>
    '#${color.toARGB32().toRadixString(16).substring(2)}';

/// The pixels of the page.
class _Picture {
  _Picture(this._bytes, this._size, this._ratio);

  final ByteData _bytes;
  final Size _size;
  final double _ratio;

  static Future<_Picture> of(WidgetTester tester) async {
    final size = tester.view.physicalSize;
    final bytes = await tester.runAsync(() async {
      // ignore: invalid_use_of_protected_member
      final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
      final image = await layer.toImage(Offset.zero & size);
      final bytes = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      image.dispose();
      return bytes!;
    });
    return _Picture(bytes!, size, tester.view.devicePixelRatio);
  }

  Iterable<int> _pixels(Rect rect) sync* {
    final area = Rect.fromLTRB(
      rect.left * _ratio,
      rect.top * _ratio,
      rect.right * _ratio,
      rect.bottom * _ratio,
    ).intersect(Offset.zero & _size);
    for (var y = area.top.round(); y < area.bottom.round(); y++) {
      for (var x = area.left.round(); x < area.right.round(); x++) {
        yield _bytes.getUint32((y * _size.width.round() + x) * 4);
      }
    }
  }

  static Color _color(int rgba) =>
      Color.fromARGB(255, rgba >> 24 & 255, rgba >> 16 & 255, rgba >> 8 & 255);

  /// The one colour behind what is in [rect]; null over a picture.
  Color? fillOf(Rect rect) {
    final counts = <int, int>{};
    var all = 0;
    for (final pixel in _pixels(rect)) {
      counts[pixel] = (counts[pixel] ?? 0) + 1;
      all++;
    }
    if (all == 0) return null;
    final most = counts.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return most.value < all * 0.3 ? null : _color(most.key);
  }

  /// Some of [ink] is there: it is not covered or scrolled away.
  bool shows(Rect rect, Color ink) {
    var count = 0;
    for (final pixel in _pixels(rect)) {
      final color = _color(pixel);
      final off =
          (color.r - ink.r).abs() +
          (color.g - ink.g).abs() +
          (color.b - ink.b).abs();
      if (off < 0.05 && ++count >= 3) return true;
    }
    return false;
  }
}
