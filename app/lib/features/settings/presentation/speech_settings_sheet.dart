import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../core/speech/speech_languages.dart';
import '../../../core/speech/speech_packs.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../shared/widgets/primitives/buttons/app_text_action.dart';
import '../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../shared/widgets/speech/speech_copy.dart';
import '../../../shared/widgets/speech/speech_language_sheet.dart';
import 'data_usage_messages.dart';

/// Settings > Data usage > Speech to text: the languages the person hears, what
/// was downloaded for them and the way to delete it, and the licences.
Future<void> showSpeechSettingsSheet(
  BuildContext context,
  SpeechService speech,
) => showAppSheet<void>(
  context: context,
  semanticLabel: kSpeechSettingsTitle,
  builder: (_) => _SpeechSettings(speech),
);

class _SpeechSettings extends StatefulWidget {
  const _SpeechSettings(this.speech);

  final SpeechService speech;

  @override
  State<_SpeechSettings> createState() => _SpeechSettingsState();
}

class _SpeechSettingsState extends State<_SpeechSettings> {
  /// How many languages are shown before "More".
  static const _shown = 8;

  List<SpeechLanguage> _heard = const [];
  List<SpeechLanguage> _offered = const [];
  StoredSpeech? _stored;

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
    if (mounted) setState(() => _stored = stored);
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

  Future<void> _delete(SpeechPack pack, String languages) async {
    final sure = await showAppAlertConfirm(
      context,
      title: speechDeleteTitle(languages),
      message: kSpeechDeleteNote,
      confirmLabel: kSpeechDelete,
      destructive: true,
    );
    if (!sure) return;
    await widget.speech.delete(pack);
    await _loadStored();
  }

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
          title(kSpeechStoredTitle),
          if (_stored case final stored?)
            if (stored.packs.isEmpty)
              Text(kSpeechNothingStored, style: quiet)
            else
              for (final (:pack, :bytes, :languages) in stored.packs)
                _row(
                  context,
                  pack,
                  bytes,
                  [for (final l in languages) l.name].join(', '),
                ),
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
    SpeechPack pack,
    int bytes,
    String languages,
  ) {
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
                SpeechCopy.size(bytes),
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
          onPressed: () => unawaited(_delete(pack, languages)),
        ),
      ],
    );
  }
}

bool _registered = false;

/// Flutter's own page of licences, with that of the speech models among them.
void showSpeechLicences(BuildContext context) {
  if (!_registered) {
    _registered = true;
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks(const [
        'Speech recognition models',
      ], await rootBundle.loadString('assets/licences/speech_models.txt'));
    });
  }
  showLicensePage(context: context, applicationName: 'Dzeroth');
}
