import 'dart:typed_data';

import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/moderation/data/moderation_repository.dart';
import 'package:dzeroth/features/moderation/domain/report_rules.dart';
import 'package:dzeroth/features/moderation/presentation/report_sheet.dart';
import 'package:dzeroth/gen/dzeroth/moderation/v1/moderation.pbenum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';

class MockModerationRepository extends Mock implements ModerationRepository {}

void main() {
  late MockModerationRepository repo;
  ReportOutcome? outcome;

  setUpAll(() {
    registerFallbackValue(ReportTargetType.REPORT_TARGET_TYPE_POST);
    registerFallbackValue(ReportReason.REPORT_REASON_SPAM);
  });

  setUp(() {
    repo = MockModerationRepository();
    outcome = null;
  });

  void stubReport(Future<ReportReceipt> Function() answer) {
    when(
      () => repo.report(
        idempotencyKey: any(named: 'idempotencyKey'),
        targetType: any(named: 'targetType'),
        targetId: any(named: 'targetId'),
        reason: any(named: 'reason'),
        note: any(named: 'note'),
      ),
    ).thenAnswer((_) => answer());
  }

  Future<void> openSheet(
    WidgetTester tester, {
    String? blockLabel,
    String? detail,
  }) async {
    // Tall enough for the whole form (Send is below the reasons).
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepositoryProvider<ModerationRepository>.value(
        value: repo,
        child: RepositoryProvider<UnexpectedErrorReporter>.value(
          value: (e, s) {},
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () async {
                      outcome = await showReportSheet(
                        context,
                        targetType: ReportTargetType.REPORT_TARGET_TYPE_POST,
                        targetId: '1234567890123456789',
                        subject: "@alice's post",
                        blockLabel: blockLabel,
                        detail: detail,
                      );
                    },
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder sendButton() => find.widgetWithText(AppPillButton, 'Send report');

  Finder ring(ReportReason reason) => find.descendant(
    of: find.byKey(ValueKey('report-reason-${reason.value}')),
    matching: find.byWidgetPredicate((w) => w is SettingsRing && w.chosen),
  );

  testWidgets('one question and six reasons; Send waits for one', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await openSheet(tester);

    expect(find.text('Why are you reporting this?'), findsOneWidget);
    // Whose post it is, for someone who cannot see the page behind.
    expect(find.bySemanticsLabel("Report @alice's post"), findsOneWidget);
    for (final reason in kReportReasons) {
      expect(find.text(reportReasonLabel(reason)), findsOneWidget);
    }
    expect(find.text('A scam or phishing'), findsNothing);
    expect(tester.widget<AppPillButton>(sendButton()).onPressed, isNull);

    await tester.tap(find.text('Spam'));
    await tester.pump();

    expect(tester.widget<AppPillButton>(sendButton()).onPressed, isNotNull);
    expect(ring(ReportReason.REPORT_REASON_SPAM), findsOneWidget);
    handle.dispose();
  });

  testWidgets('"Something else" can be sent, or made exact', (tester) async {
    stubReport(
      () async => const ReportReceipt(reportId: 'r', alreadyReported: false),
    );
    await openSheet(tester);
    await tester.tap(find.text('Something else'));
    await tester.pump();

    expect(tester.widget<AppPillButton>(sendButton()).onPressed, isNotNull);
    expect(find.byKey(const ValueKey('report-other-note')), findsOneWidget);
    for (final reason in kOtherReportReasons) {
      expect(find.text(reportReasonLabel(reason)), findsOneWidget);
    }

    await tester.tap(find.text('Harm to a child'));
    await tester.pump();
    // Still open, both marked; the hint about polls belongs to neither.
    expect(ring(ReportReason.REPORT_REASON_OTHER), findsOneWidget);
    expect(ring(ReportReason.REPORT_REASON_CHILD_SAFETY), findsOneWidget);
    expect(find.byKey(const ValueKey('report-other-note')), findsNothing);

    await tester.tap(sendButton());
    await tester.pumpAndSettle();
    final sent = verify(
      () => repo.report(
        idempotencyKey: any(named: 'idempotencyKey'),
        targetType: any(named: 'targetType'),
        targetId: any(named: 'targetId'),
        reason: captureAny(named: 'reason'),
        note: any(named: 'note'),
      ),
    ).captured;
    expect(sent.single, ReportReason.REPORT_REASON_CHILD_SAFETY);
  });

  test('every reason the server knows can be chosen, once', () {
    expect(
      [...kReportReasons, ...kOtherReportReasons]
        ..sort((a, b) => a.value.compareTo(b.value)),
      ReportReason.values.where(
        (r) => r != ReportReason.REPORT_REASON_UNSPECIFIED,
      ),
    );
  });

  testWidgets('an optional detail sentence follows the note (W7-18)', (
    tester,
  ) async {
    await openSheet(tester, detail: 'Only this message is shared.');

    expect(
      find.text(
        'Reports are private. We review them within 48 hours. Only this '
        'message is shared.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('without a detail the note stands alone', (tester) async {
    await openSheet(tester);

    expect(
      find.text('Reports are private. We review them within 48 hours.'),
      findsOneWidget,
    );
  });

  testWidgets('the details are counted near the limit, and not sent past it', (
    tester,
  ) async {
    await openSheet(tester);
    await tester.tap(find.text('Spam'));
    await tester.pump();
    final field = find.byKey(const ValueKey('field-Add details'));

    await tester.enterText(field, 'abc');
    await tester.pump();
    expect(find.textContaining('/ 500'), findsNothing);

    await tester.enterText(field, 'a' * 450);
    await tester.pump();
    expect(find.text('450 / 500'), findsOneWidget);

    await tester.enterText(field, 'a' * 501);
    await tester.pump();
    expect(find.text('501 / 500'), findsOneWidget);
    expect(tester.widget<AppPillButton>(sendButton()).onPressed, isNull);
  });

  testWidgets('a failure shows friendly inline text and keeps the sheet', (
    tester,
  ) async {
    stubReport(() async => throw const NetworkException('raw socket text'));
    await openSheet(tester);
    await tester.tap(find.text('Spam'));
    await tester.pump();

    await tester.tap(sendButton());
    await tester.pumpAndSettle();

    expect(find.textContaining('raw socket text'), findsNothing);
    expect(find.textContaining('Your report was not sent'), findsOneWidget);
    expect(sendButton(), findsOneWidget);
  });

  testWidgets('a note the server rejects says so in plain words', (
    tester,
  ) async {
    stubReport(
      () async => throw const ValidationException('bad', field: 'note'),
    );
    await openSheet(tester);
    await tester.tap(find.text('Spam'));
    await tester.pump();

    await tester.tap(sendButton());
    await tester.pumpAndSettle();

    expect(find.textContaining("details can't be sent"), findsOneWidget);
  });

  testWidgets('success shows the confirmation; Done closes with sent', (
    tester,
  ) async {
    stubReport(
      () async => const ReportReceipt(reportId: 'r', alreadyReported: false),
    );
    await openSheet(tester);
    await tester.tap(find.text('Spam'));
    await tester.pump();

    await tester.tap(sendButton());
    await tester.pumpAndSettle();

    expect(find.text('Thanks for reporting'), findsOneWidget);
    expect(find.textContaining('Block @'), findsNothing);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(outcome, ReportOutcome.sent);
  });

  testWidgets('already reported says so', (tester) async {
    stubReport(
      () async => const ReportReceipt(reportId: 'r', alreadyReported: true),
    );
    await openSheet(tester);
    await tester.tap(find.text('Spam'));
    await tester.pump();

    await tester.tap(sendButton());
    await tester.pumpAndSettle();

    expect(find.text("You've already reported this"), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(outcome, ReportOutcome.alreadyReported);
  });

  testWidgets('swiping the sheet away after "already reported" says so too', (
    tester,
  ) async {
    stubReport(
      () async => const ReportReceipt(reportId: 'r', alreadyReported: true),
    );
    await openSheet(tester);
    await tester.tap(find.text('Spam'));
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(outcome, ReportOutcome.alreadyReported);
  });

  testWidgets('the block follow-up still closes with blockRequested when it '
      'was already reported', (tester) async {
    stubReport(
      () async => const ReportReceipt(reportId: 'r', alreadyReported: true),
    );
    await openSheet(tester, blockLabel: 'Block @alice');
    await tester.tap(find.text('Spam'));
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Block @alice'));
    await tester.pumpAndSettle();

    expect(outcome, ReportOutcome.blockRequested);
  });

  testWidgets('the block follow-up closes with blockRequested', (tester) async {
    stubReport(
      () async => const ReportReceipt(reportId: 'r', alreadyReported: false),
    );
    await openSheet(tester, blockLabel: 'Block @alice');
    await tester.tap(find.text('Spam'));
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Block @alice'));
    await tester.pumpAndSettle();

    expect(outcome, ReportOutcome.blockRequested);
  });

  testWidgets('swiping the sheet away after it was sent still reports sent', (
    tester,
  ) async {
    stubReport(
      () async => const ReportReceipt(reportId: 'r', alreadyReported: false),
    );
    await openSheet(tester);
    await tester.tap(find.text('Spam'));
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pumpAndSettle();

    // Tap the scrim: a dismissal, not a button.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(outcome, ReportOutcome.sent);
  });

  testWidgets('the payload reaches the cubit', (tester) async {
    when(
      () => repo.report(
        idempotencyKey: any(named: 'idempotencyKey'),
        targetType: any(named: 'targetType'),
        targetId: any(named: 'targetId'),
        reason: any(named: 'reason'),
        note: any(named: 'note'),
        messagePayload: any(named: 'messagePayload'),
      ),
    ).thenAnswer(
      (_) async => const ReportReceipt(reportId: 'r', alreadyReported: false),
    );
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepositoryProvider<ModerationRepository>.value(
        value: repo,
        child: RepositoryProvider<UnexpectedErrorReporter>.value(
          value: (e, s) {},
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => showReportSheet(
                  context,
                  targetType: ReportTargetType.REPORT_TARGET_TYPE_MESSAGE,
                  targetId: 'c:m',
                  subject: 'this message',
                  messagePayload: Uint8List.fromList([9, 8]),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spam'));
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pumpAndSettle();

    verify(
      () => repo.report(
        idempotencyKey: any(named: 'idempotencyKey'),
        targetType: ReportTargetType.REPORT_TARGET_TYPE_MESSAGE,
        targetId: 'c:m',
        reason: ReportReason.REPORT_REASON_SPAM,
        note: '',
        messagePayload: Uint8List.fromList([9, 8]),
      ),
    ).called(1);
  });

  testWidgets('dismissing before sending is cancelled', (tester) async {
    await openSheet(tester);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(outcome, ReportOutcome.cancelled);
  });
}
