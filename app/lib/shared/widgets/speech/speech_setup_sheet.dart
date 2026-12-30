import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../core/speech/speech_flow.dart' show SpeechFailure;
import '../../../core/speech/speech_languages.dart';
import '../../../core/speech/speech_pack_store.dart';
import '../../../core/speech/speech_packs.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/theme/app_theme.dart';
import '../primitives/buttons/app_pill_button.dart';
import '../primitives/display/app_chip.dart';
import '../primitives/overlays/app_sheet.dart';
import '../primitives/overlays/app_sheet_form.dart';
import 'speech_copy.dart';
import 'speech_language_sheet.dart';

/// Before the first use on a device: what this is, that it stays on the device,
/// one language, and one download with its size on the button. [language] is
/// chosen at first; without it the person's first.
///
/// Answers the language, or null. With [install] the sheet stays open for the
/// download and answers once it is here; else the caller downloads it.
Future<SpeechLanguage?> showSpeechSetupSheet(
  BuildContext context,
  SpeechService speech, {
  SpeechLanguage? language,
  bool install = false,
  bool onMobileData = false,
}) async {
  final spoken = {?language, ...await speech.spoken.read()}.toList();
  if (!context.mounted) return null;
  return showAppSheet<SpeechLanguage>(
    context: context,
    semanticLabel: SpeechCopy.setupTitle,
    builder: (_) => _SpeechSetup(
      speech: speech,
      spoken: spoken,
      install: install,
      onMobileData: onMobileData,
    ),
  );
}

class _SpeechSetup extends StatefulWidget {
  const _SpeechSetup({
    required this.speech,
    required this.spoken,
    required this.install,
    required this.onMobileData,
  });

  final SpeechService speech;
  final List<SpeechLanguage> spoken;
  final bool install;
  final bool onMobileData;

  @override
  State<_SpeechSetup> createState() => _SpeechSetupState();
}

class _SpeechSetupState extends State<_SpeechSetup> {
  /// How many languages are shown before "More".
  static const _shown = 6;

  late SpeechLanguage _language = widget.spoken.first;
  late final _offered = {
    ...widget.spoken,
    ...kSpeechLanguages,
  }.take(_shown).toList();

  /// What [_language] takes, once it was looked up.
  int? _bytes;

  /// How far the download is; null while there is none.
  double? _done;
  StreamSubscription<double>? _download;
  List<SpeechPack> _packs = const [];
  SpeechFailure? _problem;

  @override
  void initState() {
    super.initState();
    unawaited(_measure());
  }

  @override
  void dispose() {
    // Closed in the middle: the person does not want it.
    if (_download case final download?) {
      unawaited(download.cancel());
      widget.speech.stop(_packs);
    }
    super.dispose();
  }

  Future<void> _go() async {
    final language = _language;
    if (!widget.install) return Navigator.of(context).pop(language);
    setState(() {
      _done = 0;
      _problem = null;
    });
    _packs = await widget.speech.missing(language);
    if (!mounted) return;
    _download = widget.speech
        .install(_packs)
        .listen(
          (done) => setState(() => _done = done),
          onError: (Object e) => setState(() {
            _download = null;
            _done = null;
            _problem = switch (e) {
              SpeechPackException(problem: SpeechPackProblem.noSpace) =>
                SpeechFailure.noSpace,
              _ => SpeechFailure.offline,
            };
          }),
          onDone: () => unawaited(_installed(language)),
          cancelOnError: true,
        );
  }

  Future<void> _installed(SpeechLanguage language) async {
    _download = null;
    final spoken = await widget.speech.spoken.read();
    await widget.speech.spoken.write({language, ...spoken}.toList());
    if (mounted) Navigator.of(context).pop(language);
  }

  Future<void> _measure() async {
    final language = _language;
    final missing = await widget.speech.missing(language);
    if (!mounted || language != _language) return;
    setState(() => _bytes = SpeechService.bytesOf(missing));
  }

  void _choose(SpeechLanguage language) {
    setState(() {
      _language = language;
      if (!_offered.contains(language)) _offered.add(language);
    });
    unawaited(_measure());
  }

  Future<void> _more() async {
    final language = await showSpeechLanguageSheet(
      context,
      first: widget.spoken,
      selected: _language,
    );
    if (language != null && mounted) _choose(language);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppSheetForm(
      title: SpeechCopy.setupTitle,
      note: SpeechCopy.setupNote,
      action: AppPillButton(
        label: switch ((_done, _bytes)) {
          (final done?, _) => SpeechCopy.downloading(_language, done),
          (_, null) => SpeechCopy.download,
          (_, final bytes?) => SpeechCopy.downloadSize(bytes),
        },
        icon: DzIcons.download,
        size: AppButtonSize.large,
        onPressed: _done == null ? () => unawaited(_go()) : null,
      ),
      children: [
        const SizedBox(height: AppSpacing.md),
        Text(SpeechCopy.setupLanguage, style: theme.textTheme.titleSmall),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final language in _offered)
              AppFilterPill(
                label: language.name,
                selected: language == _language,
                onPressed: _done == null ? () => _choose(language) : null,
              ),
            AppFilterPill(
              label: SpeechCopy.more,
              selected: false,
              opens: true,
              onPressed: _done == null ? () => unawaited(_more()) : null,
            ),
          ],
        ),
        if (widget.onMobileData) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            SpeechCopy.onMobileData,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (_problem case final problem?) ...[
          const SizedBox(height: AppSpacing.sm),
          Semantics(
            liveRegion: true,
            child: Text(
              SpeechCopy.failed(problem),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }
}
