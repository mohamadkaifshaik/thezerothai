import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/translation/translation_service.dart';
import '../../../core/translation/translation_settings.dart';
import '../primitives/buttons/app_pill_button.dart';
import '../primitives/inputs/app_segmented_choice.dart';
import '../primitives/layout/app_list_row.dart';
import '../primitives/overlays/app_sheet.dart';
import '../primitives/overlays/app_sheet_form.dart';
import 'speech_language_sheet.dart';
import 'translation_copy.dart';

/// How the person wants to read what is said, and in which language.
///
/// The first time it says what Google is told, and nothing is on before "Turn
/// on". After that a choice holds at once.
Future<void> showTranslationSheet(
  BuildContext context,
  TranslationService translation,
) async {
  await translation.settings.load();
  if (!context.mounted) return;
  await showAppSheet<void>(
    context: context,
    semanticLabel: TranslationCopy.title,
    builder: (_) => _TranslationSheet(translation.settings),
  );
}

class _TranslationSheet extends StatefulWidget {
  const _TranslationSheet(this.settings);

  final TranslationPreferences settings;

  @override
  State<_TranslationSheet> createState() => _TranslationSheetState();
}

class _TranslationSheetState extends State<_TranslationSheet> {
  /// What is chosen here. Nobody opens this to leave it off.
  late TranslationSettings _now = widget.settings.value;
  late SpeechMode _mode = _now.noticeAccepted ? _now.mode : SpeechMode.dual;

  void _take(TranslationSettings settings) {
    setState(() => _now = settings);
    // Before "Turn on" it is only a choice on this sheet.
    if (settings.noticeAccepted) unawaited(widget.settings.change(settings));
  }

  void _show(SpeechMode mode) {
    setState(() => _mode = mode);
    if (_now.noticeAccepted) _take(_now.copyWith(mode: mode));
  }

  Future<void> _pick() async {
    final language = await showTranslationLanguageSheet(
      context,
      selected: _now.targetLanguage,
    );
    if (language != null && mounted) {
      _take(_now.copyWith(targetLanguage: language));
    }
  }

  void _turnOn() {
    _take(_now.copyWith(mode: _mode, noticeAccepted: true));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final first = !_now.noticeAccepted;
    return AppSheetForm(
      title: TranslationCopy.title,
      note: TranslationCopy.how,
      action: AppPillButton(
        label: first ? TranslationCopy.turnOn : 'Done',
        size: AppButtonSize.large,
        onPressed: first ? _turnOn : () => Navigator.of(context).pop(),
      ),
      cancel: first,
      children: [
        const SizedBox(height: AppSpacing.sm),
        Text(TranslationCopy.told, style: quiet),
        const SizedBox(height: AppSpacing.md),
        AppSegmentedChoice<SpeechMode>(
          label: TranslationCopy.show,
          choices: [
            // Nobody turns it on to get no translation.
            for (final mode in SpeechMode.values)
              if (!first || mode != SpeechMode.sttOnly)
                (mode, TranslationCopy.mode(mode)),
          ],
          selected: _mode,
          onChanged: _show,
        ),
        AppListRow(
          title: TranslationCopy.target,
          subtitle: _now.targetLanguage.name,
          trailing: DzIcon(
            DzIcons.chevronRight,
            size: AppIconSize.md,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.smd),
          onTap: () => unawaited(_pick()),
        ),
      ],
    );
  }
}
