import 'named_language.dart';

/// A language that can be written down on this device.
class SpeechLanguage implements NamedLanguage {
  const SpeechLanguage({
    required this.code,
    required this.name,
    required this.ownName,
    required this.packId,
    String? modelCode,
    String? detectorCode,
  }) : modelCode = modelCode ?? code,
       detectorCode = detectorCode ?? code;

  /// Ours, and what is stored: BCP 47.
  @override
  final String code;

  @override
  final String name;

  @override
  final String ownName;

  /// The `SpeechPack` that knows it.
  final String packId;

  /// What the pack calls it.
  final String modelCode;

  /// What the language detector calls it. Two languages can share one: spoken
  /// Chinese does not say how it is written.
  final String detectorCode;

  /// Written from right to left.
  bool get rightToLeft => const {'ur', 'ar', 'fa'}.contains(code);

  @override
  bool operator ==(Object other) =>
      other is SpeechLanguage && other.code == code;

  @override
  int get hashCode => code.hashCode;

  @override
  String toString() => 'SpeechLanguage($code)';
}

/// Every language on offer: those of India first, by speakers, then the rest of
/// the world.
///
/// One is here when a pack exists, its accuracy is published, and it is widely
/// spoken or the language of a country. `docs/design/ON_DEVICE_SPEECH.md` says
/// how to add one, and which large languages have no pack.
const kSpeechLanguages = [
  SpeechLanguage(
    code: 'hi',
    name: 'Hindi',
    ownName: 'हिन्दी',
    packId: 'hi-mr-ur',
  ),
  SpeechLanguage(code: 'bn', name: 'Bengali', ownName: 'বাংলা', packId: 'bn'),
  SpeechLanguage(
    code: 'mr',
    name: 'Marathi',
    ownName: 'मराठी',
    packId: 'hi-mr-ur',
  ),
  SpeechLanguage(
    code: 'te',
    name: 'Telugu',
    ownName: 'తెలుగు',
    packId: 'ta-te-kn-ml',
  ),
  SpeechLanguage(
    code: 'ta',
    name: 'Tamil',
    ownName: 'தமிழ்',
    packId: 'ta-te-kn-ml',
  ),
  SpeechLanguage(
    code: 'gu',
    name: 'Gujarati',
    ownName: 'ગુજરાતી',
    packId: 'gu-pa-or-as',
  ),
  SpeechLanguage(code: 'ur', name: 'Urdu', ownName: 'اردو', packId: 'hi-mr-ur'),
  SpeechLanguage(
    code: 'kn',
    name: 'Kannada',
    ownName: 'ಕನ್ನಡ',
    packId: 'ta-te-kn-ml',
  ),
  SpeechLanguage(
    code: 'or',
    name: 'Odia',
    ownName: 'ଓଡ଼ିଆ',
    packId: 'gu-pa-or-as',
  ),
  SpeechLanguage(
    code: 'ml',
    name: 'Malayalam',
    ownName: 'മലയാളം',
    packId: 'ta-te-kn-ml',
  ),
  SpeechLanguage(
    code: 'pa',
    name: 'Punjabi',
    ownName: 'ਪੰਜਾਬੀ',
    packId: 'gu-pa-or-as',
  ),
  SpeechLanguage(
    code: 'as',
    name: 'Assamese',
    ownName: 'অসমীয়া',
    packId: 'gu-pa-or-as',
  ),
  SpeechLanguage(
    code: 'en',
    name: 'English',
    ownName: 'English',
    packId: 'en-ru-uk',
  ),
  SpeechLanguage(
    code: 'ru',
    name: 'Russian',
    ownName: 'Русский',
    packId: 'en-ru-uk',
  ),
  SpeechLanguage(
    code: 'uk',
    name: 'Ukrainian',
    ownName: 'Українська',
    packId: 'en-ru-uk',
  ),
  SpeechLanguage(
    code: 'es',
    name: 'Spanish',
    ownName: 'Español',
    packId: 'es-it-pt',
  ),
  SpeechLanguage(
    code: 'it',
    name: 'Italian',
    ownName: 'Italiano',
    packId: 'es-it-pt',
  ),
  SpeechLanguage(
    code: 'pt',
    name: 'Portuguese',
    ownName: 'Português',
    packId: 'es-it-pt',
  ),
  SpeechLanguage(
    code: 'fr',
    name: 'French',
    ownName: 'Français',
    packId: 'fr-de',
  ),
  SpeechLanguage(
    code: 'de',
    name: 'German',
    ownName: 'Deutsch',
    packId: 'fr-de',
  ),
  SpeechLanguage(code: 'ar', name: 'Arabic', ownName: 'العربية', packId: 'ar'),
  SpeechLanguage(
    code: 'zh-Hans',
    name: 'Chinese (Simplified)',
    ownName: '简体中文',
    packId: 'zh',
    detectorCode: 'zh',
  ),
  SpeechLanguage(
    code: 'zh-Hant',
    name: 'Chinese (Traditional)',
    ownName: '繁體中文',
    packId: 'zh',
    detectorCode: 'zh',
  ),
  SpeechLanguage(code: 'yue', name: 'Cantonese', ownName: '粵語', packId: 'yue'),
  SpeechLanguage(code: 'ja', name: 'Japanese', ownName: '日本語', packId: 'ja'),
  SpeechLanguage(code: 'ko', name: 'Korean', ownName: '한국어', packId: 'ko'),
  SpeechLanguage(
    code: 'id',
    name: 'Indonesian',
    ownName: 'Bahasa Indonesia',
    packId: 'id-ms',
  ),
  SpeechLanguage(
    code: 'ms',
    name: 'Malay',
    ownName: 'Bahasa Melayu',
    packId: 'id-ms',
  ),
  SpeechLanguage(
    code: 'vi',
    name: 'Vietnamese',
    ownName: 'Tiếng Việt',
    packId: 'vi',
  ),
  SpeechLanguage(code: 'th', name: 'Thai', ownName: 'ไทย', packId: 'th-lo'),
  SpeechLanguage(code: 'lo', name: 'Lao', ownName: 'ລາວ', packId: 'th-lo'),
  SpeechLanguage(
    code: 'tr',
    name: 'Turkish',
    ownName: 'Türkçe',
    packId: 'tr-az',
  ),
  SpeechLanguage(
    code: 'az',
    name: 'Azerbaijani',
    ownName: 'Azərbaycanca',
    packId: 'tr-az',
  ),
  SpeechLanguage(code: 'fa', name: 'Persian', ownName: 'فارسی', packId: 'fa'),
  SpeechLanguage(code: 'am', name: 'Amharic', ownName: 'አማርኛ', packId: 'am'),
  SpeechLanguage(
    code: 'pl',
    name: 'Polish',
    ownName: 'Polski',
    packId: 'pl-cs-sk',
  ),
  SpeechLanguage(
    code: 'cs',
    name: 'Czech',
    ownName: 'Čeština',
    packId: 'pl-cs-sk',
  ),
  SpeechLanguage(
    code: 'sk',
    name: 'Slovak',
    ownName: 'Slovenčina',
    packId: 'pl-cs-sk',
  ),
  SpeechLanguage(
    code: 'nl',
    name: 'Dutch',
    ownName: 'Nederlands',
    packId: 'nl-sv-no-da-is-af',
  ),
  SpeechLanguage(
    code: 'sv',
    name: 'Swedish',
    ownName: 'Svenska',
    packId: 'nl-sv-no-da-is-af',
  ),
  SpeechLanguage(
    code: 'no',
    name: 'Norwegian',
    ownName: 'Norsk',
    packId: 'nl-sv-no-da-is-af',
    modelCode: 'no-Bokmål',
  ),
  SpeechLanguage(
    code: 'da',
    name: 'Danish',
    ownName: 'Dansk',
    packId: 'nl-sv-no-da-is-af',
  ),
  SpeechLanguage(
    code: 'is',
    name: 'Icelandic',
    ownName: 'Íslenska',
    packId: 'nl-sv-no-da-is-af',
  ),
  SpeechLanguage(
    code: 'af',
    name: 'Afrikaans',
    ownName: 'Afrikaans',
    packId: 'nl-sv-no-da-is-af',
  ),
];

