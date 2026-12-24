import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/shared/widgets/user/person_row.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/follow_requests_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/widgets/user/protected_badge.dart';
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:flutter/rendering.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/helpers/geometry.dart';
import '../../../support/fixtures/suggestions_fixtures.dart' show suggestedUser;
import '../../../support/rigs/theme_harness.dart';
import '../../../support/helpers/verified_ticks.dart';

Finder answer(String label) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      (widget.properties.label?.startsWith('$label follow request from ') ??
          false),
);

class _MockGraph extends Mock implements GraphRepository {}

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

/// The Follow requests screen.
void main() {
  late _MockGraph graphRepo;
  late _MockOnboarding onboarding;

  setUpAll(
    () => registerFallbackValue(const OnboardingFollowRequestAnswered()),
  );

  setUp(() {
    graphRepo = _MockGraph();
    when(() => graphRepo.commonGround(any(), hosting: any(named: 'hosting')))
        .thenAnswer((_) async => const []);
    onboarding = _MockOnboarding();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(status: OnboardingStatus.ready),
    );
  });

  graph.UserListItem request(int i, {bool isPrivate = false, String? name}) {
    final item = suggestedUser(i);
    item.user.isPrivate = isPrivate;
    if (name != null) item.user.displayName = name;
    return item;
  }

  void stubList(List<GraphPage> pages) {
    var next = 0;
    when(
      () => graphRepo.listFollowRequests(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) async => pages[next < pages.length ? next++ : next - 1]);
  }

  void stubRespond({
    graph.FollowState state = graph.FollowState.FOLLOW_STATE_NONE,
    Object? error,
    Completer<void>? gate,
  }) {
    when(
      () => graphRepo.respondToFollowRequest(
        requesterUserId: any(named: 'requesterUserId'),
        accept: any(named: 'accept'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((invocation) async {
      await gate?.future;
      if (error != null) throw error;
      return graph.Relationship(
        userId: invocation.namedArguments[#requesterUserId] as String,
        followState: state,
      );
    });
  }

  Future<void> open(WidgetTester tester, {MatrixEnv? env}) async {
    await pumpThemed(
      tester,
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<GraphRepository>.value(value: graphRepo),
        ],
        child: BlocProvider<OnboardingBloc>.value(
          value: onboarding,
          child: const FollowRequestsScreen(),
        ),
      ),
      brightness: env?.brightness ?? Brightness.light,
      size: env?.size ?? const Size(360, 800),
      textScale: env?.textScale ?? 1.0,
      useScaffold: false,
    );
  }

  GraphPage page(List<graph.UserListItem> items, [String token = '']) =>
      GraphPage(items: items, nextPageToken: token);

  forEachThemeAndWidth('rows fit, keep 48dp targets and a long name', (
    tester,
    env,
  ) async {
    stubList([
      page([
        request(
          1,
          isPrivate: true,
          name:
              'A very long display name that would fill the whole row and more',
        ),
        request(2),
      ]),
    ]);
    final semantics = tester.ensureSemantics();
    await open(tester, env: env);

    expectNoOverflow(tester);
    expect(find.text('Follow requests'), findsOneWidget);
    expect(answer('Accept'), findsNWidgets(2));
    expect(answer('Decline'), findsNWidgets(2));
    expect(find.byType(ProtectedBadge), findsWidgets);
    for (final finder in [answer('Accept'), answer('Decline')]) {
      for (var i = 0; i < 2; i++) {
        expectMinTarget(tester, finder.at(i));
        expectInsideHorizontally(tester, finder.at(i), env.size.width);
      }
    }
    expect(
      find.bySemanticsLabel('Accept follow request from @user1'),
      findsOneWidget,
    );
    semantics.dispose();
  }, textScales: kMatrixTextScalesLarge);

  testWidgets('shows the empty state', (tester) async {
    stubList([page(const [])]);
    await open(tester);
    expect(find.text('No follow requests'), findsOneWidget);
  });

  testWidgets('shows an error with Retry that reloads page 1', (tester) async {
    var calls = 0;
    when(
      () => graphRepo.listFollowRequests(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) async {
      if (calls++ == 0) throw const NetworkException('offline');
      return page([request(1)]);
    });
    await open(tester);
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('@user1'), findsOneWidget);
  });

  testWidgets('FEATURE_DISABLED shows a calm unavailable state, no retry', (
    tester,
  ) async {
    when(
      () => graphRepo.listFollowRequests(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenThrow(const FeatureDisabledException('off'));
    await open(tester);
    expect(
      find.text("Follow requests aren't available right now"),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsNothing);
    expectNoOverflow(tester);
  });

  testWidgets('pages 25 requests as 20 then 5 without duplicates', (
    tester,
  ) async {
    stubList([
      page([for (var i = 1; i <= 20; i++) request(i)], 'next=='),
      page([for (var i = 21; i <= 25; i++) request(i)]),
    ]);
    await open(tester);
    expect(find.text('@user1'), findsOneWidget);

    await tester.dragUntilVisible(
      find.text('@user20'),
      find.byType(ListView),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('@user25'),
      find.byType(ListView),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();

    verify(() => graphRepo.listFollowRequests(pageSize: 20, pageToken: ''))
        .called(1);
    verify(
      () => graphRepo.listFollowRequests(pageSize: 20, pageToken: 'next=='),
    ).called(1);
    expect(find.text('@user25'), findsOneWidget);
    expect(find.text('@user24'), findsOneWidget); // each row once
  });

  const wide = MatrixEnv(
    brightness: Brightness.light,
    size: Size(600, 800),
    textScale: 1,
  );

  testWidgets('Accept waits in place, then the row offers Follow back', (
    tester,
  ) async {
    stubList([
      page([request(1), request(2)]),
    ]);
    final gate = Completer<void>();
    stubRespond(gate: gate);
    when(
      () => graphRepo.follow(
        userId: any(named: 'userId'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async => graph.Relationship(userId: 'u1'));
    await open(tester, env: wide);

    await tester.tap(
      find.bySemanticsLabel('Accept follow request from @user1'),
    );
    await tester.pump();
    expect(
      tester.widget<Semantics>(answer('Accept').first).properties.enabled,
      isFalse,
    );
    expect(find.text('Follow back'), findsNothing);
    expect(find.text('@user2'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('@user1'), findsOneWidget);
    // No undo (founder answer B3).
    expect(find.text('Undo'), findsNothing);
    verify(
      () => onboarding.add(any(that: isA<OnboardingFollowRequestAnswered>())),
    ).called(1);

    await tester.tap(find.text('Follow back'));
    await tester.pumpAndSettle();
    verify(
      () => graphRepo.follow(
        userId: 'u1',
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).called(1);
  });

  testWidgets('no Follow back when the caller already follows them', (
    tester,
  ) async {
    stubList([
      page([request(1)]),
    ]);
    stubRespond(state: graph.FollowState.FOLLOW_STATE_FOLLOWING);
    await open(tester, env: wide);
    await tester.tap(answer('Accept'));
    await tester.pumpAndSettle();
    expect(find.text('Following'), findsOneWidget);
    expect(find.text('Follow back'), findsNothing);
  });

  testWidgets('Decline says so in the row, with no undo', (tester) async {
    stubList([
      page([request(1)]),
    ]);
    stubRespond();
    await open(tester, env: wide);
    await tester.tap(answer('Decline'));
    await tester.pumpAndSettle();
    expect(find.text('@user1'), findsOneWidget);
    expect(find.text('Declined'), findsOneWidget);
    expect(answer('Accept'), findsNothing);
    expect(find.text('Undo'), findsNothing);
    verify(
      () => graphRepo.respondToFollowRequest(
        requesterUserId: 'u1',
        accept: false,
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).called(1);
  });

  testWidgets('a failed answer restores the row and a retry reuses its key', (
    tester,
  ) async {
    stubList([
      page([request(1)]),
    ]);
    stubRespond(error: const NetworkException('offline'));
    await open(tester, env: wide);

    await tester.tap(answer('Accept'));
    await tester.pumpAndSettle();
    expect(find.text('@user1'), findsOneWidget); // back
    expect(
      find.text('No connection. Check your network and try again.'),
      findsOneWidget,
    );
    verifyNever(
      () => onboarding.add(any(that: isA<OnboardingFollowRequestAnswered>())),
    );

    // Retry the same answer: the same idempotency key (a replay is safe).
    stubRespond();
    await tester.tap(answer('Accept'));
    await tester.pumpAndSettle();
    final keys = verify(
      () => graphRepo.respondToFollowRequest(
        requesterUserId: 'u1',
        accept: true,
        idempotencyKey: captureAny(named: 'idempotencyKey'),
      ),
    ).captured;
    expect(keys, hasLength(2));
    expect(keys[0], keys[1]);
    expect(find.text('Follow back'), findsOneWidget);
  });

  testWidgets('a requester over the following cap explains, row returns', (
    tester,
  ) async {
    stubList([
      page([request(1)]),
    ]);
    stubRespond(
      error: const LimitReachedException('x', quota: 'requester_following'),
    );
    await open(tester, env: wide);
    await tester.tap(answer('Accept'));
    await tester.pumpAndSettle();
    expect(find.textContaining('You can still decline'), findsOneWidget);
    expect(find.text('@user1'), findsOneWidget);
  });

  testWidgets('Accept is not gated by anything but the server', (tester) async {
    stubList([
      page([request(1)]),
    ]);
    stubRespond();
    await open(tester, env: wide);
    await tester.tap(answer('Accept'));
    await tester.pumpAndSettle();
    expect(find.text('Follow back'), findsOneWidget);
    verifyNever(
      () => graphRepo.listFollowRequests(pageSize: 20, pageToken: 'x'),
    );
  });

  group('Screen 30 phone design', () {
    const reference = MatrixEnv(
      brightness: Brightness.light,
      size: Size(390, 844),
      textScale: 1,
    );
    const notice =
        'Your posts are protected. Only people you accept can see them.';

    testWidgets('shows the privacy notice, context and compact rows', (
      tester,
    ) async {
      whenListen(
        onboarding,
        const Stream<OnboardingState>.empty(),
        initialState: OnboardingState(
          status: OnboardingStatus.ready,
          profile: identity.Profile(isPrivate: true),
          pendingFollowRequestCount: 2,
        ),
      );
      stubList([
        page([request(1)..bio = 'Profile context', request(2)]),
      ]);
      await open(tester, env: reference);

      expect(find.text(notice), findsOneWidget);
      expect(find.text('2 pending'), findsOneWidget);
      expect(find.text('@user1'), findsOneWidget);
      expect(find.text('Profile context'), findsOneWidget);
      expect(find.text('@user2'), findsOneWidget);
      expect(tester.getTopLeft(find.byType(ListView)).dy, 65);
      final avatar = tester.getRect(find.byType(AppAvatar).first);
      expect(avatar.left, 16);
      expect(avatar.size, const Size.square(40));
      // The line about the person is under their handle.
      expect(
        tester.getTopLeft(find.text('Profile context')).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.text('@user1')).dy),
      );
      expect(tester.getTopLeft(find.text('User 1')).dx, 68);
      expect(find.byType(Divider), findsOneWidget); // under the header
    });

    testWidgets('what you share stands in place of the bio', (tester) async {
      when(() => graphRepo.commonGround(any(), hosting: any(named: 'hosting')))
          .thenAnswer(
            (_) async => [
              graph.CommonGround(
                userId: 'u1',
                community: graph.CommonCommunity(
                  communityId: '1',
                  name: 'Quiet Readers',
                ),
              ),
            ],
          );
      stubList([
        page([request(1)..bio = 'Profile context', request(2)..bio = 'Hello']),
      ]);
      await open(tester, env: reference);
      expect(find.text('In Quiet Readers with you'), findsOneWidget);
      expect(find.text('Profile context'), findsNothing);
      expect(find.text('Hello'), findsOneWidget);
      verify(() => graphRepo.commonGround(['u1', 'u2'], hosting: false))
          .called(1);
    });

    testWidgets('keeps the notice off for a public profile', (tester) async {
      stubList([
        page([request(1)]),
      ]);
      await open(tester, env: reference);
      expect(find.text(notice), findsNothing);
    });

    testWidgets('keeps answered rows and follows or unfollows inline', (
      tester,
    ) async {
      stubList([
        page([request(1), request(2)]),
      ]);
      final gate = Completer<void>();
      stubRespond(gate: gate);
      when(
        () => graphRepo.follow(
          userId: 'u1',
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer(
        (_) async => graph.Relationship(
          followState: graph.FollowState.FOLLOW_STATE_FOLLOWING,
        ),
      );
      when(
        () => graphRepo.unfollow(
          userId: 'u1',
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer(
        (_) async => graph.Relationship(
          followState: graph.FollowState.FOLLOW_STATE_NONE,
        ),
      );
      await open(tester, env: reference);
      await tester.tap(answer('Accept').first);
      await tester.pump();
      expect(find.text('@user1'), findsOneWidget);
      final button = tester.widget<Semantics>(answer('Accept').first);
      expect(button.properties.enabled, isFalse);
      gate.complete();
      await tester.pumpAndSettle();

      await tester.tap(answer('Decline'));
      await tester.pumpAndSettle();
      expect(find.text('@user2'), findsOneWidget);
      expect(find.text('Declined'), findsOneWidget);

      await tester.tap(find.text('Follow back'));
      await tester.pumpAndSettle();
      expect(find.text('Following'), findsOneWidget);
      await tester.tap(find.text('Following'));
      await tester.pumpAndSettle();
      expect(find.text('Follow back'), findsOneWidget);
      expectNoOverflow(tester);
    });
  });

  group('R8 restyle', () {
    void pending(int n) => whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        pendingFollowRequestCount: n,
      ),
    );

    testWidgets('the header says how many are pending (GetMe), spoken with '
        'the title', (tester) async {
      pending(3);
      stubList([
        page([request(1)]),
      ]);
      final semantics = tester.ensureSemantics();
      await open(tester, env: wide);

      expect(find.text('3 pending'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('3 pending')).dy,
        greaterThan(tester.getTopLeft(find.text('Follow requests')).dy),
      );
      semantics.dispose();
    });

    testWidgets('nothing pending: no subtitle line at all', (tester) async {
      stubList([page(const [])]);
      await open(tester);

      expect(find.textContaining('pending'), findsNothing);
    });

    for (final (width, scale) in [
      (320.0, 2.0),
      (360.0, 2.0),
      (600.0, 2.0),
      (1024.0, 1.0),
    ]) {
      testWidgets(
        '${width.toInt()}dp x$scale: the answers keep 48 dp and the pills never '
        'ellipsize',
        (tester) async {
          pending(1000);
          stubList([
            page([request(1, name: 'A long display name for the row')]),
          ]);
          await open(
            tester,
            env: MatrixEnv(
              brightness: Brightness.light,
              size: Size(width, 900),
              textScale: scale,
            ),
          );

          expectNoOverflow(tester);
          expect(find.text('1000 or more pending'), findsOneWidget);
          for (final label in ['Accept', 'Decline']) {
            final pill = answer(label);
            expectMinTarget(tester, pill);
            if (label == 'Decline') continue; // a cross
            final text = tester.renderObject<RenderParagraph>(
              find.descendant(of: pill, matching: find.text(label)),
            );
            expect(text.didExceedMaxLines, isFalse);
          }
        },
      );
    }

    testWidgets('RTL: the avatar leads on the right with its gap, the pills '
        'on the left', (tester) async {
      stubList([
        page([request(1)]),
      ]);
      await pumpThemed(
        tester,
        Directionality(
          textDirection: TextDirection.rtl,
          child: MultiRepositoryProvider(
            providers: [
              RepositoryProvider<GraphRepository>.value(value: graphRepo),
            ],
            child: BlocProvider<OnboardingBloc>.value(
              value: onboarding,
              child: const FollowRequestsScreen(),
            ),
          ),
        ),
        size: const Size(600, 800),
        useScaffold: false,
      );

      final avatar = tester.getRect(find.byType(AppAvatar));
      final name = tester.getRect(find.text('User 1'));
      final accept = tester.getRect(answer('Accept'));
      expect(avatar.left - name.right, greaterThanOrEqualTo(AppSpacing.smd));
      expect(accept.right, lessThan(name.left));
      expectNoOverflow(tester);
    });
  });

  group('rows follow the FollowRequests design', () {
    for (final width in const [600.0, 1024.0]) {
      testWidgets('at ${width.toInt()}: a 16 dp gutter, 12 dp above and '
          'below, a 40 dp avatar, a 12 dp gap, no dividers', (tester) async {
        stubList([
          page([request(1), request(2)]),
        ]);
        await open(
          tester,
          env: MatrixEnv(
            brightness: Brightness.light,
            size: Size(width, 900),
            textScale: 1,
          ),
        );

        final avatars = find.byType(AppAvatar);
        final first = tester.getRect(avatars.at(0));
        expect(first.size, const Size.square(40));
        final column = tester.getRect(find.byType(PersonRow).first);
        expect(first.left - column.left, AppSpacing.md);
        // Centred on the 48 dp pills: 12 dp plus the 4 dp the pills add.
        expect(first.top - column.top, closeTo(16, 0.5));
        expect(
          tester.getRect(find.text('User 1')).left - first.right,
          closeTo(12, 0.5),
        );
        // The two rows touch: no hairline between them.
        expect(
          tester.getRect(find.byType(PersonRow).at(1)).top,
          closeTo(tester.getRect(find.byType(PersonRow).first).bottom, 0.5),
        );
        expect(
          find.descendant(
            of: find.byType(PersonRow),
            matching: find.byType(Divider),
          ),
          findsNothing,
        );
        expectNoOverflow(tester);
      });
    }

    testWidgets('RTL at 2.0: no overflow, the gutter mirrors', (tester) async {
      stubList([
        page([request(1)]),
      ]);
      await pumpThemed(
        tester,
        Directionality(
          textDirection: TextDirection.rtl,
          child: MultiRepositoryProvider(
            providers: [
              RepositoryProvider<GraphRepository>.value(value: graphRepo),
            ],
            child: BlocProvider<OnboardingBloc>.value(
              value: onboarding,
              child: const FollowRequestsScreen(),
            ),
          ),
        ),
        size: const Size(360, 800),
        textScale: 2,
        useScaffold: false,
      );
      expectNoOverflow(tester);
      final row = tester.getRect(find.byType(ListView));
      final avatar = tester.getRect(find.byType(AppAvatar));
      expect(row.right - avatar.right, 16);
    });
  });

  // The phone row: the tick after the name, before the lock.
  group('the verified tick', () {
    graph.UserListItem ticked({
      bool brand = false,
      bool subscriber = false,
      bool isPrivate = false,
      String? name,
    }) {
      final item = request(1, isPrivate: isPrivate, name: name);
      withTick(item.user, brand: brand, subscriber: subscriber);
      return item;
    }

    for (final (brand, subscriber, kind) in kTickCases) {
      testWidgets(tickCaseName(brand, subscriber, kind), (tester) async {
        stubList([
          page([ticked(brand: brand, subscriber: subscriber)]),
        ]);
        await open(tester);
        expect(shownTick(tester), kind);
      });
    }

    forEachThemeAndWidth('a long name with the tick and the lock: the name '
        'gives way, both badges stay', (tester, env) async {
      const long =
          'A very long display name that would fill the whole row and more';
      stubList([
        page([ticked(isPrivate: true, name: long, subscriber: true)]),
      ]);
      await open(tester, env: env);
      expectNoOverflow(tester);
      if (env.size.width >= AppBreakpoints.mobile) return;
      expectTickAfterName(tester, find.text(long), env.size.width);
      final tick = tester.getRect(find.byType(VerifiedBadge));
      final lock = tester.getRect(find.byType(ProtectedBadge));
      expect(tick.right, lessThanOrEqualTo(lock.left));
    }, textScales: kMatrixTextScalesLarge);
  });
}
