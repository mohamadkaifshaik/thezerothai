// Guard for the shared parts of the interface: a raw Material part that has a
// shared version in the app may only become rarer.
//
// Each entry of [_ceilings] is the number of places in lib/ that still build
// the raw part themselves. A new one fails this test: use the shared part
// named beside it. A change that moves screens to the shared part lowers the
// number in the same change, so the way back is closed. A count below its
// ceiling passes, so that two changes that each remove one can both land.
//
// A part joins the list once its shared version exists.
//
// Limits: this reads the source text. It counts constructor calls
// (`TextButton(`, `TextButton.icon(`), not styles (`TextButton.styleFrom(`)
// or type names, and it cannot see a raw part inside a Material widget.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Where the shared parts live: they are built from the raw ones.
const _home = 'lib/shared/widgets/primitives/';

/// Raw part -> (places that may still build it, what to use).
const Map<String, (int, String)> _ceilings = {
  'AlertDialog': (0, 'AppConfirmDialog, or AppDialog in showAppDialog'),
  // The article reader's two bars fade with the scroll; the profile's bar
  // carries the cover's own buttons.
  'AppBar': (3, 'AppPageBar, or AppBackHeader in a column'),
  'CircularProgressIndicator': (0, 'AppSpinner, or AppLoadingView for a page'),
  'CircleAvatar': (0, 'AppAvatar, or AppIconDisc for an icon'),
  // The Post button of the narrow rail, Get Plus on the Premium art, the
  // profile cover's pill, and the New posts pill with its faces.
  'FilledButton': (4, 'AppPillButton'),
  // Buttons over photos and videos, and the composer's toolbar.
  'IconButton': (49, 'AppIconButton, or AppBackButton in a header'),
  // Their focus is a faint tint, which a keyboard user cannot find.
  'InkResponse': (0, 'AppInkResponse'),
  'InkWell': (0, 'AppInkWell'),
  // The sign-in providers, the profile cover's pill, the tiles of the
  // composer's tray and of the plan form.
  'OutlinedButton': (4, 'AppPillButton with AppButtonVariant.outline'),
  'SegmentedButton': (0, 'AppSegmentedChoice, or a segmented AppTabBar'),
  // The post that lost its poll or its plan offers Keep and Delete at once.
  'SnackBar': (1, 'showAppSnack'),
  // Not form fields: the text of a post, a reply, an article and a message
  // (6), what goes along with a shared post, the name of a group on its
  // picture, the search, and the photo and video editor's (3).
  'TextField': (12, 'AppTextField, or AppSearchBox for a search'),
  // Signing in, signing up and the password reset.
  'TextFormField': (4, 'AppTextField'),
  // The legal links under sign-in, the tiles of the plan form, the buttons
  // over an attached photo, and the Premium footer.
  'TextButton': (11, 'AppPillButton with AppButtonVariant.text'),
};

/// Constructor calls of [part] in [source], as 1-based lines. Line comments
/// do not count.
List<int> rawUses(String source, String part) {
  final code = source.replaceAllMapped(
    RegExp(r'(?<!:)//[^\n]*'),
    (m) => ' ' * m[0]!.length,
  );
  // The named constructors all build the part; `styleFrom` builds a style.
  final call = RegExp(
    r'(?<![\w.])'
    '$part'
    r'(?:<[^>()]*>)?(?:\.(?!styleFrom\b)\w+)?\(',
  );
  return [
    for (final m in call.allMatches(code))
      '\n'.allMatches(code.substring(0, m.start)).length + 1,
  ];
}

Iterable<(String, String)> _sources() sync* {
  for (final entity in Directory('lib').listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final path = entity.path.replaceAll(r'\', '/');
    if (path.startsWith('lib/gen/') || path.contains('/frb_generated/')) {
      continue;
    }
    if (path.startsWith(_home)) continue;
    yield (path, entity.readAsStringSync());
  }
}

void main() {
  test('a raw part with a shared version only becomes rarer', () {
    final sources = _sources().toList();
    expect(sources.length, greaterThan(500), reason: 'the scan found lib/');
    final over = <String>[];
    for (final MapEntry(key: part, value: (ceiling, use))
        in _ceilings.entries) {
      final uses = {
        for (final (path, source) in sources)
          if (rawUses(source, part) case final lines when lines.isNotEmpty)
            path: lines,
      };
      final count = uses.values.fold(0, (sum, lines) => sum + lines.length);
      if (count <= ceiling) continue;
      over.add(
        '$part: $count places, at most $ceiling. Use $use.\n'
        '${uses.entries.map((e) => '    ${e.key}:${e.value.join(',')}').join('\n')}',
      );
    }
    expect(over, isEmpty, reason: over.join('\n'));
  });

  test(
    'the scan counts calls, not styles, types, comments or longer names',
    () {
      const source = '''
final a = TextButton(onPressed: null, child: b);
final b = const TextButton.icon(label: c);
final style = TextButton.styleFrom(minimumSize: d);
// TextButton( in a comment
final Type t = TextButton;
final x = MyTextButton(e), y = TextButtonTheme(f);
final z = m.TextButton(g); // https://a.test/TextButton(
''';
      expect(rawUses(source, 'TextButton'), [1, 2]);
      expect(rawUses('SegmentedButton<int>(segments: s)', 'SegmentedButton'), [
        1,
      ]);
      expect(rawUses('AppIconButton(icon: i)', 'IconButton'), isEmpty);
      expect(rawUses('a: AppBar(\n  title: AppBar(),\n)', 'AppBar'), [1, 2]);
    },
  );
}
