import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/profile/presentation/profile_screen.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_header.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fakes/mock_graph.dart';

class MockIdentityRepository extends Mock implements IdentityRepository {}

class MockGraphRepository extends MockGraph {}

class MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

/// Profile audit (Phase 4): offline, a profile seen before opens from the
/// saved copy with a banner whose Retry loads it again.
void main() {
  late MockIdentityRepository identityRepository;
  late MockGraphRepository graphRepository;
  late MockOnboardingBloc onboardingBloc;

  final saved = identity.Profile(
    userId: 'target-uid',
    handle: 'kaif',
    displayName: 'Kaif',
  );

  setUp(() {
    identityRepository = MockIdentityRepository();
    graphRepository = MockGraphRepository();
    onboardingBloc = MockOnboardingBloc();
    when(() => graphRepository.cached(any())).thenReturn(null);
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(),
    );
  });

  Widget wrap() => MultiRepositoryProvider(
    providers: [
      RepositoryProvider<IdentityRepository>.value(value: identityRepository),
      RepositoryProvider<GraphRepository>.value(value: graphRepository),
    ],
    child: BlocProvider<OnboardingBloc>.value(
      value: onboardingBloc,
      child: const MaterialApp(home: ProfileScreen(handle: 'kaif')),
    ),
  );

  testWidgets('offline: saved profile with a banner; Retry reloads and '
      'clears it', (tester) async {
    var online = false;
    when(() => identityRepository.getProfile(handle: 'kaif'))
        .thenAnswer((_) async {
          if (!online) throw const NetworkException('offline');
          return saved;
        });
    when(() => identityRepository.cachedProfile(handle: 'kaif'))
        .thenAnswer((_) async => saved);

    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(ProfileHeader),
        matching: find.text('Kaif'),
      ),
      findsOneWidget,
    );
    final banner = find.byKey(const ValueKey('profile-notice'));
    expect(banner, findsOneWidget);
    expect(find.text("You're offline. Showing saved profile."), findsOneWidget);

    online = true;
    await tester.tap(find.descendant(of: banner, matching: find.text('Retry')));
    await tester.pumpAndSettle();

    expect(banner, findsNothing);
    verify(() => identityRepository.getProfile(handle: 'kaif')).called(2);
  });

  testWidgets('offline with nothing saved is the error page, no banner', (
    tester,
  ) async {
    when(() => identityRepository.getProfile(handle: 'kaif'))
        .thenThrow(const NetworkException('offline'));
    when(() => identityRepository.cachedProfile(handle: 'kaif'))
        .thenAnswer((_) async => null);

    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('profile-notice')), findsNothing);
    expect(find.byType(ProfileHeader), findsNothing);
  });
}
