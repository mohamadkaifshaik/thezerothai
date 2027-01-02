import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/translation/translation_engine.dart';
import '../../../core/translation/translation_languages.dart';
import '../../../core/translation/translation_service.dart';
import '../primitives/buttons/app_pill_button.dart';
import '../primitives/overlays/app_sheet.dart';
import '../primitives/overlays/app_sheet_form.dart';
import 'speech_copy.dart';
import 'translation_copy.dart';

/// Before somebody speaks for a translation whose [models] are not here: what
/// has to be downloaded, and its size.
///
/// True once they are here and the person wants to speak: a microphone does not
/// go on by itself minutes after a tap. False to speak without a translation
/// this time; null when it is closed. A download goes on then.
Future<bool?> showTranslationModelSheet(
  BuildContext context,
  TranslationService translation,
  List<TranslationLanguage> models, {
  bool onMobileData = false,
}) => showAppSheet<bool>(
  context: context,
  semanticLabel: TranslationCopy.translate,
  builder: (_) => _TranslationModels(translation, models, onMobileData),
);

class _TranslationModels extends StatelessWidget {
  const _TranslationModels(this.translation, this.models, this.onMobileData);

  final TranslationService translation;
  final List<TranslationLanguage> models;
  final bool onMobileData;

  Future<void> _download() async {
    try {
      await translation.download(models);
    } on TranslationException {
      // The state of the model says it.
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: translation.models,
    builder: (context, states, _) {
      final theme = Theme.of(context);
      final now = [for (final model in models) states[model.code]];
      final ready = now.every((state) => state == TranslationModel.ready);
      final loading = now.contains(TranslationModel.downloading);
      final failed = !loading && now.contains(TranslationModel.failed);
      void close(bool answer) => Navigator.of(context).pop(answer);
      return AppSheetForm(
        title: TranslationCopy.translate,
        note: ready
            ? TranslationCopy.ready
            : loading
            ? TranslationCopy.downloading(models)
            : TranslationCopy.needs(models),
        action: AppPillButton(
          label: ready
              ? TranslationCopy.speak
              : failed
              ? SpeechCopy.retry
              : SpeechCopy.download,
          size: AppButtonSize.large,
          busy: loading,
          busySemanticsLabel: TranslationCopy.downloading(models),
          onPressed: ready
              ? () => close(true)
              : loading
              ? null
              : () => unawaited(_download()),
        ),
        secondary: ready
            ? null
            : AppPillButton(
                label: TranslationCopy.without,
                variant: AppButtonVariant.outline,
                size: AppButtonSize.large,
                onPressed: () => close(false),
              ),
        children: [
          if (!ready && !loading && onMobileData)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                SpeechCopy.onMobileData,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (failed)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  TranslationCopy.failed(TranslationProblem.download),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.md),
        ],
      );
    },
  );
}
