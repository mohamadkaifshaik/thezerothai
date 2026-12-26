import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/posts/presentation/scheduled/edit_scheduled_post.dart';
import 'package:dzeroth/features/posts/presentation/scheduled/scheduled_posts_cubit.dart';
import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:dzeroth/features/premium/domain/subscription_repository.dart';
import 'package:dzeroth/features/premium/presentation/bloc/subscription_cubit.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/scheduled_fixtures.dart';

class _Auth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _Billing extends Mock implements SubscriptionRepository {}

/// The editor counts by the plan of the person editing.
void main() {
  Future<void> open(WidgetTester tester, {required bool plus}) async {
    final auth = _Auth();
    when(() => auth.state).thenReturn(
      const AuthState(
        status: AuthStatus.authenticated,
        user: AppUser(uid: 'a', emailVerified: true, isPasswordProvider: false),
      ),
    );
    final billing = _Billing();
    final now = DateTime.now().toUtc();
    when(() => billing.getAccess('a')).thenAnswer(
      (_) async => SubscriptionAccess(
        uid: 'a',
        tier: plus ? SubscriptionTier.plus : SubscriptionTier.free,
        verification: plus
            ? SubscriptionVerification.verified
            : SubscriptionVerification.noSubscription,
        verifiedAt: now,
        validUntil: now.add(const Duration(minutes: 10)),
        purchasesAvailable: true,
      ),
    );
    final subscription = SubscriptionCubit(
      repository: billing,
      sessionEpoch: SessionEpoch(),
    );
    addTearDown(subscription.close);
    await subscription.setAccount('a');
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<SubscriptionCubit>.value(value: subscription),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: EditScheduledPostView(
              item: scheduledPost(1, text: 'long ' * 100),
              onSave: ({text, publishAt}) async =>
                  const ScheduledEdit(ScheduledEditOutcome.saved),
              page: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  bool canSave(WidgetTester tester) =>
      tester
          .widget<AppPillButton>(find.widgetWithText(AppPillButton, 'Save'))
          .onPressed !=
      null;

  testWidgets('with Plus a long post can be edited', (tester) async {
    await open(tester, plus: true);
    await tester.enterText(find.byType(TextField), 'longer ' * 100);
    await tester.pump();
    expect(canSave(tester), isTrue);
  });

  testWidgets('without Plus a new text keeps to 280', (tester) async {
    await open(tester, plus: false);
    await tester.enterText(find.byType(TextField), 'longer ' * 100);
    await tester.pump();
    expect(canSave(tester), isFalse);
  });
}
