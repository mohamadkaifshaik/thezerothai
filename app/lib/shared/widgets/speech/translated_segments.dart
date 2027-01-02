import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/speech/speech_segment.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/translation/speech_pipeline.dart';
import '../../../core/translation/translation_settings.dart';
import '../primitives/feedback/app_spinner.dart';
import 'google_translate_badge.dart';
import 'speech_copy.dart';
import 'speech_flow_view.dart' show SpeechAction;
import 'translation_copy.dart';

// The only file that puts a translation on the screen, so that none shows
// without Google's badge (test/guards/translation_badge_guard_test.dart).

/// Whether the text of [segment] itself shows. Without a translation to wait
/// for it does in every mode: nobody is left with nothing to read.
bool _showsSource(SpeechView view, SpeechSegment segment) =>
    view.mode != SpeechMode.translationOnly ||
    (segment.translatedText == null && view.stage is! TranslationRunning);

/// What is read of [view], to copy it.
String shownSpeech(SpeechView view) => [
  for (final segment in view.segments) ...[
    if (_showsSource(view, segment)) segment.sourceText,
    ?segment.translatedText,
  ],
].join(view.mode == SpeechMode.dual ? '\n' : ' ');

/// The segments of [view], each with its translation under it, and the badge
/// after them as soon as there is a translation.
class TranslatedSegments extends StatelessWidget {
  const TranslatedSegments({
    super.key,
    required this.view,
    required this.color,
    required this.source,
    this.longest,
  });

  final SpeechView view;
  final Color color;

  /// Draws what was said in a segment.
  final Widget Function(SpeechSegment segment) source;

  /// Shows no more segments once they have so many characters.
  final int? longest;

  Iterable<SpeechSegment> get _shown sync* {
    var length = 0;
    for (final segment in view.segments) {
      if (longest case final longest? when length >= longest) return;
      length += segment.sourceText.length;
      yield segment;
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown.toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      // More between two sentences than between one and its translation.
      spacing: view.mode == SpeechMode.dual ? AppSpacing.sm : AppSpacing.xs,
      children: [
        for (final segment in shown)
          if (_showsSource(view, segment) || segment.translatedText != null)
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_showsSource(view, segment)) source(segment),
                if (segment.translatedText case final text?)
                  _Translation(text, view: view, color: color),
              ],
            ),
        if (shown.any((segment) => segment.translatedText != null))
          GoogleTranslateBadge(textColor: color),
      ],
    );
  }
}

/// What is said at one moment of a video: the line itself, its translation or
/// both, with the badge. Nothing when there is nothing to read.
class TranslatedLine extends StatelessWidget {
  const TranslatedLine({
    super.key,
    required this.view,
    required this.segment,
    required this.color,
    required this.source,
  });

  final SpeechView view;
  final SpeechSegment segment;
  final Color color;
  final Widget Function(SpeechSegment segment) source;

  /// Whether anything shows for [segment].
  static bool shows(SpeechView view, SpeechSegment segment) =>
      _showsSource(view, segment) || segment.translatedText != null;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: AppSpacing.xs,
    children: [
      if (_showsSource(view, segment)) source(segment),
      if (segment.translatedText case final text?) ...[
        _Translation(
          text,
          view: view,
          color: color,
          style: Theme.of(context).textTheme.titleMedium,
          align: TextAlign.center,
        ),
        GoogleTranslateBadge(textColor: color),
      ],
    ],
  );
}

class _Translation extends StatelessWidget {
  const _Translation(
    this.text, {
    required this.view,
    required this.color,
    this.style,
    this.align,
  });

  final String text;
  final SpeechView view;
  final Color color;
  final TextStyle? style;
  final TextAlign? align;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textDirection: view.target.rightToLeft
        ? TextDirection.rtl
        : TextDirection.ltr,
    textAlign: align,
    style: (style ?? Theme.of(context).textTheme.bodyMedium)?.copyWith(
      color: color,
      // Told from what was said by more than its place.
      fontWeight: view.mode == SpeechMode.dual ? AppTypeTokens.weightUi : null,
    ),
  );
}

/// Where a translation is, in words, with what can be done about it. Nothing
/// while there is nothing to say.
class TranslationStageView extends StatelessWidget {
  const TranslationStageView({
    super.key,
    required this.pipeline,
    required this.view,
    required this.color,
    this.onMobileData = false,
    this.more = const [],
  });

  final SpeechPipeline pipeline;
  final SpeechView view;
  final Color color;
  final bool onMobileData;

  /// What else can be done where something stands in the way.
  final List<(String, VoidCallback)> more;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: color.withValues(alpha: 0.85));
    Widget said(
      String text, [
      List<(String, VoidCallback)> actions = const [],
    ]) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(liveRegion: true, child: Text(text, style: style)),
        if (actions.isNotEmpty)
          Wrap(
            spacing: AppSpacing.md,
            children: [
              for (final (label, onTap) in [...actions, ...more])
                SpeechAction(label: label, color: color, onTap: onTap),
            ],
          ),
      ],
    );
    Widget waits(String text) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.sm,
      children: [
        AppSpinner(size: AppIconSize.sm, color: color),
        Flexible(
          child: Semantics(liveRegion: true, child: Text(text, style: style)),
        ),
      ],
    );
    return switch (view.stage) {
      TranslationOff() => const SizedBox.shrink(),
      TranslationRunning() =>
        view.segments.any((s) => s.isFinal && s.translatedText == null)
            ? waits(TranslationCopy.working)
            : const SizedBox.shrink(),
      TranslationUnsupported(:final language) => said(
        TranslationCopy.unsupported(language),
      ),
      TranslationNeedsModels(:final languages) => said(
        onMobileData
            ? '${TranslationCopy.needs(languages)} ${SpeechCopy.onMobileData}'
            : TranslationCopy.needs(languages),
        [(SpeechCopy.download, () => unawaited(pipeline.download()))],
      ),
      TranslationDownloading(:final languages) => waits(
        TranslationCopy.downloading(languages),
      ),
      TranslationFailed(:final problem) => said(
        TranslationCopy.failed(problem),
        [(SpeechCopy.retry, () => unawaited(pipeline.retry()))],
      ),
    };
  }
}
