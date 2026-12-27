import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/session/user_ids.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../../shared/format/calendar_day.dart';
import '../../../../shared/widgets/primitives/buttons/app_focus_edge.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_badge.dart';
import '../../../../shared/widgets/primitives/display/app_note.dart';
import '../../../../shared/widgets/primitives/feedback/app_loading_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../domain/case_decision.dart';
import '../../domain/community_rules.dart';
import '../../domain/report_rules.dart';
import '../../../../shared/widgets/primitives/buttons/app_more_button.dart';
import 'case_decision_form.dart';
import 'case_evidence.dart';
import 'case_records_sheet.dart';
import 'console_copy.dart';
import 'console_cubits.dart';
import 'console_widgets.dart';

/// One case for a moderator: what was said, why it was reported and what was
/// decided about the account before, with the decision beside it where both
/// fit and in a sheet elsewhere. Drives a [CaseDetailCubit] provided above it.
class CaseDetailView extends StatefulWidget {
  const CaseDetailView({super.key, required this.now, this.onBack});

  final DateTime Function() now;

  /// The way back on a page of its own; null beside the queue.
  final VoidCallback? onBack;

  /// From this width the decision stands beside the evidence.
  static const double besideFrom = 560;
  static const double decisionWidth = 276;

  @override
  State<CaseDetailView> createState() => _CaseDetailViewState();
}

class _CaseDetailViewState extends State<CaseDetailView> {
  /// The claim runs out while the page is open.
  late final Timer _clock = Timer.periodic(
    const Duration(seconds: 30),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _clock;
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  void _tell(BuildContext context, CaseDetailState state) {
    final error = state.error;
    final text = state.notice == CaseNotice.halfDecided
        ? 'The person was acted on, but the case is still open. Apply the '
              'decision again.'
        : error != null && state.detail != null
        ? consoleErrorMessage(error)
        : switch (state.notice) {
            CaseNotice.claimed => 'Case claimed for 15 minutes',
            CaseNotice.released => 'Case released',
            CaseNotice.decided => 'Decision applied',
            _ => null,
          };
    if (text != null) showAppSnack(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final me = context.select((OnboardingBloc b) => b.state.myUserId);
    return BlocConsumer<CaseDetailCubit, CaseDetailState>(
      listenWhen: (a, b) =>
          (b.notice != null && a.notice != b.notice) ||
          (b.error != null && !identical(a.error, b.error)),
      listener: _tell,
      builder: (context, state) {
        final detail = state.detail;
        final c = detail?.case_1;
        final now = widget.now();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppBackHeader(
              title: c == null ? 'Case' : caseTitle(c),
              subtitle: c == null
                  ? null
                  : [
                      targetTypeLabel(c.targetType),
                      if (caseAge(c, now) case final age when age.isNotEmpty)
                        age,
                    ].join(', '),
              showBack: widget.onBack != null,
              onBack: widget.onBack,
              actions: [
                if (detail != null)
                  AppMoreButton(
                    tooltip: 'Case options',
                    onSelected: (choice) => _option(context, detail, choice),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'reports',
                        child: AppFocusEdge(
                          outset: AppFocusEdge.aroundText,
                          child: Text('Reports'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'audit',
                        child: AppFocusEdge(
                          outset: AppFocusEdge.aroundText,
                          child: Text('Audit trail'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'copy',
                        child: AppFocusEdge(
                          outset: AppFocusEdge.aroundText,
                          child: Text('Copy case ID'),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            Expanded(
              child: detail == null
                  ? state.loading
                        ? const AppLoadingView(label: 'Loading the case')
                        : AppErrorView(
                            error: state.error!,
                            onRetry: context.read<CaseDetailCubit>().load,
                          )
                  : _body(detail, state, me, now),
            ),
          ],
        );
      },
    );
  }

  Future<void> _option(
    BuildContext context,
    pb.GetCaseResponse detail,
    String choice,
  ) async {
    switch (choice) {
      case 'reports':
        await showCaseReportsSheet(context, detail);
      case 'audit':
        await showCaseAuditSheet(context, detail);
      default:
        await Clipboard.setData(ClipboardData(text: detail.case_1.caseId));
        if (context.mounted) showAppSnack(context, 'Case ID copied');
    }
  }

  Widget _body(
    pb.GetCaseResponse detail,
    CaseDetailState state,
    String? me,
    DateTime now,
  ) {
    final c = detail.case_1;
    final claim = _Claim.of(c, me: me, now: now);
    return LayoutBuilder(
      builder: (context, box) {
        final beside =
            claim.canDecide && box.maxWidth >= CaseDetailView.besideFrom;
        final file = _File(detail: detail, claim: claim, now: now);
        final cubit = context.read<CaseDetailCubit>();
        if (beside) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: file),
              VerticalDivider(width: 1, color: context.appColors.hairline),
              SizedBox(
                width: CaseDetailView.decisionWidth,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: CaseDecisionForm(key: ValueKey(c.caseId)),
                ),
              ),
            ],
          );
        }
        final actions = [
          if (claim.canDecide) ...[
            AppPillButton(
              key: const ValueKey('case-release'),
              label: 'Release',
              variant: AppButtonVariant.outline,
              size: AppButtonSize.large,
              onPressed: state.busy ? null : cubit.release,
            ),
            Expanded(
              child: AppPillButton(
                key: const ValueKey('case-decide'),
                label: 'Decide',
                size: AppButtonSize.large,
                busy: state.busy,
                onPressed: () => showDecisionSheet(context),
              ),
            ),
          ] else if (claim.canClaim)
            Expanded(
              child: AppPillButton(
                key: const ValueKey('case-claim'),
                label: 'Claim case',
                size: AppButtonSize.large,
                busy: state.busy,
                onPressed: cubit.claim,
              ),
            ),
        ];
        if (actions.isEmpty) return file;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: file),
            Divider(height: 1, color: context.appColors.hairline),
            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.smd,
                AppSpacing.md,
                12 + MediaQuery.paddingOf(context).bottom,
              ),
              child: Row(spacing: 10, children: actions),
            ),
          ],
        );
      },
    );
  }
}

