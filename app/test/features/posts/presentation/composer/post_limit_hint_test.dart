import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/domain/post_text_rules.dart';
import 'package:dzeroth/features/posts/domain/posts_feature_flag.dart';
import 'package:dzeroth/features/posts/presentation/drafts/draft_problem_hint.dart';
import 'package:dzeroth/features/posts/presentation/composer/post_limit_hint.dart';
import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:dzeroth/features/premium/domain/subscription_repository.dart';
import 'package:dzeroth/features/premium/presentation/bloc/subscription_cubit.dart';
import 'package:dzeroth/features/premium/presentation/plus_upsell.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockAuth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _Repository
    implements SubscriptionRepository, HostedSubscriptionRepository {
  _Repository({required this.sales});
  final bool sales;

  @override
  bool get hasStoreUi => true;

  @override
  Future<SubscriptionAccess> getAccess(String uid) async => SubscriptionAccess(
    uid: uid,
    tier: SubscriptionTier.free,
    verification: SubscriptionVerification.noSubscription,
    purchasesAvailable: sales,
  );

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

void main() {
  late _MockAuth auth;

  setUp(() {
    auth = _MockAuth();
    when(() => auth.state).thenReturn(
      const AuthState(
        status: AuthStatus.authenticated,
        user: AppUser(uid: 'a', emailVerified: true, isPasswordProvider: false),
      ),
    );
  });

  Future<void> pump(
    WidgetTester tester,
    Widget hint, {
    required bool canBuy,
    Set<String> features = const {},
  }) async {
    final onboarding = _MockOnboarding();
    when(() => onboarding.state).thenReturn(
      OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: features,
      ),
    );
    final cubit = SubscriptionCubit(
      repository: _Repository(sales: canBuy),
      sessionEpoch: SessionEpoch(),
    );
    addTearDown(cubit.close);
    await cubit.setAccount('a');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MultiBlocProvider(
            providers: [
              BlocProvider<AuthBloc>.value(value: auth),
              BlocProvider<OnboardingBloc>.value(value: onboarding),
              BlocProvider<SubscriptionCubit>.value(value: cubit),
            ],
            child: Row(children: [hint]),
          ),
        ),
      ),
    );
  }

  testWidgets('under the limit shows nothing', (tester) async {
    await pump(
      tester,
      const PostLimitHint(problem: null, limit: 280),
      canBuy: true,
    );
    expect(find.text(kPlusUpsellText), findsNothing);
    expect(find.textContaining('Posts can be up to'), findsNothing);
  });

  testWidgets('over 280 with upsell shows the upgrade line and button', (
    tester,
  ) async {
    await pump(
      tester,
      const PostLimitHint(problem: PostDraftProblem.tooLong, limit: 280),
      canBuy: true,
    );
    expect(find.text(kPlusUpsellText), findsOneWidget);
    expect(find.widgetWithText(AppPillButton, 'Upgrade'), findsOneWidget);
  });

  testWidgets('the upgrade line promises scheduling only where it is on', (
    tester,
  ) async {
    const hint = PostLimitHint(problem: PostDraftProblem.tooLong, limit: 280);
    await pump(
      tester,
      hint,
      canBuy: true,
      features: {kFeaturePosts, kFeatureScheduledPosts},
    );
    expect(find.text(kPlusUpsellWithSchedulingText), findsOneWidget);

    await pump(tester, hint, canBuy: true, features: {kFeaturePosts});
    expect(find.text(kPlusUpsellText), findsOneWidget);
    expect(find.textContaining('schedule'), findsNothing);
  });

  testWidgets('over 280 without upsell shows neutral copy', (tester) async {
    await pump(
      tester,
      const PostLimitHint(problem: PostDraftProblem.tooLong, limit: 280),
      canBuy: false,
    );
    expect(find.text('Posts can be up to 280 characters.'), findsOneWidget);
    expect(find.text(kPlusUpsellText), findsNothing);
    expect(find.text('Upgrade'), findsNothing);
  });

  testWidgets('over the Plus limit shows neutral copy', (tester) async {
    await pump(
      tester,
      const PostLimitHint(problem: PostDraftProblem.tooLong, limit: 15000),
      canBuy: true,
    );
    expect(find.text('Posts can be up to 15,000 characters.'), findsOneWidget);
    expect(find.text('Upgrade'), findsNothing);
  });

  testWidgets('DraftProblemHint with a limit shows the limit hint', (
    tester,
  ) async {
    await pump(
      tester,
      const DraftProblemHint(problem: PostDraftProblem.tooLong, limit: 280),
      canBuy: true,
    );
    expect(find.text(kPlusUpsellText), findsOneWidget);
  });

  testWidgets('DraftProblemHint without a limit stays silent when too long', (
    tester,
  ) async {
    await pump(
      tester,
      const DraftProblemHint(problem: PostDraftProblem.tooLong),
      canBuy: true,
    );
    expect(find.text(kPlusUpsellText), findsNothing);
    expect(find.textContaining('Posts can be up to'), findsNothing);
  });
}
