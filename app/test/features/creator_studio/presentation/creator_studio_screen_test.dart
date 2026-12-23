import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/creator_studio/presentation/creator_studio_screen.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as pb;

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import '../../../support/rigs/shells_harness.dart';
import '../../../support/rigs/theme_harness.dart';

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

// The join date is only formatted to a month name; nothing compares it with
// the real clock. Built from a variable and set mid-month so every zone reads
// October.
const _joinedYear = 2026;

identity.Profile _profile() => identity.Profile(
  userId: 'uid-1',
  handle: 'alice',
  displayName: 'Alice A',
  followersCount: Int64(12),
  followingCount: Int64(3),
  postsCount: Int64(40),
  createdAt: pb.Timestamp.fromDateTime(DateTime.utc(_joinedYear, 10, 15, 12)),
);

Future<_MockOnboardingBloc> _pump(
  WidgetTester tester, {
  identity.Profile? profile,
  Brightness brightness = Brightness.light,
  Size size = const Size(360, 800),
  double textScale = 1.0,
}) async {
  final bloc = _MockOnboardingBloc();
  whenListen(
    bloc,
    const Stream<OnboardingState>.empty(),
    initialState: OnboardingState(
      status: OnboardingStatus.ready,
      profile: profile,
    ),
  );
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) =>
            const Scaffold(body: CreatorStudioScreen()),
      ),
    ],
  );
  addTearDown(router.dispose);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    BlocProvider<OnboardingBloc>.value(
      value: bloc,
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(brightness: brightness),
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return bloc;
}

void main() {
  setUpAll(() => registerFallbackValue(const OnboardingUserSignedOut()));

  forEachThemeAndWidth('renders without overflow, profile present', (
    tester,
    env,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      profile: _profile(),
      brightness: env.brightness,
      size: env.size,
      textScale: env.textScale,
    );
    expect(tester.takeException(), isNull);
    expect(find.text(CreatorStudioScreen.title), findsOneWidget);
    // Every row stays reachable: scroll the last one into view.
    await tester.scrollUntilVisible(
      find.text(CreatorStudioScreen.footnote),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
    handle.dispose();
  }, textScales: kMatrixTextScalesLarge);

  forEachThemeAndWidth('renders without overflow, profile absent', (
    tester,
    env,
  ) async {
    await _pump(
      tester,
      brightness: env.brightness,
      size: env.size,
      textScale: env.textScale,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Followers'), findsNothing);
    expect(find.text(CreatorStudioScreen.intro), findsOneWidget);
  }, textScales: kMatrixTextScalesLarge);

  testWidgets('text scale 2.0 at 360 dp, explicit, no overflow', (
    tester,
  ) async {
    await _pump(
      tester,
      profile: _profile(),
      brightness: Brightness.dark,
      textScale: 2.0,
    );
    expect(tester.takeException(), isNull);
  });

  shellsTest('profile present: the account cards read the profile', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, profile: _profile(), size: const Size(600, 1600));
    for (final label in [
      'Followers, 12',
      'Following, 3',
      'Posts, 40',
      'Joined, October $_joinedYear',
    ]) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
    }
    handle.dispose();
  });

  shellsTest('profile without created_at: the Joined row is left out', (
    tester,
  ) async {
    final p = _profile()..clearCreatedAt();
    await _pump(tester, profile: p, size: const Size(600, 1600));
    expect(find.text('Followers'), findsOneWidget);
    expect(find.text('Joined'), findsNothing);
  });

  shellsTest('profile absent: no account cards, the rest renders, no zeros', (
    tester,
  ) async {
    await _pump(tester, size: const Size(600, 1600));
    expect(find.text('Followers'), findsNothing);
    expect(find.text('0'), findsNothing);
    expect(find.text(CreatorStudioScreen.intro), findsOneWidget);
    expect(find.text(CreatorStudioScreen.footnote), findsOneWidget);
  });

  shellsTest('no placeholders: nothing "coming soon", no status pills', (
    tester,
  ) async {
    await _pump(tester, profile: _profile(), size: const Size(600, 1600));
    expect(find.textContaining('oming soon'), findsNothing);
    expect(find.text('Earnings from posts'), findsNothing);
    expect(find.text('Creator subscriptions'), findsNothing);
    expect(find.text(CreatorStudioScreen.intro), findsOneWidget);
    expect(find.text('Counts are as of your last refresh.'), findsOneWidget);
  });

  shellsTest('semantics: nothing is a button but Back', (tester) async {
    await _pump(tester, profile: _profile(), size: const Size(600, 1600));
    final buttons = find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.button == true,
    );
    expect(buttons, findsOneWidget);
  });

  testWidgets('no refresh indicator, no button but Back, no RPC events', (
    tester,
  ) async {
    final bloc = await _pump(tester, profile: _profile());
    expect(find.byType(RefreshIndicator), findsNothing);
    expect(find.byType(ElevatedButton), findsNothing);
    expect(find.byType(AppPillButton), findsNothing);
    expect(find.byType(AppPillButton), findsNothing);
    expect(find.byType(InkWell), findsOneWidget); // the Back button only
    verifyNever(() => bloc.add(any()));
  });
}
