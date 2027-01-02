import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';

import 'translation_languages.dart';

/// What is shown of speech: its text, the text with its translation, or only
/// the translation.
enum SpeechMode { sttOnly, dual, translationOnly }

/// How the person wants to read what is said.
@immutable
class TranslationSettings {
  /// It is never on without [noticeAccepted], whatever is asked for.
  const TranslationSettings({
    required this.targetLanguage,
    bool isTranslationEnabled = false,
    this.showSourceText = true,
    this.noticeAccepted = false,
  }) : isTranslationEnabled = isTranslationEnabled && noticeAccepted;

  final bool isTranslationEnabled;

  /// Only asked while [isTranslationEnabled]: without a translation there is
  /// nothing else to show.
  final bool showSourceText;
  final TranslationLanguage targetLanguage;

  /// The person read what Google is told about a translation, and turned it on.
  final bool noticeAccepted;

  SpeechMode get mode => switch ((isTranslationEnabled, showSourceText)) {
    (false, _) => SpeechMode.sttOnly,
    (true, true) => SpeechMode.dual,
    (true, false) => SpeechMode.translationOnly,
  };

  TranslationSettings copyWith({
    SpeechMode? mode,
    TranslationLanguage? targetLanguage,
    bool? noticeAccepted,
  }) => TranslationSettings(
    isTranslationEnabled: mode == null
        ? isTranslationEnabled
        : mode != SpeechMode.sttOnly,
    showSourceText: mode == null || mode == SpeechMode.sttOnly
        ? showSourceText
        : mode == SpeechMode.dual,
    targetLanguage: targetLanguage ?? this.targetLanguage,
    noticeAccepted: noticeAccepted ?? this.noticeAccepted,
  );

  @override
  bool operator ==(Object other) =>
      other is TranslationSettings &&
      other.isTranslationEnabled == isTranslationEnabled &&
      other.showSourceText == showSourceText &&
      other.targetLanguage == targetLanguage &&
      other.noticeAccepted == noticeAccepted;

  @override
  int get hashCode => Object.hash(
    isTranslationEnabled,
    showSourceText,
    targetLanguage,
    noticeAccepted,
  );
}

/// What the notice says. Raise it when Google is told more than it says: then
/// translation is off until the person read the new one.
const kTranslationNotice = 1;

/// The [TranslationSettings] of this device, kept like the theme and the
/// languages a person hears: no account's data.
class TranslationPreferences extends ValueNotifier<TranslationSettings> {
  TranslationPreferences({
    required Future<String?> Function(String key) read,
    required Future<void> Function(String key, String value) write,
    required List<Locale> Function() device,
  }) : _read = read,
       _write = write,
       super(TranslationSettings(targetLanguage: _first(device())));

  final Future<String?> Function(String key) _read;
  final Future<void> Function(String key, String value) _write;

  static const key = 'speech_translation';

  static TranslationLanguage _first(List<Locale> device) => [
    for (final locale in device) ?translationLanguageOf(locale.toLanguageTag()),
    translationLanguageOf('en')!,
  ].first;

  Future<void>? _loading;
  bool _chosen = false;

  /// Reads what was kept, once. Until then translation is off.
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final kept = await _read(key);
      if (kept == null || kept.isEmpty || _chosen) return;
      if (jsonDecode(kept) case {
        'on': final bool on,
        'source': final bool source,
        'target': final String target,
        'notice': final int notice,
      }) {
        value = TranslationSettings(
          isTranslationEnabled: on,
          showSourceText: source,
          targetLanguage: translationLanguageOf(target) ?? value.targetLanguage,
          noticeAccepted: notice >= kTranslationNotice,
        );
      }
    } on Object {
      // Off is a good answer too.
    }
  }

  /// Takes [settings] from now on, and keeps them.
  Future<void> change(TranslationSettings settings) async {
    _chosen = true;
    value = settings;
    try {
      await _write(
        key,
        jsonEncode({
          'on': settings.isTranslationEnabled,
          'source': settings.showSourceText,
          'target': settings.targetLanguage.code,
          'notice': settings.noticeAccepted ? kTranslationNotice : 0,
        }),
      );
    } on Object {
      // They hold until the app closes.
    }
  }
}
