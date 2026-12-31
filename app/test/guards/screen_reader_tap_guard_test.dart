// Guard for buttons and links a screen reader can say but not press.
//
// `Semantics(excludeSemantics: true)` replaces everything below it, the tap of
// the InkWell or button included. With `button` or `link` it must therefore
// pass the tap on itself (`onTap:`): without it the control is announced and
// a double tap does nothing.
//
// Limits: this reads the source text, one `Semantics(` call at a time. A tap
// given by a widget above the call is not seen: list that file in [_tapAbove].
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The tap is on an ink well around the call, which keeps its semantics.
const _tapAbove = {
  'lib/features/posts/presentation/media_viewer/photo_bottom_panel.dart',
};

/// The named arguments of the call whose `(` is at [open] in [source], as
/// written.
Map<String, String> callArguments(String source, int open) {
  final parts = <String>[];
  final part = StringBuffer();
  String? quote;
  var depth = 0;
  for (var i = open; i < source.length; i++) {
    final c = source[i];
    if (quote != null) {
      part.write(c);
      if (c == r'\') {
        i++;
      } else if (source.startsWith(quote, i)) {
        i += quote.length - 1;
        quote = null;
      }
      continue;
    }
    if (source.startsWith('//', i)) {
      final end = source.indexOf('\n', i);
      i = end < 0 ? source.length : end;
      continue;
    }
    if (c == "'" || c == '"') {
      quote = source.startsWith(c * 3, i) ? c * 3 : c;
      part.write(c);
      i += quote.length - 1;
      continue;
    }
    if (c == '(' || c == '[' || c == '{') depth++;
    if (c == ')' || c == ']' || c == '}') depth--;
    if (depth == 0 || (depth == 1 && c == ',')) {
      parts.add(part.toString());
      part.clear();
      if (depth == 0) break;
      continue;
    }
    if (depth > 1 || i > open) part.write(c);
  }
  final named = RegExp(r'^\s*(\w+)\s*:\s*(.*)$', dotAll: true);
  return {
    for (final p in parts)
      if (named.firstMatch(p) case final m?) m.group(1)!: m.group(2)!.trim(),
  };
}

/// The 1-based lines of [source] with a control that has no tap to give.
List<int> deafControls(String source) => [
  for (final m in RegExp(r'\bSemantics\(').allMatches(source))
    if (callArguments(source, m.end - 1) case final args)
      if (args['excludeSemantics'] == 'true' &&
          ((args['button'] ?? 'false') != 'false' ||
              (args['link'] ?? 'false') != 'false') &&
          args['enabled'] != 'false' &&
          !args.containsKey('onTap'))
        '\n'.allMatches(source.substring(0, m.start)).length + 1,
];

void main() {
  test('finds a planted control without its tap', () {
    const deaf = '''
a
Semantics(
  button: true,
  label: 'Open (all), now', // a note, with a comma
  excludeSemantics: true,
  child: InkWell(onTap: open),
)''';
    expect(deafControls(deaf), [2]);
    expect(
      deafControls(deaf.replaceFirst('  child', '  onTap: open,\n  child')),
      isEmpty,
    );
    expect(deafControls(deaf.replaceFirst('exclude', 'x')), isEmpty);
    expect(deafControls(deaf.replaceFirst('button: true', 'a: 1')), isEmpty);
    expect(
      deafControls(deaf.replaceFirst('button', 'enabled: false,\n  button')),
      isEmpty,
    );
  });

  test('every button and link a screen reader reads can be pressed', () {
    final found = <String>[];
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      final path = file.path.replaceAll(r'\', '/');
      if (!path.endsWith('.dart') || _tapAbove.contains(path)) continue;
      for (final line in deafControls(file.readAsStringSync())) {
        found.add('$path:$line');
      }
    }
    expect(
      found,
      isEmpty,
      reason:
          'excludeSemantics drops the tap of the child: give the same tap to '
          'this Semantics as onTap',
    );
  });
}
