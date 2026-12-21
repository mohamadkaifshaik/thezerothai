import 'dart:async';

import 'package:dzeroth/features/moderation/presentation/bloc/account_status_cubit.dart';
import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/core/feature_flags/service_feature_gate.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/moderation/data/moderation_repository.dart';
import 'package:dzeroth/features/moderation/domain/enforcement_copy.dart';
import 'package:dzeroth/features/moderation/presentation/account_status_screen.dart';
import 'package:dzeroth/features/moderation/presentation/appeal_error_messages.dart';
import 'package:dzeroth/features/moderation/presentation/bloc/appeal_cubit.dart';
import 'package:dzeroth/gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../support/fakes/fake_transport.dart';

void main() {
  late List<Object> requests;
  late List<pb.Enforcement> mine;
  Object? failAppeal;

  ModerationRepository repository({bool reportsOn = false}) {
    requests = [];
    return ModerationRepository(
      apiClient: ApiClient.withTransport(
        FakeTransport((procedure, input) async {
          requests.add(input);
          if (input is pb.GetMyEnforcementsRequest) {
            return pb.GetMyEnforcementsResponse(enforcements: mine);
          }
          if (input is pb.SubmitAppealRequest) {
            final f = failAppeal;
            if (f != null) {
              failAppeal = null;
              throw f;
            }
            return pb.SubmitAppealResponse(
              enforcement: mine.first.deepCopy()
                ..appealState = pb.AppealState.APPEAL_STATE_PENDING,
            );
          }
          throw StateError(procedure);
        }),
      ),
      // Reports off: the account's own decisions are never behind it.
      gate: ServiceFeatureGate(isEnabled: () => reportsOn),
    );
  }

  pb.Enforcement posting({bool active = true}) => pb.Enforcement(
    enforcementId: 'e1',
    kind: pb.EnforcementKind.ENFORCEMENT_KIND_RESTRICT_POSTING,
    ruleCode: 'SPAM_LINKS',
    createdAt: Timestamp.fromDateTime(DateTime.utc(2026, 12, 1)),
    expiresAt: Timestamp.fromDateTime(DateTime.utc(2026, 12, 8)),
    active: active,
    appealState: pb.AppealState.APPEAL_STATE_NONE,
  );

  setUp(() {
    mine = [posting()];
    failAppeal = null;
  });

  test('old status cannot reopen an appeal during reconciliation', () async {
    final old = Completer<pb.GetMyEnforcementsResponse>();
    final fresh = Completer<pb.GetMyEnforcementsResponse>();
    var calls = 0;
    final c = AccountStatusCubit(
      repository: ModerationRepository(
        apiClient: ApiClient.withTransport(
          FakeTransport((_, input) async {
            calls++;
            if (calls == 1) {
              return pb.GetMyEnforcementsResponse(enforcements: mine);
            }
            return calls == 2 ? old.future : fresh.future;
          }),
        ),
        gate: ServiceFeatureGate(isEnabled: () => true),
      ),
    );
    addTearDown(c.close);
    await c.load();
    final stale = c.load();
    await pumpEventQueue();
    final updated = posting(active: false)
      ..appealState = pb.AppealState.APPEAL_STATE_PENDING;
    final pending = c.replaced(updated);
    old.complete(pb.GetMyEnforcementsResponse(enforcements: mine));
    await stale;
    expect(c.state.loading, isTrue);
    expect(c.state.hasActive, isFalse);
    fresh.complete(pb.GetMyEnforcementsResponse(enforcements: [updated]));
    await pending;
    expect(c.state.loading, isFalse);
    expect(c.state.enforcements.single, updated);
  });

  test('a lagging list cannot roll a decision back to pending', () async {
    final cubit = AccountStatusCubit(repository: repository());
    addTearDown(cubit.close);
    await cubit.load();
    final pending = posting()
      ..appealState = pb.AppealState.APPEAL_STATE_PENDING;
    await cubit.replaced(pending);
    expect(cubit.state.enforcements.single, pending);
    final finalRow = posting(active: false)
      ..appealState = pb.AppealState.APPEAL_STATE_OVERTURNED;
    mine = [finalRow];
    await cubit.load();
    mine = [pending];
    await cubit.load();
    expect(cubit.state.enforcements.single, finalRow);
  });

  test('own enforcements and the appeal pass with reports off', () async {
    final repo = repository();
    expect(await repo.myEnforcements(), hasLength(1));
    final e = await repo.submitAppeal(
      enforcementId: 'e1',
      text: 'not spam',
      idempotencyKey: '11111111-1111-4111-8111-111111111111',
    );
    expect(e.appealState, pb.AppealState.APPEAL_STATE_PENDING);
  });

  test(
    'AppealCubit reuses its key on retry and makes a new one on edit',
    () async {
      final repo = repository();
      final cubit = AppealCubit(repository: repo, enforcementId: 'e1');
      cubit.textChanged('  not spam  ');
      failAppeal = connect.ConnectException(connect.Code.unavailable, 'down');
      await cubit.submit();
      expect(cubit.state.error, isA<AppException>());
      cubit.textChanged('not spam ');
      await cubit.submit();
      expect(cubit.state.sent, isTrue);
      final sent = requests.whereType<pb.SubmitAppealRequest>().toList();
      expect(sent[0].idempotencyKey, sent[1].idempotencyKey);
      expect(sent[1].text, 'not spam');
      await cubit.close();

      final again = AppealCubit(repository: repo, enforcementId: 'e1');
      again.textChanged('a');
      failAppeal = connect.ConnectException(connect.Code.unavailable, 'down');
      await again.submit();
      again.textChanged('ab');
      await again.submit();
      final keys = requests
          .whereType<pb.SubmitAppealRequest>()
          .skip(2)
          .map((r) => r.idempotencyKey)
          .toList();
      expect(keys[0], isNot(keys[1]));
      await again.close();
    },
  );

  test('AppealCubit refuses empty and over-long text', () {
    final cubit = AppealCubit(repository: repository(), enforcementId: 'e1');
    cubit.textChanged('   ');
    expect(cubit.state.canSubmit, isFalse);
    cubit.textChanged('🙂' * (kMaxAppealCodePoints + 1));
    expect(cubit.state.canSubmit, isFalse);
    cubit.textChanged('🙂' * kMaxAppealCodePoints);
    expect(cubit.state.canSubmit, isTrue);
  });

  test('appeal errors never show the server text', () {
    expect(
      appealErrorMessage(
        const ModerationConflictException('raw', ModerationConflict.state),
      ),
      contains('already appealed'),
    );
    expect(appealErrorMessage(const NotFoundException('raw')), isNot('raw'));
  });

  Future<void> pumpScreen(
    WidgetTester tester,
    ModerationRepository repo,
  ) async {
    await tester.pumpWidget(
      RepositoryProvider.value(
        value: repo,
        child: MaterialApp(
          theme: appLightTheme,
          home: AccountStatusScreen(now: () => DateTime.utc(2026, 12, 3)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('lists the decision, appeals it, and shows the new state', (
    tester,
  ) async {
    final repo = repository();
    await pumpScreen(tester, repo);
    expect(find.text('Posting restricted'), findsOneWidget);
    expect(find.text('Rule: Spam links'), findsOneWidget);
    expect(find.textContaining('Some features are limited'), findsOneWidget);
    await tester.tap(find.text('Appeal'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('appeal-text')),
      'These were my own links',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('appeal-send')));
    await tester.pumpAndSettle();
    expect(find.text('Appeal under review'), findsOneWidget);
    expect(find.text('Appeal'), findsNothing);
    expect(find.text('Appeal sent'), findsOneWidget);
  });

  testWidgets('no decisions: good standing, nothing to appeal', (tester) async {
    mine = [];
    await pumpScreen(tester, repository());
    expect(find.textContaining('good standing'), findsOneWidget);
    expect(find.text('Appeal'), findsNothing);
  });

  testWidgets('an ended decision says so', (tester) async {
    mine = [posting(active: false)];
    await pumpScreen(tester, repository());
    expect(find.text('Ended'), findsWidgets);
    expect(find.textContaining('good standing'), findsOneWidget);
  });
}