/// Languages the detector knows and no pack on offer writes, by its code. A
/// person is told the name instead of getting nonsense in another language.
const kUnsupportedSpeech = {
  'ba': 'Bashkir',
  'be': 'Belarusian',
  'bg': 'Bulgarian',
  'bs': 'Bosnian',
  'ca': 'Catalan',
  'ku-Sorani': 'Kurdish',
  'el': 'Greek',
  'et': 'Estonian',
  'fi': 'Finnish',
  'he': 'Hebrew',
  'hr': 'Croatian',
  'hu': 'Hungarian',
  'hy': 'Armenian',
  'ka': 'Georgian',
  'kk': 'Kazakh',
  'km': 'Khmer',
  'ku-Kurmanji': 'Kurdish',
  'ky': 'Kyrgyz',
  'lt': 'Lithuanian',
  'lv': 'Latvian',
  'mk': 'Macedonian',
  'mn': 'Mongolian',
  'my': 'Burmese',
  'ne': 'Nepali',
  'ro': 'Romanian',
  'si': 'Sinhala',
  'sl': 'Slovenian',
  'sq': 'Albanian',
  'sr': 'Serbian',
  'sw': 'Swahili',
  'tg': 'Tajik',
  'tk': 'Turkmen',
  'tl': 'Filipino',
  'tt': 'Tatar',
  'uz': 'Uzbek',
};

/// The language of a tag such as `en-IN`, `pt_BR` or `zh-Hant-HK`, or null when
/// it cannot be written.
SpeechLanguage? speechLanguageOf(String tag) {
  final parts = tag.replaceAll('_', '-').toLowerCase().split('-');
  final code = switch (parts.first) {
    'zh' =>
      parts.skip(1).any(const {'hant', 'tw', 'hk', 'mo'}.contains)
          ? 'zh-Hant'
          : 'zh-Hans',
    'nb' || 'nn' => 'no',
    final base => base,
  };
  for (final language in kSpeechLanguages) {
    if (language.code == code) return language;
  }
  return null;
}
