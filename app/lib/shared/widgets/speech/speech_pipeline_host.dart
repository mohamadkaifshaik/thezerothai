import 'package:flutter/widgets.dart';

import '../../../core/speech/speech_flow.dart';
import '../../../core/translation/speech_pipeline.dart';
import '../../../core/translation/translation_service.dart';
import 'speech_access.dart';

/// Holds the [SpeechPipeline] of [flow] while it shows, and gives it to
/// [builder] with what it shows now: both null while the flag
/// `local_translation` is off or where nothing can be translated. Then nothing
/// of a translation shows or runs, also for somebody who had turned it on.
class SpeechPipelineHost extends StatefulWidget {
  const SpeechPipelineHost({
    super.key,
    required this.flow,
    required this.cache,
    required this.builder,
  });

  final SpeechFlow flow;

  /// Where the translations of this text are kept. Asked for once.
  final TranslationCache Function() cache;
  final Widget Function(
    BuildContext context,
    SpeechPipeline? pipeline,
    SpeechView? view,
  )
  builder;

  @override
  State<SpeechPipelineHost> createState() => _SpeechPipelineHostState();
}

class _SpeechPipelineHostState extends State<SpeechPipelineHost> {
  SpeechFlow? _flow;
  TranslationService? _service;
  SpeechPipeline? _pipeline;

  void _use(TranslationService? service) {
    if (service == _service && widget.flow == _flow) return;
    _pipeline?.dispose();
    _service = service;
    _flow = widget.flow;
    _pipeline = service == null
        ? null
        : SpeechPipeline(widget.flow, service: service, cache: widget.cache());
  }

  @override
  void dispose() {
    _pipeline?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _use(watchTranslation(context));
    final pipeline = _pipeline;
    if (pipeline == null) return widget.builder(context, null, null);
    return ValueListenableBuilder(
      valueListenable: pipeline,
      builder: (context, view, _) => widget.builder(context, pipeline, view),
    );
  }
}
