import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/speech/speech_service.dart';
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
