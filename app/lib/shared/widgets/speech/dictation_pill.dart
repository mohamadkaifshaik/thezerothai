import 'package:material_ui/material_ui.dart';

import '../../../core/speech/speech_languages.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/translation/speech_pipeline.dart';
import '../../../core/translation/translated_dictation.dart';
import 'google_translate_badge.dart';
import 'speech_copy.dart';
import 'speech_flow_view.dart' show SpeechAction;
import 'translated_segments.dart' show TranslationStageView;
import 'translation_copy.dart';

/// The ground of what stands over the button while somebody speaks. Not a
/// snack bar: that would cover the button that sends what is said.
class DictationGround extends StatelessWidget {
  const DictationGround({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: context.appColors.strongPillFill,
    elevation: 4,
    borderRadius: BorderRadius.circular(AppRadius.field),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: child,
    ),
  );
}

/// What is said and not in the field yet, while one language is spoken and
/// another one written, with Google's badge: the field itself has no room for
/// it.
class DictationPill extends StatelessWidget {
  const DictationPill({
    super.key,
    required this.dictation,
    required this.language,
    required this.onChange,
    required this.onTranslation,
  });

  final TranslatedDictation dictation;

  /// The one that is spoken.
  final SpeechLanguage language;
  final VoidCallback onChange;
  final VoidCallback onTranslation;

  /// The last lines of what is said: nobody reads back further while speaking.
  static const _lines = 4;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: dictation,
    builder: (context, _) {
      final pipeline = dictation.pipeline;
      if (pipeline == null) return const SizedBox.shrink();
      return DictationGround(child: _content(context, pipeline));
    },
  );

  Widget _content(BuildContext context, SpeechPipeline pipeline) {
    final view = pipeline.value;
    final color = context.appColors.strongPillLabel;
    final texts = Theme.of(context).textTheme;
    final said = texts.bodyMedium?.copyWith(color: color);
    final waiting = [for (final s in dictation.waiting) s.sourceText].join(' ');
    // While somebody speaks a translation is a moment: only what stands in the
    // way is said then.
    final asks = switch (view.stage) {
      TranslationFailed() || TranslationNeedsModels() => true,
      _ => false,
    };
    final busy =
        view.stage is TranslationDownloading ||
        (dictation.listening == null && waiting.isNotEmpty);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.sm),
        if (waiting.isNotEmpty)
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight:
                  MediaQuery.textScalerOf(context).scale(said?.fontSize ?? 14) *
                  (said?.height ?? 1.4) *
                  _lines,
            ),
            child: SingleChildScrollView(
              reverse: true,
              child: Text(
                waiting,
                style: said,
                textDirection: language.rightToLeft
                    ? TextDirection.rtl
                    : TextDirection.ltr,
              ),
            ),
          ),
        if (asks || busy)
          TranslationStageView(pipeline: pipeline, view: view, color: color),
        if (asks && waiting.isNotEmpty)
          SpeechAction(
            label: TranslationCopy.asSaid,
            color: color,
            onTap: dictation.takeAsSaid,
          ),
        const SizedBox(height: AppSpacing.xs),
        GoogleTranslateBadge(textColor: color),
        Wrap(
          spacing: AppSpacing.md,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              liveRegion: true,
              label: TranslationCopy.speaking(language, view.target),
              excludeSemantics: true,
              child: Text(
                TranslationCopy.pair(language, view.target),
                style: texts.bodySmall?.copyWith(color: color),
              ),
            ),
            SpeechAction(
              label: SpeechCopy.change,
              color: color,
              onTap: onChange,
            ),
            SpeechAction(
              label: TranslationCopy.translation,
              color: color,
              onTap: onTranslation,
            ),
          ],
        ),
      ],
    );
  }
}
