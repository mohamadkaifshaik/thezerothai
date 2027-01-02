import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/feature_flags/speech_feature_flags.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/speech/speech_service.dart';
import '../../../../core/translation/translation_service.dart';
import '../../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../../shared/widgets/speech/speech_access.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../data_usage_messages.dart';
import '../speech_settings_sheet.dart';

/// Opens the speech settings. Shown where a speech feature is on and the device
/// can do it, and wherever something is still downloaded: a feature that was
/// turned off must not leave files nobody can delete.
class SpeechSettingsRow extends StatefulWidget {
  const SpeechSettingsRow({super.key, required this.onChanged});

  /// The sheet closed: the storage may have changed.
  final VoidCallback onChanged;

  @override
  State<SpeechSettingsRow> createState() => _SpeechSettingsRowState();
}

class _SpeechSettingsRowState extends State<SpeechSettingsRow> {
  late final SpeechService? _speech = context.read<SpeechService?>();
  late final TranslationService? _translation = context
      .read<TranslationService?>();
  bool _kept = false;

  @override
  void initState() {
    super.initState();
    unawaited(_look());
  }

  Future<void> _look() async {
    await _translation?.settings.load();
    final kept =
        ((await _speech?.stored())?.bytes ?? 0) > 0 ||
        ((await _translation?.stored()) ?? const []).isNotEmpty;
    if (mounted && kept != _kept) setState(() => _kept = kept);
  }

  Future<void> _open(
    SpeechService speech, {
    required bool translates,
    required bool dictates,
  }) async {
    await showSpeechSettingsSheet(
      context,
      speech,
      translation: _translation,
      translates: translates,
      dictates: dictates,
    );
    if (!mounted) return;
    unawaited(_look());
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final speech = _speech;
    if (speech == null) return const SizedBox.shrink();
    final on = context.select(
      (OnboardingBloc? b) =>
          b?.state.enabledFeatures.any(kSpeechFeatures.contains) ?? false,
    );
    if (on) unawaited(speech.check());
    final translates = on && watchTranslation(context) != null;
    final dictates = watchDictation(context);
    return ValueListenableBuilder(
      valueListenable: speech.available,
      builder: (context, available, _) => _kept || (on && (available ?? false))
          ? SettingsGroup(
              rows: [
                SettingsRow(
                  icon: DzIcons.text,
                  title: kSpeechSettingsTitle,
                  subtitle: kSpeechSettingsSubtitle,
                  onTap: () => unawaited(
                    _open(speech, translates: translates, dictates: dictates),
                  ),
                ),
              ],
            )
          : const SizedBox.shrink(),
    );
  }
}