/// Who holds the case, and what the caller may do with it.
class _Claim {
  const _Claim(this.text, {this.canClaim = false, this.canDecide = false});

  factory _Claim.of(
    pb.ModerationCase c, {
    required String? me,
    required DateTime now,
  }) {
    final open =
        c.state == pb.CaseState.CASE_STATE_PENDING ||
        c.state == pb.CaseState.CASE_STATE_IN_REVIEW;
    if (!open) return const _Claim(null);
    final left =
        c.state == pb.CaseState.CASE_STATE_IN_REVIEW && c.hasClaimExpiresAt()
        ? c.claimExpiresAt.toDateTime().difference(now)
        : Duration.zero;
    if (left <= Duration.zero) return const _Claim(null, canClaim: true);
    final time = '${(left.inSeconds / 60).ceil()} min left';
    return me != null && c.claimedBy == me
        ? _Claim('Claimed by you, $time', canDecide: true)
        : _Claim('Claimed by another moderator, $time');
  }

  /// Null while nobody holds it.
  final String? text;
  final bool canClaim;
  final bool canDecide;
}

/// The case file: its marks, the evidence, the reasons and the account's
/// earlier decisions.
class _File extends StatelessWidget {
  const _File({required this.detail, required this.claim, required this.now});

  final pb.GetCaseResponse detail;
  final _Claim claim;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = detail.case_1;
    final reasons = caseReasons(c);
    final most = reasons.firstOrNull?.count ?? 1;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md +
            (claim.canClaim || claim.canDecide
                ? 0
                : MediaQuery.paddingOf(context).bottom),
      ),
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            SeverityBadge(severity: c.severity),
            if (claim.text case final text?)
              AppTintBadge(
                label: text,
                icon: DzIcons.clock,
                tone: claim.canDecide
                    ? AppTintTone.accent
                    : AppTintTone.neutral,
              ),
            if (c.hasResolvedAt())
              AppTintBadge(
                label: [
                  caseStateLabel(c.state),
                  formatDayNear(c.resolvedAt.toDateTime(), now),
                ].join(', '),
                tone: AppTintTone.neutral,
              ),
            if (c.preservationHold)
              const AppTintBadge(
                label: 'Kept as evidence',
                icon: DzIcons.lock,
                tone: AppTintTone.neutral,
              ),
            for (final flag in c.linkFlags)
              AppTintBadge(
                label: linkFlagLabel(flag),
                tone: AppTintTone.warning,
              ),
          ],
        ),
        if (c.preservationHold)
          const Padding(
            padding: EdgeInsets.only(top: AppSpacing.smd),
            child: AppNote(
              'Nothing of this case expires. Only an admin can release it '
              '(opsctl reports release-hold).',
              icon: DzIcons.lock,
            ),
          ),
        if (detail.hasEvidence())
          ConsoleSection(
            title: 'What was said',
            children: [CaseEvidenceCard(detail.evidence, target: c)],
          ),
        ConsoleSection(
          title: 'Why it was reported',
          children: [
            for (final r in reasons)
              _ReasonBar(
                label: reportReasonLabel(r.reason),
                count: r.count,
                most: most,
              ),
          ],
        ),
        ConsoleSection(
          title: 'This account before',
          children: [
            if (detail.accountHistory.isEmpty)
              Text(
                'No earlier decisions.',
                style: Theme.of(context).textTheme.bodyMedium,
              )
            else
              SettingsCard(
                rows: [for (final h in detail.accountHistory) _historyRow(h)],
              ),
          ],
        ),
      ],
    );
  }

  Widget _historyRow(pb.AccountHistoryEntry h) {
    final dismissed =
        h.enforcementKind == pb.EnforcementKind.ENFORCEMENT_KIND_UNSPECIFIED;
    final rule = ruleCodeLabel(h.ruleCode).toLowerCase();
    return SettingsRow(
      icon: dismissed ? DzIcons.check : DzIcons.info,
      title: dismissed
          ? 'Report dismissed'
          : [
              switch (h.enforcementKind) {
                pb.EnforcementKind.ENFORCEMENT_KIND_WARN => 'Warning',
                pb.EnforcementKind.ENFORCEMENT_KIND_BAN => 'Banned',
                final kind => measureLabel(kind),
              },
              if (rule.isNotEmpty) rule,
            ].join(', '),
      subtitle: [
        if (h.hasDecidedAt()) formatDayNear(h.decidedAt.toDateTime(), now),
        if (h.decidedByYou)
          'by you'
        else if (!dismissed)
          'by another moderator',
        if (h.appealState == pb.AppealState.APPEAL_STATE_OVERTURNED)
          'overturned on appeal',
      ].join(', '),
    );
  }
}

