import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/posts/domain/post_text_rules.dart';
import 'package:dzeroth/features/posts/presentation/post_subscription_policy.dart';
import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:dzeroth/features/premium/domain/subscription_repository.dart';
import 'package:dzeroth/features/premium/presentation/bloc/subscription_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _Repository
    implements SubscriptionRepository, HostedSubscriptionRepository {
  int accessLoads = 0;

  /// What the server answers; null is a Free account that never subscribed.
  SubscriptionAccess Function(String uid)? access;

  @override
  bool get hasStoreUi => true;

  @override
  Future<SubscriptionAccess> getAccess(String uid) async {
    accessLoads++;
    if (access case final answer?) return answer(uid);
    return SubscriptionAccess(
      uid: uid,
      tier: SubscriptionTier.free,
      verification: SubscriptionVerification.noSubscription,
      purchasesAvailable: true,
    );
  }

  @override
  Future<List<SubscriptionOffering>> getOfferings(String uid) async => [
    const SubscriptionOffering(
      packageIdentifier: 'plus-monthly',
      productIdentifier: 'test-plus',
      tier: SubscriptionTier.plus,
      localizedPrice: 'localized-store-price',
      billingPeriod: 'monthly',
    ),
  ];

  @override
  void clearSession() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AuthState _signedIn(String uid) => AuthState(
  status: AuthStatus.authenticated,
  user: AppUser(uid: uid, emailVerified: true, isPasswordProvider: false),
);

void main() {
  late _MockAuth auth;
  late _Repository repo;
  late DateTime clock;
  late SubscriptionCubit cubit;

  setUp(() {
    auth = _MockAuth();
    repo = _Repository();
    clock = DateTime.now().toUtc();
    cubit = SubscriptionCubit(
      repository: repo,
      sessionEpoch: SessionEpoch(),
      now: () => clock,
    );
  });
  tearDown(() => cubit.close());

  Future<BuildContext> pump(
    WidgetTester tester, {
    bool withCubit = true,
  }) async {
    late BuildContext captured;
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: auth),
          if (withCubit) BlocProvider<SubscriptionCubit>.value(value: cubit),
        ],
        child: Builder(
          builder: (context) {
            captured = context;
            return const SizedBox();
          },
        ),
      ),
    );
    return captured;
  }

  testWidgets('subscriptionCanUpsell follows the signed-in account', (
    tester,
  ) async {
    when(() => auth.state).thenReturn(_signedIn('a'));
    await cubit.setAccount('a');
    final context = await pump(tester);
    expect(subscriptionCanUpsell(context), isTrue);
  });

  testWidgets('subscriptionCanUpsell is false for another signed-in account', (
    tester,
  ) async {
    when(() => auth.state).thenReturn(_signedIn('b'));
    await cubit.setAccount('a');
    final context = await pump(tester);
    expect(subscriptionCanUpsell(context), isFalse);
  });

  testWidgets('subscriptionCanUpsell is false without a cubit', (tester) async {
    when(() => auth.state).thenReturn(_signedIn('a'));
    final context = await pump(tester, withCubit: false);
    expect(subscriptionCanUpsell(context), isFalse);
  });

  SubscriptionAccess plus(
    String uid, {
    SubscriptionCapabilities? capabilities,
  }) => SubscriptionAccess(
    uid: uid,
    tier: SubscriptionTier.plus,
    verification: SubscriptionVerification.verified,
    verifiedAt: clock,
    validUntil: clock.add(const Duration(minutes: 15)),
    capabilities: capabilities,
  );

  testWidgets('a limit above what this app can count is cut to it, never to '
      "Free's", (tester) async {
    when(() => auth.state).thenReturn(_signedIn('a'));
    repo.access = (uid) => plus(
      uid,
      capabilities: const SubscriptionCapabilities(
        maxPostRunes: 25000,
        publishArticles: true,
        schedulePosts: true,
      ),
    );
    await cubit.setAccount('a');
    final context = await pump(tester);
    final limit = subscriptionPostLimit(context);
    expect(limit, kMaxPaidPostCodePoints);
    expect(analyzePostDraft('a' * 400, maxCodePoints: limit).problem, isNull);
  });

  testWidgets("the composer's limit and scheduling follow the server's list", (
    tester,
  ) async {
    when(() => auth.state).thenReturn(_signedIn('a'));
    repo.access = (uid) => plus(
      uid,
      capabilities: const SubscriptionCapabilities(
        maxPostRunes: 9000,
        publishArticles: true,
        schedulePosts: false,
      ),
    );
    await cubit.setAccount('a');
    final context = await pump(tester);
    expect(subscriptionPostLimit(context), 9000);
    expect(subscriptionCanSchedule(context), isFalse);
  });

  testWidgets('Plus from an older server keeps the shipped limits', (
    tester,
  ) async {
    when(() => auth.state).thenReturn(_signedIn('a'));
    repo.access = plus;
    await cubit.setAccount('a');
    final context = await pump(tester);
    expect(subscriptionPostLimit(context), 15000);
    expect(subscriptionCanSchedule(context), isTrue);
  });

  testWidgets("Free, and another account's Plus, get Free's limits", (
    tester,
  ) async {
    when(() => auth.state).thenReturn(_signedIn('a'));
    await cubit.setAccount('a');
    final context = await pump(tester);
    expect(subscriptionPostLimit(context), 280);
    expect(subscriptionCanSchedule(context), isFalse);

    repo.access = plus;
    await cubit.setAccount('b');
    expect(subscriptionPostLimit(context), 280);
    expect(subscriptionCanSchedule(context), isFalse);
  });

  testWidgets('the Schedule button: open for Plus, the upsell for Free where '
      'Plus is sold, hidden for Free where it is not', (tester) async {
    when(() => auth.state).thenReturn(_signedIn('a'));
    await cubit.setAccount('a');
    final context = await pump(tester);
    expect(subscriptionScheduleOffer(context), ScheduleOffer.upsell);

    repo.access = (uid) => SubscriptionAccess(
      uid: uid,
      tier: SubscriptionTier.free,
      verification: SubscriptionVerification.noSubscription,
    );
    await cubit.refresh();
    expect(subscriptionScheduleOffer(context), ScheduleOffer.hidden);

    repo.access = plus;
    await cubit.refresh();
    expect(subscriptionScheduleOffer(context), ScheduleOffer.open);
  });

  testWidgets('an unknown status keeps the Schedule button: the server '
      'decides', (tester) async {
    when(() => auth.state).thenReturn(_signedIn('a'));
    final context = await pump(tester);
    expect(subscriptionScheduleOffer(context), ScheduleOffer.open);

    repo.access = (uid) => SubscriptionAccess(
      uid: uid,
      tier: SubscriptionTier.plus,
      verification: SubscriptionVerification.unavailable,
    );
    await cubit.setAccount('a');
    expect(subscriptionScheduleOffer(context), ScheduleOffer.open);
  });

  testWidgets('without a subscription cubit the Schedule button stays', (
    tester,
  ) async {
    when(() => auth.state).thenReturn(_signedIn('a'));
    final context = await pump(tester, withCubit: false);
    expect(subscriptionScheduleOffer(context), ScheduleOffer.open);
  });

  testWidgets('a failed check is not asked again at once, although an open '
      'composer reads its limit on every status change', (tester) async {
    when(() => auth.state).thenReturn(_signedIn('a'));
    repo.access = (_) => throw StateError('offline');
    await cubit.setAccount('a');
    expect(repo.accessLoads, 1);
    final context = await pump(tester);
    final changes = subscriptionPostChanges(
      context,
    )!.listen((_) => subscriptionPostLimit(context));
    addTearDown(changes.cancel);

    subscriptionPostLimit(context);
    await tester.pump();
    expect(repo.accessLoads, 1);

    clock = clock.add(const Duration(seconds: 10));
    subscriptionPostLimit(context);
    await tester.pump();
    expect(repo.accessLoads, 2);
  });

  testWidgets('subscriptionPostLimit refreshes stale status', (tester) async {
    when(() => auth.state).thenReturn(_signedIn('a'));
    await cubit.setAccount('a');
    final context = await pump(tester);
    expect(repo.accessLoads, 1);
    subscriptionPostLimit(context);
    await tester.pump();
    expect(repo.accessLoads, 1, reason: 'fresh status is not refetched');
    clock = clock.add(const Duration(minutes: 11));
    subscriptionPostLimit(context);
    await tester.pump();
    expect(repo.accessLoads, 2);
  });
}
