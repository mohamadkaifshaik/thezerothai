import 'package:dzeroth/features/moderation/data/moderation_admin_repository.dart';
import 'package:dzeroth/features/moderation/presentation/console/moderation_console_screen.dart';
import 'package:dzeroth/gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../features/moderation/console/fake_admin_server.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/settings_tablet_rig.dart';

// How the moderators' queue, a case and its decision look.

void main() {
  setUpAll(loadScreenFonts);

  const path = '/moderation';
  final now = DateTime(2026, 12, 23, 9, 30);
  Timestamp at(DateTime time) => Timestamp.fromDateTime(time.toUtc());

  pb.ModerationCase about(
    int n,
    pb.ReportTargetType type,
    pb.CaseSeverity severity,
    Duration age,
    Map<pb.ReportReason, int> reasons, {
    List<String> flags = const [],
    pb.CaseState state = pb.CaseState.CASE_STATE_PENDING,
  }) => sampleCase(n, type: type, state: state)
    ..severity = severity
    ..firstReportedAt = at(now.subtract(age))
    ..reporterCount = reasons.values.fold(0, (a, b) => a + b)
    ..reasons.clear()
    ..reasons.addAll([
      for (final MapEntry(:key, :value) in reasons.entries)
        pb.ReasonCount(reason: key, count: value),
    ])
    ..linkFlags.clear()
    ..linkFlags.addAll(flags);

  FakeAdminServer server({bool claimed = false}) {
    final server = FakeAdminServer()
      ..me = 'u-alice'
      ..now = (() => now)
      ..history = [
        pb.AccountHistoryEntry(
          enforcementKind: pb.EnforcementKind.ENFORCEMENT_KIND_WARN,
          ruleCode: 'HARASSMENT',
          decidedAt: at(DateTime(2026, 10, 4)),
          appealState: pb.AppealState.APPEAL_STATE_NONE,
        ),
        pb.AccountHistoryEntry(
          ruleCode: 'NONE',
          decidedAt: at(DateTime(2026, 8, 19)),
        ),
      ]
      ..fields = {
        'author_handle': 'nikb',
        'display_name': 'Nikhil Bose',
        'text': '[Reported reply text]',
        'created_at': '2026-12-23T01:30:00Z',
      }
      ..appeals.addAll([
        for (final id in ['x', 'y'])
          pb.StaffEnforcement(
            enforcement: pb.Enforcement(
              enforcementId: id,
              kind: pb.EnforcementKind.ENFORCEMENT_KIND_RESTRICT_MESSAGING,
              ruleCode: 'SPAM',
              expiresAt: at(DateTime(2026, 12, 26)),
              message: 'You sent the same message to many people.',
            ),
            userId: '1001',
            appealedAt: at(DateTime(2026, 12, 22)),
            appealText: 'They had asked me for it after the study hour.',
          ),
      ]);
    for (final c in [
      about(
        1,
        pb.ReportTargetType.REPORT_TARGET_TYPE_POST,
        pb.CaseSeverity.CASE_SEVERITY_URGENT,
        const Duration(hours: 2),
        {
          pb.ReportReason.REPORT_REASON_HARASSMENT: 4,
          pb.ReportReason.REPORT_REASON_HATE: 1,
          pb.ReportReason.REPORT_REASON_OTHER: 1,
        },
      ),
      about(
        2,
        pb.ReportTargetType.REPORT_TARGET_TYPE_MESSAGE,
        pb.CaseSeverity.CASE_SEVERITY_HIGH,
        const Duration(minutes: 40),
        {pb.ReportReason.REPORT_REASON_SCAM: 1},
        flags: ['CREDENTIAL_BAIT'],
      ),
      about(
        3,
        pb.ReportTargetType.REPORT_TARGET_TYPE_ACCOUNT,
        pb.CaseSeverity.CASE_SEVERITY_NORMAL,
        const Duration(hours: 5),
        {pb.ReportReason.REPORT_REASON_SPAM: 14},
      ),
      about(
        4,
        pb.ReportTargetType.REPORT_TARGET_TYPE_ACCOUNT,
        pb.CaseSeverity.CASE_SEVERITY_NORMAL,
        const Duration(days: 1),
        {pb.ReportReason.REPORT_REASON_IMPERSONATION: 3},
        flags: ['LOOKALIKE'],
      ),
    ]) {
      server.cases[c.caseId] = c;
    }
    return server;
  }

  Future<void> open(
    WidgetTester tester,
    ScreenLook look, {
    bool asCase = false,
  }) async {
    final location = asCase ? '$path/cases/${caseIdOf(1)}' : path;
    await SettingsTabletRig().pump(
      tester,
      location: location,
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      flags: kSettingsTabletFlags,
      leaves: {
        location: asCase
            ? ModerationCaseScreen(caseId: caseIdOf(1), now: () => now)
            : ModerationConsoleScreen(now: () => now),
      },
      providers: [
        RepositoryProvider<ModerationAdminRepository>.value(
          value: ModerationAdminRepository(apiClient: server().client),
        ),
      ],
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  /// The case claimed: beside the queue where it fits, else on its own page.
  Future<void> claimed(WidgetTester tester, ScreenLook look) async {
    final beside = look.width >= 800;
    await open(tester, look, asCase: !beside);
    await tap(tester, beside ? 'next-claim' : 'case-claim');
    await tester.pump(const Duration(seconds: 6)); // the toast goes
    await tester.pumpAndSettle();
  }

  const looks = [...kScreenLooks, kPhoneLargeText];
  pictureScreen('moderation', open, looks: looks);
  pictureScreen('moderation_case', claimed, looks: looks);
  pictureScreen('moderation_decide', (tester, look) async {
    await claimed(tester, look);
    await tap(tester, 'case-decide');
    await tap(tester, 'decision-Remove and warn');
  }, looks: const [kPhoneLight, kPhoneDark, kPhoneLargeText]);
  pictureScreen('moderation_measure', (tester, look) async {
    await claimed(tester, look);
    await tap(tester, 'decision-other');
  }, looks: const [kDesktopDark]);
  pictureScreen('moderation_appeals', (tester, look) async {
    await open(tester, look);
    await tester.tap(find.textContaining('Appeals'));
    await tester.pumpAndSettle();
  }, looks: const [kPhoneLight, kTabletLight]);
}
