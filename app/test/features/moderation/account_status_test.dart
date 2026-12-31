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
    expect(c.state.active, isEmpty);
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

  testWidgets('one limit: what, why and until when; the appeal in place', (
    tester,
  ) async {
    mine = [posting()..message = 'You posted the same link in 40 replies.'];
    await pumpScreen(tester, repository());
    expect(find.text('One feature is limited'), findsOneWidget);
    expect(find.text('Active now'), findsOneWidget);
    expect(find.text("You can't post"), findsOneWidget);
    expect(find.text('Until Dec 8'), findsOneWidget);
    expect(
      find.text('You posted the same link in 40 replies.'),
      findsOneWidget,
    );
    expect(find.text('Rule: Spam links. Decided Dec 1'), findsOneWidget);
    expect(find.text('Read the rule'), findsOneWidget);
    expect(find.text('Past decisions'), findsNothing);

    await tester.tap(find.text('Appeal'));
    await tester.pumpAndSettle();
    // The decision stays in view above the box.
    expect(find.text('Appeal this decision'), findsOneWidget);
    expect(find.text('Rule: Spam links. Until Dec 8'), findsOneWidget);
    expect(find.text('0 / 500'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('field-What did we get wrong?')),
      'These were my own links',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('appeal-send')));
    await tester.pumpAndSettle();
    expect(find.text('Appeal under review'), findsOneWidget);
    expect(find.text('Appeal'), findsNothing);
    expect(find.text('Appeal sent'), findsOneWidget);
  });

  for (final (label, size) in const [
    ('a phone sheet', Size(390, 844)),
    ('a tablet dialog', Size(900, 1000)),
  ]) {
    testWidgets('$label: a written appeal is not dropped by a stray tap', (
      tester,
    ) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      mine = [posting()];
      await pumpScreen(tester, repository());
      final box = find.byKey(const ValueKey('field-What did we get wrong?'));

      // Nothing written: it just closes.
      await tester.tap(find.text('Appeal'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();
      expect(box, findsNothing);

      await tester.tap(find.text('Appeal'));
      await tester.pumpAndSettle();
      await tester.enterText(box, 'These were my own links');
      await tester.pump();
      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();
      expect(find.text('Discard your appeal?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('These were my own links'), findsOneWidget);
      // A drag cannot ask, so it does not close the form.
      await tester.fling(
        find.text('Appeal this decision'),
        const Offset(0, 400),
        2000,
      );
      await tester.pumpAndSettle();
      expect(find.text('These were my own links'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(box, findsNothing);
      expect(find.text('Appeal'), findsOneWidget);
    });
  }

  testWidgets('two limits are counted; a suspension speaks for itself', (
    tester,
  ) async {
    final messaging = posting()
      ..enforcementId = 'e2'
      ..kind = pb.EnforcementKind.ENFORCEMENT_KIND_RESTRICT_MESSAGING;
    mine = [posting(), messaging];
    await pumpScreen(tester, repository());
    expect(find.text('2 features are limited'), findsOneWidget);
    expect(find.text("You can't send messages"), findsOneWidget);

    mine = [
      posting()..kind = pb.EnforcementKind.ENFORCEMENT_KIND_SUSPEND_TEMPORARY,
    ];
    await tester.pumpWidget(const SizedBox());
    await pumpScreen(tester, repository());
    expect(find.text('Your account is suspended'), findsNWidgets(2));
    expect(find.textContaining('delete your account'), findsWidgets);
    expect(find.text('One feature is limited'), findsNothing);
  });

  testWidgets('no decisions: good standing, nothing to appeal', (tester) async {
    mine = [];
    await pumpScreen(tester, repository());
    expect(find.text('Your account is in good standing'), findsOneWidget);
    expect(find.text('Appeal'), findsNothing);
    expect(find.text('Active now'), findsNothing);
    expect(find.text('Past decisions'), findsNothing);
  });

  testWidgets('a warning restricts nothing, opens from its row and can be '
      'appealed there', (tester) async {
    mine = [
      posting(active: false)
        ..kind = pb.EnforcementKind.ENFORCEMENT_KIND_WARN
        ..targetType = pb.ReportTargetType.REPORT_TARGET_TYPE_POST
        ..message = 'Please label photos made with AI.'
        ..clearExpiresAt(),
    ];
    await pumpScreen(tester, repository());
    expect(find.text('Your account is in good standing'), findsOneWidget);
    expect(find.text('Warning about a post'), findsOneWidget);
    expect(find.text('Dec 1'), findsOneWidget);
    expect(find.text('Please label photos made with AI.'), findsNothing);

    await tester.tap(find.text('Warning about a post'));
    await tester.pumpAndSettle();
    expect(find.text('Please label photos made with AI.'), findsOneWidget);
    await tester.tap(find.text('Appeal'));
    await tester.pumpAndSettle();
    expect(find.text('Appeal this decision'), findsOneWidget);
  });

  testWidgets('a past decision says how it ended', (tester) async {
    final overturned = posting(active: false)
      ..enforcementId = 'e2'
      ..appealState = pb.AppealState.APPEAL_STATE_OVERTURNED
      ..appealDecidedAt = Timestamp.fromDateTime(DateTime.utc(2026, 12, 2));
    mine = [posting(active: false), overturned];
    await pumpScreen(tester, repository());
    expect(find.text('Posting was paused'), findsNWidgets(2));
    expect(find.text('Ended Dec 8'), findsOneWidget);
    expect(find.text('Your appeal was accepted, Dec 2'), findsOneWidget);

    // Appealed once: nothing more to do with it.
    await tester.tap(find.text('Your appeal was accepted, Dec 2'));
    await tester.pumpAndSettle();
    expect(find.textContaining("You can't"), findsNothing);
    expect(find.text('Appeal'), findsNothing);
    expect(find.text('Close'), findsOneWidget);
  });
}
