import '../speech/named_language.dart';

/// A language that text can be translated from and into on this device.
class TranslationLanguage implements NamedLanguage {
  const TranslationLanguage(this.code, this.name, this.ownName);

  /// What ML Kit calls it.
  @override
  final String code;

  @override
  final String name;

  @override
  final String ownName;

  /// Written from right to left.
  bool get rightToLeft => const {'ar', 'fa', 'he', 'ur'}.contains(code);

  @override
  bool operator ==(Object other) =>
      other is TranslationLanguage && other.code == code;

  @override
  int get hashCode => code.hashCode;

  @override
  String toString() => 'TranslationLanguage($code)';
}

/// The 59 languages of ML Kit, by name. Eight that can be written down here are
/// not among them: Malayalam, Punjabi, Odia, Assamese, Cantonese, Lao,
/// Azerbaijani and Amharic.
const kTranslationLanguages = [
  TranslationLanguage('af', 'Afrikaans', 'Afrikaans'),
  TranslationLanguage('sq', 'Albanian', 'Shqip'),
  TranslationLanguage('ar', 'Arabic', 'العربية'),
  TranslationLanguage('be', 'Belarusian', 'Беларуская'),
  TranslationLanguage('bn', 'Bengali', 'বাংলা'),
  TranslationLanguage('bg', 'Bulgarian', 'Български'),
  TranslationLanguage('ca', 'Catalan', 'Català'),
  TranslationLanguage('zh', 'Chinese', '中文'),
  TranslationLanguage('hr', 'Croatian', 'Hrvatski'),
  TranslationLanguage('cs', 'Czech', 'Čeština'),
  TranslationLanguage('da', 'Danish', 'Dansk'),
  TranslationLanguage('nl', 'Dutch', 'Nederlands'),
  TranslationLanguage('en', 'English', 'English'),
  TranslationLanguage('eo', 'Esperanto', 'Esperanto'),
  TranslationLanguage('et', 'Estonian', 'Eesti'),
  TranslationLanguage('tl', 'Filipino', 'Filipino'),
  TranslationLanguage('fi', 'Finnish', 'Suomi'),
  TranslationLanguage('fr', 'French', 'Français'),
  TranslationLanguage('gl', 'Galician', 'Galego'),
  TranslationLanguage('ka', 'Georgian', 'ქართული'),
  TranslationLanguage('de', 'German', 'Deutsch'),
  TranslationLanguage('el', 'Greek', 'Ελληνικά'),
  TranslationLanguage('gu', 'Gujarati', 'ગુજરાતી'),
  TranslationLanguage('ht', 'Haitian Creole', 'Kreyòl ayisyen'),
  TranslationLanguage('he', 'Hebrew', 'עברית'),
  TranslationLanguage('hi', 'Hindi', 'हिन्दी'),
  TranslationLanguage('hu', 'Hungarian', 'Magyar'),
  TranslationLanguage('is', 'Icelandic', 'Íslenska'),
  TranslationLanguage('id', 'Indonesian', 'Bahasa Indonesia'),
  TranslationLanguage('ga', 'Irish', 'Gaeilge'),
  TranslationLanguage('it', 'Italian', 'Italiano'),
  TranslationLanguage('ja', 'Japanese', '日本語'),
  TranslationLanguage('kn', 'Kannada', 'ಕನ್ನಡ'),
  TranslationLanguage('ko', 'Korean', '한국어'),
  TranslationLanguage('lv', 'Latvian', 'Latviešu'),
  TranslationLanguage('lt', 'Lithuanian', 'Lietuvių'),
  TranslationLanguage('mk', 'Macedonian', 'Македонски'),
  TranslationLanguage('ms', 'Malay', 'Bahasa Melayu'),
  TranslationLanguage('mt', 'Maltese', 'Malti'),
  TranslationLanguage('mr', 'Marathi', 'मराठी'),
  TranslationLanguage('no', 'Norwegian', 'Norsk'),
  TranslationLanguage('fa', 'Persian', 'فارسی'),
  TranslationLanguage('pl', 'Polish', 'Polski'),
  TranslationLanguage('pt', 'Portuguese', 'Português'),
  TranslationLanguage('ro', 'Romanian', 'Română'),
  TranslationLanguage('ru', 'Russian', 'Русский'),
  TranslationLanguage('sk', 'Slovak', 'Slovenčina'),
  TranslationLanguage('sl', 'Slovenian', 'Slovenščina'),
  TranslationLanguage('es', 'Spanish', 'Español'),
  TranslationLanguage('sw', 'Swahili', 'Kiswahili'),
  TranslationLanguage('sv', 'Swedish', 'Svenska'),
  TranslationLanguage('ta', 'Tamil', 'தமிழ்'),
  TranslationLanguage('te', 'Telugu', 'తెలుగు'),
  TranslationLanguage('th', 'Thai', 'ไทย'),
  TranslationLanguage('tr', 'Turkish', 'Türkçe'),
  TranslationLanguage('uk', 'Ukrainian', 'Українська'),
  TranslationLanguage('ur', 'Urdu', 'اردو'),
  TranslationLanguage('vi', 'Vietnamese', 'Tiếng Việt'),
  TranslationLanguage('cy', 'Welsh', 'Cymraeg'),
];

/// The language ML Kit has for a [tag] of the detector, of a `SpeechLanguage` or
/// of the device (`hi`, `zh-Hant`, `no-Bokmål`, `fil-PH`), or null. Cantonese is
/// not taken for Chinese: it is written with other words.
TranslationLanguage? translationLanguageOf(String tag) {
  final base = tag.replaceAll('_', '-').toLowerCase().split('-').first;
  final code = switch (base) {
    'fil' => 'tl',
    'nb' || 'nn' => 'no',
    // The old codes, which Java still gives.
    'iw' => 'he',
    'in' => 'id',
    _ => base,
  };
  for (final language in kTranslationLanguages) {
    if (language.code == code) return language;
  }
  return null;
}
