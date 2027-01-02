import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/translation/translation_languages.dart';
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
    builder: (_) => _TranslationSheet(
      translation.settings,
      noticeAccepted: translation.noticeAccepted,
    ),
  );
}

/// Whether what the person dictates into a message is translated, and into
/// which language. Apart from [showTranslationSheet]: who reads Hindi speaks it
/// too. False when it is closed without an answer.
Future<bool> showDictationTranslationSheet(
  BuildContext context,
  TranslationService translation,
) async {
  await translation.dictation.load();
  if (!context.mounted) return false;
  final answer = await showAppSheet<bool>(
    context: context,
    semanticLabel: TranslationCopy.dictate,
    builder: (_) => _DictationSheet(translation),
  );
  return answer ?? false;
}

class _DictationSheet extends StatefulWidget {
  const _DictationSheet(this.translation);

  final TranslationService translation;

  @override
  State<_DictationSheet> createState() => _DictationSheetState();
}

class _DictationSheetState extends State<_DictationSheet> {
  late TranslationSettings _now = widget.translation.dictation.value;

  void _close(SpeechMode mode) {
    unawaited(
      widget.translation.dictation.change(
        _now.copyWith(mode: mode, noticeAccepted: true),
      ),
    );
    Navigator.of(context).pop(true);
  }

  Future<void> _pick() async {
    final language = await showTranslationLanguageSheet(
      context,
      selected: _now.targetLanguage,
    );
    if (language != null && mounted) {
      setState(() => _now = _now.copyWith(targetLanguage: language));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final on = _now.isTranslationEnabled;
    return AppSheetForm(
      title: TranslationCopy.dictate,
      note: TranslationCopy.dictateHow,
      action: AppPillButton(
        label: on ? 'Done' : TranslationCopy.turnOn,
        size: AppButtonSize.large,
        onPressed: () => _close(SpeechMode.dual),
      ),
      secondary: on
          ? AppPillButton(
              label: TranslationCopy.turnOff,
              variant: AppButtonVariant.outline,
              size: AppButtonSize.large,
              onPressed: () => _close(SpeechMode.sttOnly),
            )
          : null,
      children: [
        const SizedBox(height: AppSpacing.sm),
        Text(
          TranslationCopy.told,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        TranslationTargetRow(
          target: _now.targetLanguage,
          onTap: () => unawaited(_pick()),
        ),
      ],
    );
  }
}

/// The language a translation is in, and the way to another one.
class TranslationTargetRow extends StatelessWidget {
  const TranslationTargetRow({
    super.key,
    required this.target,
    required this.onTap,
  });

  final TranslationLanguage target;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppListRow(
    title: TranslationCopy.target,
    subtitle: target.name,
    trailing: DzIcon(
      DzIcons.chevronRight,
      size: AppIconSize.md,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.smd),
    onTap: onTap,
  );
}

class _TranslationSheet extends StatefulWidget {
  const _TranslationSheet(this.settings, {required this.noticeAccepted});

  final TranslationPreferences settings;

  /// Here, or for dictation.
  final bool noticeAccepted;

  @override
  State<_TranslationSheet> createState() => _TranslationSheetState();
}

class _TranslationSheetState extends State<_TranslationSheet> {
  /// What is chosen here. Nobody opens this to leave it off.
  late TranslationSettings _now = widget.settings.value.copyWith(
    noticeAccepted: widget.noticeAccepted,
  );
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
        TranslationTargetRow(
          target: _now.targetLanguage,
          onTap: () => unawaited(_pick()),
        ),
      ],
    );
  }
}
