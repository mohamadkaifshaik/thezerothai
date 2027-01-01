import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../domain/story_rater_age.dart';

/// Whether the viewer's account is old enough for its ratings to count (the
/// server checks the rest). Reactive: only from build.
bool watchCanRateStories(BuildContext context, {DateTime? now}) {
  try {
    return context.select((OnboardingBloc bloc) {
      final profile = bloc.state.profile;
      return profile != null &&
          profile.hasCreatedAt() &&
          (now ?? DateTime.now()).difference(profile.createdAt.toDateTime()) >
              kStoryRaterMinAge;
    });
  } on ProviderNotFoundException {
    return false;
  }
}
