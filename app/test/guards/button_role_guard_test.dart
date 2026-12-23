// Guard for what a button's colour means: teal (`primary`) is the main action
// of a page or a sheet, navy is an action inside a row or a card. It says what
// the button does, so it never changes with the width of the window.
//
// The scan finds a variant chosen between the two (`x ? navy : primary`).
//
// Limits: this reads the source text, so a variant picked through a variable
// or a switch is not seen.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The 1-based lines of [source] that choose between navy and primary.
List<int> roleChoices(String source) {
  final choice = RegExp(
    r'\?\s*AppButtonVariant\.(navy|primary)\s*'
    r':\s*AppButtonVariant\.(navy|primary)\b',
  );
  return [
    for (final m in choice.allMatches(source))
      '\n'.allMatches(source.substring(0, m.start)).length + 1,
  ];
}

void main() {
  test('finds a planted choice, over one line or several', () {
    expect(
      roleChoices(
        'a\nvariant: phone ? AppButtonVariant.navy : AppButtonVariant.primary,',
      ),
      [2],
    );
    expect(
      roleChoices(
        'variant: wide\n    ? AppButtonVariant.primary\n'
        '    : AppButtonVariant.navy,',
      ),
      hasLength(1),
    );
    expect(
      roleChoices(
        'variant: on ? AppButtonVariant.outline : AppButtonVariant.navy,',
      ),
      isEmpty,
    );
  });

  test("a button's colour does not change with the window", () {
    final found = <String>[];
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final path = file.path.replaceAll(r'\', '/');
      for (final line in roleChoices(file.readAsStringSync())) {
        found.add('$path:$line');
      }
    }
    expect(
      found,
      isEmpty,
      reason:
          'primary is the main action of a page or sheet, navy an action '
          'inside a row: pick one for every width',
    );
  });
}
