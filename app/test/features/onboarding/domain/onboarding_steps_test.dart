import 'package:dzeroth/features/onboarding/domain/onboarding_steps.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('onboardingStepPosition', () {
    test('before the flags are known, every step counts', () {
      expect(
        onboardingStepPosition(OnboardingStep.profile),
        (position: 1, total: 4),
      );
      expect(
        onboardingStepPosition(OnboardingStep.area),
        (position: 3, total: 4),
      );
      expect(
        onboardingStepPosition(OnboardingStep.communities),
        (position: 4, total: 4),
      );
    });

    test('with media, location and communities on, there are four steps', () {
      const flags = {'media', 'location', 'communities'};
      expect(
        onboardingStepPosition(OnboardingStep.photo, enabledFeatures: flags),
        (position: 2, total: 4),
      );
      expect(
        onboardingStepPosition(OnboardingStep.area, enabledFeatures: flags),
        (position: 3, total: 4),
      );
      expect(
        onboardingStepPosition(
          OnboardingStep.communities,
          enabledFeatures: flags,
        ),
        (position: 4, total: 4),
      );
    });

    test('with media and location on, there are three steps', () {
      const flags = {'media', 'location'};
      expect(
        onboardingStepPosition(OnboardingStep.photo, enabledFeatures: flags),
        (position: 2, total: 3),
      );
      expect(
        onboardingStepPosition(OnboardingStep.area, enabledFeatures: flags),
        (position: 3, total: 3),
      );
    });

    test('with media off, the area step is the second of two', () {
      expect(
        onboardingStepPosition(
          OnboardingStep.area,
          enabledFeatures: const {'location'},
        ),
        (position: 2, total: 2),
      );
    });

    test('with location off, the photo step is the last', () {
      expect(
        onboardingStepPosition(
          OnboardingStep.photo,
          enabledFeatures: const {'media'},
        ),
        (position: 2, total: 2),
      );
    });
  });
}
