// Guard for Google's rule that every translation shows with its badge
// (https://docs.cloud.google.com/translate/attribution), and for the promise
// that only one file of the app knows ML Kit.
//
// A translation reaches the screen only through the widgets of
// translated_segments.dart, which draw the badge; so no other file may read it.
// One more does, and shows nothing: translated_dictation.dart writes it into the
// message field, under the pill that has the badge. That text is sent as the
// person's own, without the badge, which was decided for private messages only;
// so no other field may ask for it.
// Lexical: a text that was copied to another name first is not followed.
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

const _widgets = 'lib/shared/widgets/speech/translated_segments.dart';
const _dictation = 'lib/core/translation/translated_dictation.dart';
const _pill = 'lib/shared/widgets/speech/dictation_pill.dart';
const _button = 'lib/shared/widgets/speech/dictation_button.dart';
const _readers = {_widgets, _dictation, 'lib/core/speech/speech_segment.dart'};
const _engine = 'lib/core/translation/translation_engine_io.dart';

Map<String, String> _lib() => {
  for (final file in Directory('lib').listSync(recursive: true))
    if (file is File && file.path.endsWith('.dart'))
      file.path.replaceAll(r'\', '/'): file.readAsStringSync(),
};

Set<String> _with(Map<String, String> files, String text) => {
  for (final MapEntry(:key, :value) in files.entries)
    if (value.contains(text)) key,
};

void main() {
  final lib = _lib();

  test('only the widgets with the badge read a translation', () {
    expect(_with(lib, 'translatedText'), _readers);
    expect(
      _with({'x.dart': 'Text(segment.translatedText!)'}, 'translatedText'),
      {'x.dart'},
    );
  });

  test('each of them draws the badge', () {
    final widgets = lib[_widgets]!.split(RegExp(r'^class ', multiLine: true));
    final draw = [
      for (final widget in widgets.skip(1))
        if (widget.contains('.translatedText') && widget.contains('build('))
          widget,
    ];
    final translations = [
      for (final widget in draw)
        if (widget.contains('_Translation(')) widget,
    ];
    expect(translations, hasLength(2));
    for (final widget in translations) {
      expect(widget, contains('GoogleTranslateBadge('));
    }
  });

  test('what is dictated into another language has the pill with the '
      'badge', () {
    expect(lib[_dictation], isNot(contains('package:material_ui')));
    expect(_with(lib, 'TranslatedDictation('), {_dictation, _button});
    expect(lib[_button], contains('DictationPill('));
    expect(lib[_pill], contains('GoogleTranslateBadge('));
  });

  test('only the field of a message is for it', () {
    expect(_with(lib, 'translates: true'), {
      'lib/features/messages/presentation/widgets/message_input_bar.dart',
    });
  });

  test("it is Google's picture, unchanged", () {
    String hash(String path) =>
        '${sha256.convert(File('assets/google_translate/$path').readAsBytesSync())}'
            .substring(0, 16);
    expect(
      {
        for (final path in [
          for (final folder in ['', '2.0x/', '3.0x/'])
            for (final name in ['color', 'white']) '$folder$name.png',
        ])
          path: hash(path),
      },
      const {
        'color.png': 'db1357358c54ba87',
        'white.png': '157d03385134eb73',
        '2.0x/color.png': 'e6ea592aa05bb4af',
        '2.0x/white.png': '82c2b7ad57de43de',
        '3.0x/color.png': '3fe78162f05370a1',
        '3.0x/white.png': 'fda96ae591b62cb0',
      },
      reason: "Google's rules: do not change any of its marks in any way",
    );
  });

  test('one file knows ML Kit: the web build must not see it', () {
    expect(_with(lib, 'package:google_mlkit'), {_engine});
    expect(_with(lib, 'translation_engine_io.dart'), {
      'lib/core/translation/translation_engine.dart',
    });
  });
}
