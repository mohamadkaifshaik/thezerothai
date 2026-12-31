import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../../core/speech/speech_flow.dart';
import '../../../../../core/speech/speech_languages.dart';
import '../../../../../core/speech/speech_service.dart';
import '../../../../../shared/widgets/speech/speech_copy.dart';
import '../../../../../shared/widgets/speech/speech_flow_view.dart';
import '../../../../../shared/widgets/speech/speech_language_sheet.dart';
import '../../../domain/speech_captions.dart';
import '../../../domain/video_edit.dart';
import '../photo_editor/editor_chrome.dart';

/// Makes captions on this device for [range] of the video at [path] and gives
/// them to [onCaptions]. [panel] draws the tool with it. Nothing of the video is
/// sent, also when it fails. Closing the tool stops the work.
class SpeechCaptions extends StatefulWidget {
  const SpeechCaptions({
    super.key,
    required this.speech,
    required this.path,
    required this.range,
    required this.onBusy,
    required this.onCaptions,
    required this.panel,
  });

  final SpeechService speech;
  final String path;
  final VideoEdit range;

  /// It begins or ends to work.
  final ValueChanged<bool> onBusy;
  final ValueChanged<List<VideoCaption>> onCaptions;
  final Widget Function({
    required String language,
    required VoidCallback onPickLanguage,
    required VoidCallback onGenerate,
    required Widget progress,
  })
  panel;

  @override
  State<SpeechCaptions> createState() => _SpeechCaptionsState();
}

class _SpeechCaptionsState extends State<SpeechCaptions> {
  late final SpeechFlow _flow = SpeechFlow(
    widget.speech,
    sound: (cancelled) => widget.speech.audio.ofSource(
      widget.path,
      start: widget.range.start,
      length: widget.range.end - widget.range.start,
      cancelled: cancelled,
    ),
    memory: const NoSpeechMemory(),
  )..addListener(_moved);

  List<SpeechLanguage> _spoken = const [];
  SpeechLanguage? _language;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(
      widget.speech.spoken.read().then((spoken) {
        if (mounted) {
          setState(() {
            _spoken = spoken;
            _language ??= spoken.first;
          });
        }
      }),
    );
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  void _moved() {
    if (_flow.busy != _busy) widget.onBusy(_busy = _flow.busy);
    if (_flow.value case SpeechDone(:final words)) {
      widget.onCaptions(
        captionsOf(words, offset: widget.range.start, end: widget.range.end),
      );
    }
  }

  Future<void> _pick() async {
    final language = await showSpeechLanguageSheet(
      context,
      first: _spoken,
      selected: _language,
    );
    if (language != null && mounted) setState(() => _language = language);
  }

  @override
  Widget build(BuildContext context) => widget.panel(
    language: _language?.name ?? '',
    onPickLanguage: () => unawaited(_pick()),
    onGenerate: () => unawaited(_flow.start(_language)),
    progress: SpeechFlowView(
      flow: _flow,
      speech: widget.speech,
      color: EditorColors.onButton,
      onMobileData: watchOnMobileData(context),
      showIdle: false,
      done: (_, _) => const SizedBox.shrink(),
    ),
  );
}

/// The tool until it is known whether this device can make captions: a file can
/// be imported, and when it could not be found out, it is asked again.
class SpeechCaptionsCheck extends StatefulWidget {
  const SpeechCaptionsCheck({
    super.key,
    required this.speech,
    required this.panel,
  });

  final SpeechService speech;
  final Widget Function(Widget? progress) panel;

  @override
  State<SpeechCaptionsCheck> createState() => _SpeechCaptionsCheckState();
}

class _SpeechCaptionsCheckState extends State<SpeechCaptionsCheck> {
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  /// Once it knows, the tool takes the place of this.
  Future<void> _check() async {
    await widget.speech.check();
    if (mounted && widget.speech.available.value == null) {
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => widget.panel(
    !_failed
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  SpeechCopy.unclear,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: EditorColors.onButton),
                ),
              ),
              SpeechAction(
                label: SpeechCopy.retry,
                color: EditorColors.onButton,
                onTap: () {
                  setState(() => _failed = false);
                  unawaited(_check());
                },
              ),
            ],
          ),
  );
}