/// How many gave one reason, as a bar against the reason most gave.
class _ReasonBar extends StatelessWidget {
  const _ReasonBar({
    required this.label,
    required this.count,
    required this.most,
  });

  final String label;
  final int count;
  final int most;

  static const double _labelWidth = 116;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final below = MediaQuery.textScalerOf(context).scale(1) >= 1.3;
    final words = Text(label, style: theme.textTheme.bodyMedium);
    final bar = Expanded(
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: FractionallySizedBox(
          widthFactor: (count / most).clamp(.02, 1).toDouble(),
          child: Container(
            height: 10,
            decoration: BoxDecoration(
              color: context.appColors.accentText,
              borderRadius: const BorderRadiusDirectional.horizontal(
                end: Radius.circular(5),
              ),
            ),
          ),
        ),
      ),
    );
    final number = Text(
      '$count',
      style: theme.textTheme.bodyMedium?.copyWith(
        fontWeight: AppTypeTokens.weightDisplay,
      ),
    );
    return Semantics(
      label: '$label, $count',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: below
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  words,
                  Row(spacing: 12, children: [bar, number]),
                ],
              )
            : Row(
                spacing: 12,
                children: [
                  SizedBox(width: _labelWidth, child: words),
                  bar,
                  number,
                ],
              ),
      ),
    );
  }
}
