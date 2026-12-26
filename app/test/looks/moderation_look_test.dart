import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/feature_flags/service_feature_gate.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/moderation/data/moderation_repository.dart';
import 'package:dzeroth/features/moderation/presentation/account_status_screen.dart';
import 'package:dzeroth/features/moderation/presentation/post_mod_log_sheet.dart';
import 'package:dzeroth/features/moderation/presentation/report_sheet.dart';
import 'package:dzeroth/gen/dzeroth/moderation/v1/challenges.pb.dart'
    as challenges;
import 'package:dzeroth/gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart'
    show ContentLabel;
import 'package:dzeroth/shared/widgets/primitives/overlays/app_sheet.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../support/fakes/fake_transport.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/settings_tablet_rig.dart';

// How Account status, an appeal, a report and a post's log look.

void main() {
  setUpAll(loadScreenFonts);

  const path = '/settings/account-status';
  final now = DateTime(2026, 12, 23, 9, 30);
  Timestamp on(int month, int day) =>
      Timestamp.fromDateTime(DateTime(2026, month, day, 12));

  List<pb.Enforcement> limited() => [
    pb.Enforcement(
      enforcementId: 'a',
      kind: pb.EnforcementKind.ENFORCEMENT_KIND_RESTRICT_MESSAGING,
      ruleCode: 'SPAM',
      message: 'You sent the same message to many people in a short time.',
      createdAt: on(12, 23),
      expiresAt: on(12, 26),
      active: true,
      appealState: pb.AppealState.APPEAL_STATE_NONE,
    ),
    pb.Enforcement(
      enforcementId: 'b',
      kind: pb.EnforcementKind.ENFORCEMENT_KIND_RESTRICT_POSTING,
      ruleCode: 'HARASSMENT',
      createdAt: on(11, 1),
      expiresAt: on(11, 8),
      appealState: pb.AppealState.APPEAL_STATE_OVERTURNED,
      appealDecidedAt: on(11, 4),
    ),
    pb.Enforcement(
      enforcementId: 'c',
      kind: pb.EnforcementKind.ENFORCEMENT_KIND_WARN,
      ruleCode: 'LABEL_AI_PHOTOS',
      message: 'Please label photos made with AI.',
      createdAt: on(8, 12),
      targetType: pb.ReportTargetType.REPORT_TARGET_TYPE_POST,
      appealState: pb.AppealState.APPEAL_STATE_NONE,
    ),
  ];

  Future<void> open(
    WidgetTester tester,
    ScreenLook look, {
    List<pb.Enforcement>? decisions,
  }) => SettingsTabletRig().pump(
    tester,
    location: path,
    width: look.width,
    height: look.height,
    brightness: look.brightness,
    textScale: look.textScale,
    flags: kSettingsTabletFlags,
    leaves: {path: AccountStatusScreen(now: () => now)},
    providers: [
      RepositoryProvider<ModerationRepository>.value(
        value: ModerationRepository(
          apiClient: ApiClient.withTransport(
            FakeTransport(
              (_, input) async => pb.GetMyEnforcementsResponse(
                enforcements: decisions ?? limited(),
              ),
            ),
          ),
          gate: ServiceFeatureGate(isEnabled: () => true),
        ),
      ),
    ],
  );

  Future<void> report(WidgetTester tester, ScreenLook look) async {
    await open(tester, look, decisions: const []);
    final context = tester.element(find.byType(AccountStatusScreen));
    context.read<UnexpectedErrorReporter>();
    showReportSheet(
      context,
      targetType: pb.ReportTargetType.REPORT_TARGET_TYPE_POST,
      targetId: '1',
      subject: "@ananya's post",
    ).ignore();
    await tester.pumpAndSettle();
  }

  Future<void> log(WidgetTester tester, ScreenLook look) async {
    await open(tester, look, decisions: const []);
    final day = DateTime(2026, 12, 21);
    challenges.ModLogEntry step(
      challenges.ModLogKind kind,
      Duration after, {
      ContentLabel? label,
      bool changed = false,
      challenges.ModLogDecider? by,
      int uphold = 0,
      int reject = 0,
      String text = '',
    }) => challenges.ModLogEntry(
      kind: kind,
      label: label,
      labelChanged: changed,
      decidedBy: by,
      upholdVotes: uphold,
      rejectVotes: reject,
      text: text,
      createdAt: Timestamp.fromDateTime(day.add(after)),
    );
    showAppSheet<void>(
      context: tester.element(find.byType(AccountStatusScreen)),
      semanticLabel: kPostLogTitle,
      tabletDialogMaxWidth: AppSize.sheetDialog,
      builder: (_) => PostLogSheet(
        now: () => now,
        load: () async => challenges.GetPostModLogResponse(
          entries: [
            step(
              challenges.ModLogKind.MOD_LOG_KIND_CHALLENGE_RESOLVED,
              const Duration(days: 1, hours: 10, minutes: 20),
              label: ContentLabel.CONTENT_LABEL_FACT,
              changed: true,
              by: challenges.ModLogDecider.MOD_LOG_DECIDER_MODERATOR,
            ),
            step(
              challenges.ModLogKind.MOD_LOG_KIND_AUTHOR_REPLIED,
              const Duration(hours: 16, minutes: 5),
              text: 'The venue put up a notice. The link is in the post.',
            ),
            step(
              challenges.ModLogKind.MOD_LOG_KIND_CHALLENGE_OPENED,
              const Duration(hours: 14, minutes: 40),
              label: ContentLabel.CONTENT_LABEL_FACT,
            ),
            step(
              challenges.ModLogKind.MOD_LOG_KIND_CHALLENGE_RESOLVED,
              const Duration(hours: 9, minutes: 10),
              label: ContentLabel.CONTENT_LABEL_RUMOR,
              changed: true,
              by: challenges.ModLogDecider.MOD_LOG_DECIDER_READERS,
              uphold: 4,
              reject: 1,
            ),
          ],
        ),
      ),
    ).ignore();
    await tester.pumpAndSettle();
  }

  const looks = [...kScreenLooks, kPhoneLargeText];
  pictureScreen('post_log', log, looks: looks);
  pictureScreen('account_status', open, looks: looks);
  pictureScreen(
    'account_status_good',
    (tester, look) => open(tester, look, decisions: const []),
    looks: const [kPhoneLight],
  );
  pictureScreen('account_status_past', (tester, look) async {
    await open(tester, look);
    await tester.ensureVisible(find.text('Warning about a post'));
    await tester.tap(find.text('Warning about a post'));
    await tester.pumpAndSettle();
  }, looks: const [kPhoneLight, kDesktopDark]);
  pictureScreen('appeal', (tester, look) async {
    await open(tester, look);
    await Scrollable.ensureVisible(
      tester.element(find.text('Appeal')),
      alignment: .5,
    );
    await tester.pump();
    await tester.tap(find.text('Appeal'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('field-What did we get wrong?')),
      'I sent the same invite to eight people who asked for it after the '
      'study hour. They can confirm.',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  }, looks: looks);
  pictureScreen('report', (tester, look) async {
    await report(tester, look);
    await tester.tap(find.text('Spam'));
    await tester.pumpAndSettle();
  }, looks: looks);
  pictureScreen('report_more', (tester, look) async {
    await report(tester, look);
    await tester.tap(find.text('Something else'));
    await tester.pumpAndSettle();
  }, looks: const [kPhoneLight]);
}
