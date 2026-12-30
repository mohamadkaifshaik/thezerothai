import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../core/speech/speech_languages.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/theme/app_theme.dart';
import '../primitives/buttons/app_pill_button.dart';
import '../primitives/display/app_chip.dart';
import '../primitives/overlays/app_sheet.dart';
import '../primitives/overlays/app_sheet_form.dart';
import 'speech_copy.dart';
import 'speech_language_sheet.dart';

/// Before the first use on a device: what this is, that it stays on the device,
/// one language, and one download with its size on the button. Answers the
/// language to download, or null; the caller downloads it.
Future<SpeechLanguage?> showSpeechSetupSheet(
  BuildContext context,
  SpeechService speech, {
  bool onMobileData = false,
}) async {
  final spoken = await speech.spoken.read();
  if (!context.mounted) return null;
  return showAppSheet<SpeechLanguage>(
    context: context,
    semanticLabel: SpeechCopy.setupTitle,
    builder: (_) => _SpeechSetup(
      speech: speech,
      spoken: spoken,
      onMobileData: onMobileData,
    ),
  );
}

class _SpeechSetup extends StatefulWidget {
  const _SpeechSetup({
    required this.speech,
    required this.spoken,
    required this.onMobileData,
  });

  final SpeechService speech;
  final List<SpeechLanguage> spoken;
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

  @override
  void initState() {
    super.initState();
    unawaited(_measure());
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
        label: switch (_bytes) {
          null => SpeechCopy.download,
          final bytes => SpeechCopy.downloadSize(bytes),
        },
        icon: DzIcons.download,
        size: AppButtonSize.large,
        onPressed: () => Navigator.of(context).pop(_language),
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
                onPressed: () => _choose(language),
              ),
            AppFilterPill(
              label: SpeechCopy.more,
              selected: false,
              opens: true,
              onPressed: () => unawaited(_more()),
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
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }
}
