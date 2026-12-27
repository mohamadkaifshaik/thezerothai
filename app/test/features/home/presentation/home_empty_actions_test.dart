import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/features/home/presentation/home_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Onboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

void main() {
  for (final communities in [true, false]) {
    for (final search in [true, false]) {
      testWidgets('an empty Home offers people only when Explore is on '
          '(search=$search, communities=$communities)', (tester) async {
        final onboarding = _Onboarding();
        whenListen(
          onboarding,
          const Stream<OnboardingState>.empty(),
          initialState: OnboardingState(
            status: OnboardingStatus.ready,
            enabledFeatures: {
              'posts',
              if (search) 'search',
              if (communities) 'communities',
            },
          ),
        );
        await tester.pumpWidget(
          BlocProvider<OnboardingBloc>.value(
            value: onboarding,
            child: const MaterialApp(home: Scaffold(body: HomeEmptyActions())),
          ),
        );
        expect(
          find.text('Find people'),
          search ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('Explore communities'),
          communities ? findsOneWidget : findsNothing,
        );
        expect(find.text('Write a post'), findsOneWidget);
      });
    }
  }
}
