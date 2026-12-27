// Guard for the shared values of the interface (`core/theme`): a font weight
// or a gap that has a name there is not written out in a widget.
//
// Only what has an equal: 10 or 14 dp have no name, and stay numbers. A size
// or a corner written out may only become rarer (a painter draws its own).
//
// Limits: this reads the source text. It sees the plain numbers of an
// `EdgeInsets` and of a `SizedBox` that is a gap, not those in a sum.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _weight = RegExp(r'(?<!\w)FontWeight\.(w[1-9]00|bold|normal)\b');
final _insets = RegExp(
  r'EdgeInsets(?:Directional)?\.(?:all|only|symmetric|fromLTRB|fromSTEB)'
  r'\(((?:[^()]|\([^()]*\))*)\)',
);
final _named = RegExp(
  r'(?<![\w.*/+\-])(?<![*/+\-] )(?:4|8|12|16|24|32|48)(?:\.0)?(?![\w.])'
  r'(?!\s*[*/+\-])',
);
final _gap = RegExp(
  r'SizedBox\((?:height|width): (?:4|8|12|16|24|32|48)(?:\.0)?\)',
);
final _size = RegExp(r'fontSize: \d');
final _corner = RegExp(r'Radius\.circular\(\d');

/// What [source] writes out, by kind. Line comments do not count.
Map<String, int> writtenOut(String source) {
  final code = source.replaceAll(RegExp(r'(?<!:)//[^\n]*'), '');
  return {
    'weights': _weight.allMatches(code).length,
    'gaps':
        _gap.allMatches(code).length +
        _insets
            .allMatches(code)
            .fold(0, (n, m) => n + _named.allMatches(m[1]!).length),
    'sizes': _size.allMatches(code).length,
    'corners': _corner.allMatches(code).length,
  };
}

void main() {
  test('it sees what it looks for', () {
    expect(
      writtenOut('''
        const EdgeInsets.fromLTRB(16, 10, 12.0, 0);
        EdgeInsets.only(top: open ? 8 : 0, left: AppSpacing.md - 4);
        const SizedBox(height: 24); const SizedBox(width: 10);
        // FontWeight.w700
        TextStyle(fontSize: 18, fontWeight: FontWeight.w600);
        BorderRadius.circular(6);
      '''),
      {'weights': 1, 'gaps': 4, 'sizes': 1, 'corners': 1},
    );
  });

  test('a value that has a name is used by its name', () {
    final total = {'weights': 0, 'gaps': 0, 'sizes': 0, 'corners': 0};
    final where = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      final path = file.path.replaceAll(r'\', '/');
      if (file is! File || !path.endsWith('.dart')) continue;
      if (path.startsWith('lib/core/theme/')) continue;
      if (path.startsWith('lib/gen/')) continue;
      final found = writtenOut(file.readAsStringSync());
      found.forEach((kind, n) => total[kind] = total[kind]! + n);
      if (found['weights']! + found['gaps']! > 0) where.add('$path $found');
    }
    expect(where, isEmpty, reason: 'use AppTypeTokens and AppSpacing');
    // Lower these when one goes: AppFontSize and AppRadius have the shared
    // ones. The rest are single display sizes, and shapes that are drawn.
    expect(total['sizes'], lessThanOrEqualTo(7));
    expect(total['corners'], lessThanOrEqualTo(24));
  });
}
