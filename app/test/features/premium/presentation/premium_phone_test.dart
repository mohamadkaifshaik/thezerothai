import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:dzeroth/features/premium/domain/subscription_repository.dart';
import 'package:dzeroth/features/premium/presentation/bloc/subscription_cubit.dart';
import 'package:dzeroth/features/premium/presentation/premium_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rigs/theme_harness.dart';

/// The phone Plus page (design screen 27): the current plan line, the price
/// card, Get Plus, Restore purchases and Terms. There is no billing switch:
/// the app sells one monthly product.

const _offering = SubscriptionOffering(
  packageIdentifier: 'plus-monthly',
  productIdentifier: 'test-plus',
  tier: SubscriptionTier.plus,
  localizedPrice: '₹149.00',
  billingPeriod: 'monthly',
);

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
  Future<SubscriptionPurchaseResult> presentPaywall(String uid) async =>
      const SubscriptionPurchaseResult(PurchaseDisposition.verifying);

  @override
  Future<void> presentCustomerCenter(String uid) async {}

  @override
  void clearSession() {}
}

void main() {
  const phone = Size(390, 844);

  Future<(SubscriptionCubit, _Repository)> pumpPage(
    WidgetTester tester, {
    _Repository? repo,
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
    await pumpThemed(
      tester,
      BlocProvider.value(value: cubit, child: const PremiumDialog()),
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
        size: const Size(320, 568),
        textScale: 2,
        brightness: brightness,
      );
      expect(tester.takeException(), isNull);
      for (final text in [
        'Get Plus',
        'Renews monthly until canceled in your store account.',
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

  testWidgets('shows the plan line, the price card and the actions', (
    tester,
  ) async {
    await pumpPage(tester);

    expect(find.text('DZEROTH PLUS'), findsOneWidget);
    expect(find.text('Write more.\nPublish articles.'), findsOneWidget);
    expect(find.text('You are on the Free plan.'), findsOneWidget);
    expect(find.textContaining('₹149.00 / month'), findsOneWidget);
    expect(find.text('Posts up to 15,000 characters'), findsOneWidget);
    expect(find.text('Article publishing'), findsOneWidget);
    expect(find.text('Get Plus'), findsOneWidget);
    expect(find.text('Restore purchases'), findsOneWidget);
    expect(find.text('Terms'), findsOneWidget);
    expect(
      find.text('Renews monthly until canceled in your store account.'),
      findsOneWidget,
    );
    expect(find.byTooltip('Close'), findsOneWidget);
    // One monthly product only: no billing-period switch.
    expect(find.textContaining('Yearly'), findsNothing);
    expect(tester.takeException(), isNull);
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
    expect(find.text('Payment is pending approval.'), findsOneWidget);
  });

  testWidgets('Restore purchases calls restore', (tester) async {
    final (_, repo) = await pumpPage(tester);

    await tester.ensureVisible(find.text('Restore purchases'));
    await tester.tap(find.text('Restore purchases'));
    await tester.pumpAndSettle();

    expect(repo.restores, 1);
  });

  testWidgets('without sales: no Get Plus, restore stays', (tester) async {
    await pumpPage(tester, repo: _Repository(sales: false));

    expect(
      find.text('New subscriptions are currently unavailable.'),
      findsOneWidget,
    );
    expect(find.text('Get Plus'), findsNothing);
    expect(find.text('Restore purchases'), findsOneWidget);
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

    expect(find.text('Write more.\nPublish articles.'), findsOneWidget);
    expect(find.textContaining('₹99 / month'), findsOneWidget);
    expect(
      find.textContaining('India launch price includes GST'),
      findsOneWidget,
    );
    expect(find.text('Get Plus'), findsNothing);
    expect(find.text('Restore purchases'), findsNothing);
  });

  testWidgets('wider than a phone keeps the plan comparison', (tester) async {
    await pumpThemed(tester, const PremiumDialog(), size: const Size(800, 900));

    expect(find.text('Subscriptions'), findsOneWidget);
    expect(find.text('Compare plans'), findsOneWidget);
    expect(find.text('DZEROTH PLUS'), findsNothing);
  });
}
