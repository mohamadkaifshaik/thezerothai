import '../../communities/domain/communities_feature_flag.dart';
import '../../location/domain/location_feature_flag.dart';
import '../../media/domain/media_feature_flag.dart';

/// The sign-up steps, in the order they show.
enum OnboardingStep {
  /// Create profile (handle and name). Every account has it.
  profile,

  /// "Add a profile photo", when `media` is on.
  photo,

  /// "Plans happen nearby" (the area), when `location` is on.
  area,

  /// "Make Home yours" (pick communities & people), when `communities` is on.
  communities,
}

/// Where [step] sits in the sign-up an account with [enabledFeatures] gets:
/// its 1-based position and how many steps there are in all, for the
/// "2 of 3" progress row.
///
/// The create-profile form runs before any flag set is known (`GetMe` has
/// nothing to answer without a profile), so it counts every step there can be
/// (`enabledFeatures == null`). Once the flags are known a step that is off
/// is not counted, so the last step always reads "N of N".
({int position, int total}) onboardingStepPosition(
  OnboardingStep step, {
  Set<String>? enabledFeatures,
}) {
  final shown = [
    for (final s in OnboardingStep.values)
      if (enabledFeatures == null || _shows(s, enabledFeatures)) s,
  ];
  final position = shown.where((s) => s.index <= step.index).length;
  return (position: position, total: shown.length);
}

bool _shows(OnboardingStep step, Set<String> enabledFeatures) =>
    switch (step) {
      OnboardingStep.profile => true,
      OnboardingStep.photo => enabledFeatures.contains(kFeatureMedia),
      OnboardingStep.area => enabledFeatures.contains(kFeatureLocation),
      OnboardingStep.communities => enabledFeatures.contains(
        kFeatureCommunities,
      ),
    };
