import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/domain/posts_feature_flag.dart';
import 'package:dzeroth/features/premium/domain/premium_plans.dart';
import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:dzeroth/features/premium/domain/subscription_repository.dart';
import 'package:dzeroth/features/premium/presentation/bloc/subscription_cubit.dart';
import 'package:dzeroth/features/premium/presentation/premium_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rigs/theme_harness.dart';

/// The Subscriptions page on a phone with the store: both plans, Get Plus or
/// the line in its place, Restore purchases and help. There is no billing
/// switch: the app sells one monthly product.

const _offering = SubscriptionOffering(
  packageIdentifier: 'plus-monthly',
  productIdentifier: 'test-plus',
  tier: SubscriptionTier.plus,
  localizedPrice: '₹149.00',
  billingPeriod: 'monthly',
);

const _allLines = {
  kFeaturePosts,
  kFeatureScheduledPosts,
  kFeatureVerifiedTicks,
};

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _Repository
    implements SubscriptionRepository, HostedSubscriptionRepository {
  _Repository({this.sales = true, this.tier = SubscriptionTier.free});

  final bool sales;
  final SubscriptionTier tier;
  int purchases = 0;
  int restores = 0;

  @override
  bool get hasStoreUi => true;

  @override
  Future<SubscriptionAccess> getAccess(String uid) async =>
      tier == SubscriptionTier.free
      ? SubscriptionAccess(
          uid: uid,
          tier: tier,
          verification: SubscriptionVerification.noSubscription,
          purchasesAvailable: sales,
        )
      : SubscriptionAccess(
          uid: uid,
          tier: tier,
          verification: SubscriptionVerification.verified,
          verifiedAt: DateTime.now(),
          validUntil: DateTime.now().add(const Duration(minutes: 10)),
        );

  @override
  Future<List<SubscriptionOffering>> getOfferings(String uid) async => [
    _offering,
  ];

  @override
  Future<SubscriptionPurchaseResult> purchase(
    String uid,
    SubscriptionOffering offering,
  ) async {
    purchases++;
    return const SubscriptionPurchaseResult(PurchaseDisposition.pending);
  }

  @override
  Future<SubscriptionPurchaseResult> restore(String uid) async {
    restores++;
    return const SubscriptionPurchaseResult(PurchaseDisposition.refreshed);
  }

  @override
  Future<void> openStoreSubscriptions(String uid) async {}

  @override
  void clearSession() {}
}

