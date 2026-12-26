import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/features/media/domain/media_feature_flag.dart';
import 'package:dzeroth/features/media/domain/video_edit.dart';
import 'package:dzeroth/features/media/presentation/widgets/video_editor/video_settings_sheet.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/rigs/search_field_rig.dart';

void main() {
  Future<void> open(WidgetTester tester, Set<String> flags, int bits) async {
    final onboarding = MockSearchOnboardingBloc();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(enabledFeatures: flags),
    );
    await tester.pumpWidget(
      BlocProvider<OnboardingBloc>.value(
        value: onboarding,
        child: MaterialApp(
          home: Scaffold(
            body: VideoContentSettings(bits: bits, onToggle: (_) {}),
          ),
        ),
      ),
    );
  }

  testWidgets('"Made with AI" is offered while content_disclosure is on', (
    tester,
  ) async {
    await open(tester, const {kFeatureContentDisclosure}, 0);
    expect(find.text('Made with AI'), findsOneWidget);
  });

  testWidgets('it is not while it is off: the server refuses the upload', (
    tester,
  ) async {
    await open(tester, const {}, 0);
    expect(find.text('Made with AI'), findsNothing);
    expect(find.text('Nudity'), findsOneWidget);
  });

  testWidgets('a video that has it can always have it taken off', (
    tester,
  ) async {
    await open(tester, const {}, VideoLabel.ai.bit);
    expect(find.text('Made with AI'), findsOneWidget);
  });
}
