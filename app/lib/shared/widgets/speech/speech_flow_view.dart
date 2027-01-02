import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/speech/speech_flow.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../features/settings/presentation/bloc/data_usage_cubit.dart';
import '../primitives/buttons/app_ink_well.dart';
import '../primitives/feedback/app_spinner.dart';
import 'speech_copy.dart';
import 'speech_language_sheet.dart';
import 'speech_setup_sheet.dart';

/// Whether a download now may cost the person money (watched).
bool watchOnMobileData(BuildContext context) => context.select(
  (DataUsageCubit? usage) => usage?.state.onMobileData ?? false,
);

/// [watchOnMobileData] once.
bool readOnMobileData(BuildContext context) =>
    context.read<DataUsageCubit?>()?.state.onMobileData ?? false;

/// Starts [flow]: at once, or on a device that never did this after the sheet
/// that says what it is and asks for one download.
Future<void> startSpeech(
  BuildContext context,
  SpeechService speech,
  SpeechFlow flow, {
  bool onMobileData = false,
}) async {
  if (await speech.ready()) return flow.start();
  if (!context.mounted) return;
  final language = await showSpeechSetupSheet(
    context,
    speech,
    onMobileData: onMobileData,
  );
  if (language != null) await flow.setUp(language);
}

/// Where a [SpeechFlow] is, in words, with what can be done about it. It takes
/// the colour of what it stands on ([color]), since it lives in a message bubble
/// as well as on a black stage, and as little room as it can: nothing for a
/// recording that is gone.
class SpeechFlowView extends StatelessWidget {
  const SpeechFlowView({
    super.key,
    required this.flow,
    required this.speech,
    required this.color,
    required this.done,
    this.onMobileData = false,
    this.showIdle = true,
    this.soFar,
  });

  final SpeechFlow flow;
  final SpeechService speech;
  final Color color;

  /// The words, once they are there.
  final Widget Function(BuildContext context, SpeechDone done) done;
  final bool onMobileData;

  /// Shows "Transcribe" while nothing was asked for. False where the caller has
  /// a button of its own.
  final bool showIdle;

  /// What was written down so far, over the progress.
  final WidgetBuilder? soFar;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: flow,
    builder: (context, state, _) => switch (state) {
      SpeechIdle() =>
        showIdle
            ? _actions([
                (
                  SpeechCopy.transcribe,
                  () => unawaited(
                    startSpeech(
                      context,
                      speech,
                      flow,
                      onMobileData: onMobileData,
                    ),
                  ),
                ),
              ])
            : const SizedBox.shrink(),
      SpeechWorking(:final done) => switch (soFar) {
        null => _progress(context, SpeechCopy.working(done), done),
        final soFar => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            soFar(context),
            _progress(context, SpeechCopy.working(done), done),
          ],
        ),
      },
      SpeechDownloading(:final language, :final done) => _progress(
        context,
        SpeechCopy.downloading(language, done),
        done,
      ),
      SpeechAsks(:final suggestions) => _said(context, SpeechCopy.asks, [
        for (final language in suggestions)
          (language.name, () => unawaited(flow.start(language))),
        (SpeechCopy.more, () => unawaited(_another(context))),
      ]),
      SpeechNeedsPack(:final language, :final bytes) => _said(
        context,
        SpeechCopy.needs(language, bytes),
        [
          (SpeechCopy.download, () => unawaited(flow.download())),
          (SpeechCopy.another, () => unawaited(_another(context))),
        ],
        note: onMobileData ? SpeechCopy.onMobileData : null,
      ),
      SpeechCannot(:final name) => _said(context, SpeechCopy.cannot(name), [
        (SpeechCopy.another, () => unawaited(_another(context))),
      ]),
      SpeechNothing() => _said(context, SpeechCopy.nothing, const []),
      SpeechFailed(:final problem) => _said(
        context,
        SpeechCopy.failed(problem),
        [(SpeechCopy.retry, () => unawaited(flow.retry()))],
      ),
      SpeechDone() => done(context, state),
      SpeechGone() => const SizedBox.shrink(),
    },
  );

  Future<void> _another(BuildContext context) async {
    final spoken = await speech.spoken.read();
    if (!context.mounted) return;
    final language = await showSpeechLanguageSheet(context, first: spoken);
    if (language != null) await flow.start(language);
  }

  TextStyle? _style(BuildContext context) =>
      Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: color.withValues(alpha: 0.85));

  /// Announced when it changes, but not at every percent.
  Widget _progress(BuildContext context, String text, double done) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.sm,
        children: [
          AppSpinner(
            size: AppIconSize.sm,
            color: color,
            value: done > 0 ? done : null,
          ),
          Flexible(child: Text(text, style: _style(context))),
        ],
      ),
      _actions([(SpeechCopy.cancel, flow.cancel)]),
    ],
  );

  Widget _said(
    BuildContext context,
    String text,
    List<(String, VoidCallback)> actions, {
    String? note,
  }) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(liveRegion: true, child: Text(text, style: _style(context))),
      if (note != null) Text(note, style: _style(context)),
      if (actions.isNotEmpty) _actions(actions),
    ],
  );

  Widget _actions(List<(String, VoidCallback)> actions) => Wrap(
    spacing: AppSpacing.md,
    children: [
      for (final (label, onTap) in actions)
        SpeechAction(label: label, color: color, onTap: onTap),
    ],
  );
}

/// A word to tap in the colour of its surroundings, underlined so that it is
/// told from the text by more than its weight, in a full tap target.
class SpeechAction extends StatelessWidget {
  const SpeechAction({
    super.key,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: AppInkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.tag),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppSpacing.minTapTarget,
          minWidth: AppSpacing.minTapTarget,
        ),
        child: Align(
          widthFactor: 1,
          heightFactor: 1,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: AppTypeTokens.weightUi,
              decoration: TextDecoration.underline,
              decorationColor: color,
            ),
          ),
        ),
      ),
    ),
  );
}
