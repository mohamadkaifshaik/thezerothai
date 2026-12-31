import 'dart:ui' show Locale;

import 'speech_languages.dart';

/// The languages the person hears and speaks, most used first. Kept on this
/// device like the theme (a setting of the device, not of the account): it only
/// orders and narrows what is offered here.
class SpokenLanguages {
  SpokenLanguages({
    required Future<String?> Function(String key) read,
    required Future<void> Function(String key, String value) write,
    required List<Locale> Function() device,
  }) : _read = read,
       _write = write,
       _device = device;

  final Future<String?> Function(String key) _read;
  final Future<void> Function(String key, String value) _write;
  final List<Locale> Function() _device;

  static const key = 'spoken_languages';

  /// Chosen since the app started, for a storage that fails.
  List<SpeechLanguage>? _chosen;

  /// The chosen ones; until then those of the device, or English. Never empty.
  Future<List<SpeechLanguage>> read() async {
    if (_chosen case final chosen?) return chosen;
    String? kept;
    try {
      kept = await _read(key);
    } on Object {
      // The device's own languages are a good answer too.
    }
    final chosen = _known(kept?.split(',') ?? const []);
    if (chosen.isNotEmpty) return chosen;
    final device = _known([for (final l in _device()) l.toLanguageTag()]);
    return device.isNotEmpty ? device : _known(const ['en']);
  }

  /// Keeps [languages]; an empty list goes back to the device's.
  Future<void> write(List<SpeechLanguage> languages) async {
    _chosen = languages.isEmpty ? null : List.unmodifiable(languages);
    try {
      await _write(key, [for (final l in languages) l.code].join(','));
    } on Object {
      // It holds until the app closes.
    }
  }

  static List<SpeechLanguage> _known(Iterable<String> tags) =>
      {for (final tag in tags) ?speechLanguageOf(tag)}.toList();
}
