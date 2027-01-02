import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../core/speech/speech_languages.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/translation/translation_engine.dart';
import '../../../core/translation/translation_languages.dart';
import '../../../core/translation/translation_service.dart';
import '../../../core/translation/translation_settings.dart';
import '../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../shared/widgets/primitives/buttons/app_text_action.dart';
import '../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../shared/widgets/primitives/layout/app_list_row.dart';
import '../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../shared/widgets/speech/speech_copy.dart';
import '../../../shared/widgets/speech/speech_language_sheet.dart';
import '../../../shared/widgets/speech/translation_copy.dart';
import '../../../shared/widgets/speech/translation_sheet.dart';
import 'data_usage_messages.dart';

/// Settings > Data usage > Speech to text: the languages the person hears, what
/// was downloaded for them and the way to delete it, and the licences. With
/// [translates] also how it is translated, and with [dictates] what a person
/// says; what was downloaded for that can be deleted without them, too.
Future<void> showSpeechSettingsSheet(
  BuildContext context,
  SpeechService speech, {
  TranslationService? translation,
  bool translates = false,
  bool dictates = false,
}) => showAppSheet<void>(
  context: context,
  semanticLabel: kSpeechSettingsTitle,
  builder: (_) => _SpeechSettings(
    speech,
    translation,
    translates: translates,
    dictates: dictates,
  ),
);

class _SpeechSettings extends StatefulWidget {
  const _SpeechSettings(
    this.speech,
    this.translation, {
    required this.translates,
    required this.dictates,
  });

  final SpeechService speech;
  final TranslationService? translation;
  final bool translates;
  final bool dictates;

  @override
  State<_SpeechSettings> createState() => _SpeechSettingsState();
}

class _SpeechSettingsState extends State<_SpeechSettings> {
  /// How many languages are shown before "More".
  static const _shown = 8;

  List<SpeechLanguage> _heard = const [];
  List<SpeechLanguage> _offered = const [];
  StoredSpeech? _stored;
  List<TranslationLanguage> _models = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final heard = await widget.speech.spoken.read();
    if (!mounted) return;
    setState(() {
      _heard = heard;
      _offered = {
        ...heard,
        ...kSpeechLanguages,
      }.take(heard.length > _shown ? heard.length : _shown).toList();
    });
    await _loadStored();
  }

  Future<void> _loadStored() async {
    final stored = await widget.speech.stored();
    final models = await widget.translation?.stored() ?? const [];
    if (!mounted) return;
    setState(() {
      _stored = stored;
      _models = models;
    });
  }

  void _toggle(SpeechLanguage language) {
    final heard = _heard.contains(language)
        ? [
            for (final l in _heard)
              if (l != language) l,
          ]
        : [..._heard, language];
    // The last one stays: there is always a language to listen for.
    if (heard.isEmpty) return;
    setState(() {
      _heard = heard;
      if (!_offered.contains(language)) _offered = [..._offered, language];
    });
    unawaited(widget.speech.spoken.write(heard));
  }

  Future<void> _more() async {
    final language = await showSpeechLanguageSheet(context);
    if (language != null && mounted && !_heard.contains(language)) {
      _toggle(language);
    }
  }

  Future<void> _delete(
    String languages,
    Future<void> Function() delete, {
    String note = kSpeechDeleteNote,
  }) async {
    final sure = await showAppAlertConfirm(
      context,
      title: speechDeleteTitle(languages),
      message: note,
      confirmLabel: kSpeechDelete,
      destructive: true,
    );
    if (!sure) return;
    await delete();
    await _loadStored();
  }

  /// [sheet] may have brought the first model, or the notice.
  Future<void> _translate(Future<void> sheet) async {
    await sheet;
    if (mounted) await _loadStored();
  }

  /// "Off", or "Both, into English".
  static String _how(TranslationSettings now) => now.isTranslationEnabled
      ? '${TranslationCopy.mode(now.mode)}, into ${now.targetLanguage.name}'
      : 'Off';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    Widget title(String text) => Semantics(
      header: true,
      child: Text(text, style: theme.textTheme.titleSmall),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              kSpeechSettingsTitle,
              style: theme.textTheme.titleLarge,
            ),
          ),
          Text(kSpeechSettingsNote, style: quiet),
          const SizedBox(height: AppSpacing.lg),
          title(kSpeechHeardTitle),
          Text(kSpeechHeardNote, style: quiet),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final language in _offered)
                AppFilterPill(
                  label: language.name,
                  selected: _heard.contains(language),
                  onPressed: () => _toggle(language),
                ),
              AppFilterPill(
                label: SpeechCopy.more,
                selected: false,
                opens: true,
                onPressed: () => unawaited(_more()),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (widget.translation case final translation? when widget.translates)
            ValueListenableBuilder(
              valueListenable: translation.settings,
              builder: (context, now, _) => AppListRow(
                title: TranslationCopy.translate,
                subtitle: _how(now),
                padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                onTap: () => unawaited(
                  _translate(showTranslationSheet(context, translation)),
                ),
              ),
            ),
          if (widget.translation case final translation?
              when widget.translates && widget.dictates)
            ValueListenableBuilder(
              valueListenable: translation.dictation,
              builder: (context, now, _) => AppListRow(
                title: TranslationCopy.dictate,
                subtitle: now.isTranslationEnabled
                    ? 'Into ${now.targetLanguage.name}'
                    : 'Off',
                padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                onTap: () => unawaited(
                  _translate(
                    showDictationTranslationSheet(context, translation),
                  ),
                ),
              ),
            ),
          title(kSpeechStoredTitle),
          if (_stored case final stored?)
            if (stored.packs.isEmpty)
              Text(kSpeechNothingStored, style: quiet)
            else
              for (final (:pack, :bytes, :languages) in stored.packs)
                _row(
                  context,
                  [for (final l in languages) l.name].join(', '),
                  SpeechCopy.size(bytes),
                  () => widget.speech.delete(pack),
                ),
          if (_models.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            title(TranslationCopy.models),
            for (final language in _models)
              _row(
                context,
                language.name,
                'About ${SpeechCopy.size(kTranslationModelBytes)}',
                () => widget.translation!.delete(language),
                note: kTranslationDeleteNote,
              ),
          ],
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppTextAction(
              label: kSpeechLicences,
              onPressed: () => showSpeechLicences(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String languages,
    String size,
    Future<void> Function() delete, {
    String note = kSpeechDeleteNote,
  }) {
    final theme = Theme.of(context);
    return Row(
      spacing: AppSpacing.sm,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(languages, style: theme.textTheme.bodyMedium),
              Text(
                size,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        AppIconButton(
          icon: DzIcons.trash,
          tooltip: speechDeleteLabel(languages),
          onPressed: () => unawaited(_delete(languages, delete, note: note)),
        ),
      ],
    );
  }
}

bool _registered = false;

/// Flutter's own page of licences, with that of the speech models and Google's
/// disclaimer for its translations among them.
void showSpeechLicences(BuildContext context) {
  if (!_registered) {
    _registered = true;
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks(const [
        'Speech recognition models',
      ], await rootBundle.loadString('assets/licences/speech_models.txt'));
      yield const LicenseEntryWithLineBreaks([
        'Google Translate',
      ], TranslationCopy.disclaimer);
    });
  }
  showLicensePage(context: context, applicationName: 'Dzeroth');
}