void main() {
  const phone = Size(390, 844);

  Future<(SubscriptionCubit, _Repository)> pumpPage(
    WidgetTester tester, {
    _Repository? repo,
    Set<String> features = const {},
    Size size = phone,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    final repository = repo ?? _Repository();
    final cubit = SubscriptionCubit(
      repository: repository,
      sessionEpoch: SessionEpoch(),
    );
    addTearDown(cubit.close);
    await cubit.setAccount('a');
    final onboarding = _MockOnboarding();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(enabledFeatures: features),
    );
    await pumpThemed(
      tester,
      MultiBlocProvider(
        providers: [
          BlocProvider<OnboardingBloc>.value(value: onboarding),
          BlocProvider<SubscriptionCubit>.value(value: cubit),
        ],
        child: const PremiumDialog(),
      ),
      size: size,
      textScale: textScale,
      brightness: brightness,
    );
    return (cubit, repository);
  }

  // Premium audit Phase D: the smallest phones at the largest text size, in
  // both themes. Price, renewal terms, Terms, Restore and Buy stay reachable.
  for (final brightness in Brightness.values) {
    testWidgets('320 dp at 200% text (${brightness.name}): every disclosure '
        'and action is reachable', (tester) async {
      await pumpPage(
        tester,
        // Every line of the card, so the page is at its longest.
        features: _allLines,
        size: const Size(320, 568),
        textScale: 2,
        brightness: brightness,
      );
      expect(tester.takeException(), isNull);
      for (final text in [
        'Get Plus',
        'Renews monthly until you cancel in your store account.',
        'Terms',
        'Privacy Policy',
        'Restore purchases',
      ]) {
        await tester.ensureVisible(find.text(text));
        await tester.pumpAndSettle();
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.textContaining('₹149.00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a subscriber sees Manage subscription and no Get Plus', (
    tester,
  ) async {
    await pumpPage(tester, repo: _Repository(tier: SubscriptionTier.plus));
    expect(find.text('Your Plus subscription is active.'), findsOneWidget);
    expect(find.text('Get Plus'), findsNothing);
    await tester.ensureVisible(find.text('Manage subscription'));
    expect(find.text('Manage subscription'), findsOneWidget);
    expect(find.text('Restore purchases'), findsOneWidget);
  });

  testWidgets('both plans, Plus first, the store price and the actions', (
    tester,
  ) async {
    await pumpPage(tester);

    expect(find.text(PremiumDialog.title), findsOneWidget);
    expect(find.text('₹149.00 a month'), findsOneWidget);
    expect(find.text('Posts up to 15,000 characters'), findsOneWidget);
    expect(find.text('Write and publish articles'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Plus')).dy,
      lessThan(tester.getTopLeft(find.text('Free')).dy),
    );
    // The account is on Free: the badge says it, no line repeats it.
    expect(find.text('Your plan'), findsOneWidget);
    expect(find.text('You are on the Free plan.'), findsNothing);
    for (final text in [
      'Get Plus',
      'Restore purchases',
      'Get help',
      'Terms',
      'Privacy Policy',
      'Renews monthly until you cancel in your store account.',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('Refresh status'), findsNothing);
    expect(find.byTooltip('Close'), findsOneWidget);
    // One monthly product only: no billing-period switch.
    expect(find.textContaining('Yearly'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Plus card lists what this account would get, in order', (
    tester,
  ) async {
    const lines = [
      'Posts up to 15,000 characters',
      'Write and publish articles',
      'Schedule posts up to 60 days ahead',
      'A teal tick by your name',
      'Everything in Free',
    ];
    await pumpPage(tester, features: _allLines);
    final tops = [
      for (final line in lines) tester.getTopLeft(find.text(line)).dy,
    ];
    expect(tops, [...tops]..sort());
  });

  testWidgets('an ability that is off for the account is not promised', (
    tester,
  ) async {
    await pumpPage(tester, features: {kFeaturePosts});
    expect(find.text('Schedule posts up to 60 days ahead'), findsNothing);
    expect(find.text('A teal tick by your name'), findsNothing);
    expect(find.text('Everything in Free'), findsOneWidget);
  });

  testWidgets('sales closed: a payer keeps Restore and Manage', (tester) async {
    final (payer, _) = await pumpPage(
      tester,
      repo: _Repository(sales: false, tier: SubscriptionTier.plus),
    );
    expect(payer.canUpsell(), isFalse);
    expect(find.text('Get Plus'), findsNothing);
    expect(find.text('Restore purchases'), findsOneWidget);
    expect(find.text('Manage subscription'), findsOneWidget);
  });

  testWidgets('Get Plus starts the purchase of the displayed offering', (
    tester,
  ) async {
    final (cubit, repo) = await pumpPage(tester);

    await tester.ensureVisible(find.text('Get Plus'));
    await tester.tap(find.text('Get Plus'));
    await tester.pumpAndSettle();

    expect(repo.purchases, 1);
    expect(cubit.state.phase, SubscriptionPhase.pending);
    expect(find.text('Get Plus'), findsNothing);
    expect(find.textContaining('Payment is pending approval.'), findsOneWidget);
  });

  testWidgets('Restore purchases calls restore', (tester) async {
    final (_, repo) = await pumpPage(tester);

    await tester.ensureVisible(find.text('Restore purchases'));
    await tester.tap(find.text('Restore purchases'));
    await tester.pumpAndSettle();

    expect(repo.restores, 1);
  });

  testWidgets('without sales: no Get Plus, restore stays', (tester) async {
    final (cubit, _) = await pumpPage(tester, repo: _Repository(sales: false));

    expect(
      find.text('New subscriptions are currently unavailable.'),
      findsOneWidget,
    );
    expect(find.text('Get Plus'), findsNothing);
    expect(cubit.canUpsell(), isFalse, reason: 'no upsell anywhere else');
    expect(find.text('Restore purchases'), findsOneWidget);
    expect(find.text('Get help'), findsOneWidget);
    expect(find.text('Terms'), findsNothing);
  });

  testWidgets('a Plus subscriber sees the status and Manage, not Get Plus', (
    tester,
  ) async {
    await pumpPage(tester, repo: _Repository(tier: SubscriptionTier.plus));

    expect(find.text('Your Plus subscription is active.'), findsOneWidget);
    expect(find.text('Get Plus'), findsNothing);
    expect(find.text('Manage subscription'), findsOneWidget);
  });

  testWidgets('without billing it is the informational preview', (
    tester,
  ) async {
    await pumpThemed(tester, const PremiumDialog(), size: phone);

    expect(find.text(PremiumDialog.title), findsOneWidget);
    expect(find.text('₹99 a month'), findsOneWidget);
    expect(
      find.textContaining('India launch price includes GST'),
      findsOneWidget,
    );
    expect(find.text('Get Plus'), findsNothing);
    expect(find.text('Restore purchases'), findsNothing);
  });

  testWidgets('wider: Free and Plus side by side', (tester) async {
    await pumpPage(tester, size: const Size(800, 900));

    final free = tester.getTopLeft(find.text('Free'));
    final plus = tester.getTopLeft(find.text('Plus'));
    expect(free.dy, plus.dy);
    expect(free.dx, lessThan(plus.dx));
    expect(find.text('Get Plus'), findsOneWidget);
    expect(find.textContaining('stay free for everyone'), findsOneWidget);
  });
}
