import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/states/app_account_chip.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/helpers/dz_finders.dart';
import '../../../support/helpers/geometry.dart';
import '../../../support/helpers/verified_ticks.dart';

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockGraph extends Mock implements GraphRepository {}

/// The rail's account chip shows your own tick after your name.
void main() {
  late _MockOnboarding onboarding;
  late _MockGraph graph;

  setUp(() {
    onboarding = _MockOnboarding();
    graph = _MockGraph();
    when(() => graph.followRequestsUnavailable).thenReturn(false);
  });

  identity.Profile ticked({
    String name = 'Alice A',
    bool brand = false,
    bool subscriber = false,
  }) => identity.Profile(
    userId: 'u-alice',
    handle: 'alice',
    displayName: name,
    verified: brand,
    subscriptionVerified: subscriber,
  );

  Future<void> pump(
    WidgetTester tester,
    identity.Profile profile, {
    bool extended = true,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        profile: profile,
      ),
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepositoryProvider<GraphRepository>.value(
        value: graph,
        child: BlocProvider<OnboardingBloc>.value(
          value: onboarding,
          child: MaterialApp(
            theme: buildAppTheme(brightness: brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: AppAccountChip(extended: extended),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final (brand, subscriber, kind) in kTickCases) {
    testWidgets(tickCaseName(brand, subscriber, kind), (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, ticked(brand: brand, subscriber: subscriber));

      expect(shownTick(tester), kind);
      if (kind != null) {
        expectTickAfterName(
          tester,
          find.text('Alice A'),
          tester.getRect(find.byType(AppAccountChip)).right,
        );
        expect(find.bySemanticsLabel(kind.label), findsOneWidget);
      }
      semantics.dispose();
    });
  }

  testWidgets('without a display name the tick follows the @handle name', (
    tester,
  ) async {
    await pump(tester, identity.Profile(handle: 'bob', verified: true));

    expect(shownTick(tester), VerifiedKind.brand);
    expectTickAfterName(
      tester,
      find.text('@bob').first,
      tester.getRect(find.byType(AppAccountChip)).right,
    );
  });

  testWidgets('the avatar-only chip has no tick', (tester) async {
    await pump(tester, ticked(subscriber: true), extended: false);

    expect(shownTick(tester), isNull);
  });

  testWidgets('a tap on the tick opens its sheet, not the account menu', (
    tester,
  ) async {
    await pump(tester, ticked(brand: true));

    await tester.tap(find.byType(VerifiedBadge));
    await tester.pumpAndSettle();

    expect(find.byType(VerifiedSheet), findsOneWidget);
    expect(find.text('Settings'), findsNothing);
    expect(find.text('Sign out'), findsNothing);
  });

  for (final dark in [false, true]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('a long name ellipsizes and the tick stays '
          '(dark: $dark, text scale $scale)', (tester) async {
        const long = 'A very long display name that would fill the whole chip';
        await pump(
          tester,
          ticked(name: long, subscriber: true),
          textScale: scale,
          brightness: dark ? Brightness.dark : Brightness.light,
        );

        expectNoOverflow(tester);
        expectTickAfterName(
          tester,
          find.text(long),
          tester.getRect(find.byType(AppAccountChip)).right,
        );
        expect(
          tester.getRect(find.byType(VerifiedBadge)).right,
          lessThanOrEqualTo(tester.getRect(findDz(DzIcons.more)).left),
        );
      });
    }
  }
}
