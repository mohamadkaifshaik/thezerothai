import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/feature_flags/speech_feature_flags.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/translation/translation_service.dart';
import '../../../features/onboarding/presentation/bloc/onboarding_bloc.dart';

/// Speech to text for the caller here, while the feature [flag] is on
/// (watched), or null. Whether this device can do it is asked for at once and
/// told by [SpeechService.available].
SpeechService? watchSpeech(BuildContext context, String flag) {
  final on = context.select(
    (OnboardingBloc? b) => b?.state.enabledFeatures.contains(flag) ?? false,
  );
  final speech = on ? context.read<SpeechService?>() : null;
  unawaited(speech?.check());
  return speech;
}

/// The translation of speech for the caller here, while its feature is on
/// (watched) and where this device can do it, or null.
TranslationService? watchTranslation(BuildContext context) {
  final on = context.select(
    (OnboardingBloc? b) =>
        b?.state.enabledFeatures.contains(kFeatureLocalTranslation) ?? false,
  );
  final translation = on ? context.read<TranslationService?>() : null;
  return translation != null && translation.supported ? translation : null;
}

/// Whether a `DictationButton` may show here (watched). For a row that keeps a
/// gap between its children: there it must be absent, not empty.
bool watchDictation(BuildContext context) =>
    watchSpeech(context, kFeatureLocalDictation)?.engine.canFollow ?? false;
