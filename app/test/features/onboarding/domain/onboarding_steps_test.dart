import 'package:dzeroth/features/onboarding/domain/onboarding_steps.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (flags, positions) in [
    // Before the flags are known, every step counts.
    (null, [(1, 3), (2, 3), (3, 3)]),
    ({'media', 'location', 'communities'}, [(1, 3), (2, 3), (3, 3)]),
    ({'location'}, [(1, 2), (2, 2), null]),
    ({'communities'}, [(1, 2), null, (2, 2)]),
  ]) {
    test('the steps with $flags', () {
      for (final (i, expected) in positions.indexed) {
        if (expected == null) continue;
        final (:position, :total) = onboardingStepPosition(
          OnboardingStep.values[i],
          enabledFeatures: flags,
        );
        expect((position, total), expected);
      }
    });
  }
}
