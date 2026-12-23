import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/session/user_ids.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../../shared/format/scheduled_time.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_badge.dart';
import '../../../../shared/widgets/primitives/feedback/app_loading_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../domain/enforcement_copy.dart';
import 'console_copy.dart';
import 'console_cubits.dart';
import 'console_dialogs.dart';
import 'console_widgets.dart';

/// One case for a moderator: the target, its signals, the newest evidence,
/// the reports and the audit trail, with the actions its state allows.
/// Drives a [CaseDetailCubit] provided above it.
class CaseDetailView extends StatelessWidget {
  const CaseDetailView({super.key, required this.now});

  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    final me = context.select((OnboardingBloc b) => b.state.myUserId);
    return BlocConsumer<CaseDetailCubit, CaseDetailState>(
      listenWhen: (a, b) =>
          (b.notice != null && a.notice != b.notice) ||
          (b.error != null && !identical(a.error, b.error)),
      listener: (context, state) {
        final error = state.error;
        final text = error != null && state.detail != null
            ? consoleErrorMessage(error)
            : switch (state.notice) {
                CaseNotice.claimed => 'Case claimed for 15 minutes',
                CaseNotice.released => 'Case released',
                CaseNotice.resolved => 'Case resolved',
                CaseNotice.enforced => 'Enforcement recorded',
                null => null,
              };
        if (text == null) return;
        showAppSnack(context, text);
      },
      builder: (context, state) {
        final detail = state.detail;
        if (detail == null) {
          if (state.loading) {
            return const AppLoadingView(label: 'Loading the case');
          }
          return AppErrorView(
            error: state.error!,
            onRetry: context.read<CaseDetailCubit>().load,
          );
        }
        return _Body(detail: detail, state: state, me: me, now: now());
      },
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.detail,
    required this.state,
    required this.me,
    required this.now,
  });

  final pb.GetCaseResponse detail;
  final CaseDetailState state;
  final String? me;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final c = detail.case_1;
    final claimLive =
        c.state == pb.CaseState.CASE_STATE_IN_REVIEW &&
        c.hasClaimExpiresAt() &&
        c.claimExpiresAt.toDateTime().isAfter(now);
    final mine = claimLive && me != null && c.claimedBy == me;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        Row(
          children: [
            SeverityBadge(severity: c.severity),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                '${targetTypeLabel(c.targetType)} · '
                '${caseStateLabel(c.state)}',
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (state.loading || state.busy) const AppSpinner(),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        SelectableText('Target ${c.targetId}', style: muted),
        Text(
          '${c.reporterCount} reporter${c.reporterCount == 1 ? '' : 's'} '
          '(weighted ${c.weightedReporters.toStringAsFixed(1)}) · '
          'version ${c.version}',
          style: muted,
        ),
        if (claimLive)
          Text(
            mine
                ? 'Claimed by you until '
                      '${formatScheduledClock(c.claimExpiresAt.toDateTime())}'
                : 'Claimed by another moderator until '
                      '${formatScheduledClock(c.claimExpiresAt.toDateTime())}',
            style: muted,
          ),
        if (c.hasResolvedAt() && c.ruleCode.isNotEmpty)
          Text(
            'Resolved ${formatScheduledTime(c.resolvedAt.toDateTime())} · '
            '${ruleCodeLabel(c.ruleCode)}',
            style: muted,
          ),
        if (c.preservationHold)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: _Banner(
              icon: Icons.lock_clock_outlined,
              text:
                  'Preservation hold: nothing of this case expires. Only an '
                  'admin can release it (opsctl reports release-hold).',
            ),
          ),
        _Actions(
          moderationCase: c,
          mine: mine,
          claimLive: claimLive,
          busy: state.busy,
        ),
        if (c.linkFlags.isNotEmpty)
          ConsoleSection(
            title: 'Link signals',
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final f in c.linkFlags)
                    AppTintBadge(
                      label: linkFlagLabel(f),
                      tone: AppTintTone.warning,
                    ),
                ],
              ),
            ],
          ),
        ConsoleSection(
          title: 'Reasons',
          children: [
            for (final r in c.reasons)
              Text('${reasonShortLabel(r.reason)}: ${r.count}'),
          ],
        ),
        if (detail.hasEvidence()) _Evidence(evidence: detail.evidence),
        ConsoleSection(
          title: 'Reports',
          children: [
            for (final r in detail.reports)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${reasonShortLabel(r.reason)} · '
                      '${reporterAgeLabel(r.reporterAge)}'
                      '${r.open ? '' : ' · closed'}',
                    ),
                    if (r.note.isNotEmpty) Text('"${r.note}"', style: muted),
                    if (r.reporterId.isNotEmpty)
                      SelectableText('Reporter ${r.reporterId}', style: muted),
                    if (r.hasCreatedAt())
                      Text(
                        formatScheduledTime(r.createdAt.toDateTime()),
                        style: muted,
                      ),
                  ],
                ),
              ),
          ],
        ),
        ConsoleSection(
          title: 'Audit trail',
          children: [
            for (final a in detail.audit)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Text(
                  [
                    a.action,
                    staffRoleLabel(a.actorRole),
                    if (a.priorState.isNotEmpty || a.newState.isNotEmpty)
                      '${a.priorState} → ${a.newState}',
                    if (a.reasonCode.isNotEmpty) a.reasonCode,
                    if (a.hasAt()) formatScheduledTime(a.at.toDateTime()),
                  ].join(' · '),
                  style: muted,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.moderationCase,
    required this.mine,
    required this.claimLive,
    required this.busy,
  });

  final pb.ModerationCase moderationCase;
  final bool mine;
  final bool claimLive;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CaseDetailCubit>();
    final c = moderationCase;
    final open =
        c.state == pb.CaseState.CASE_STATE_PENDING ||
        c.state == pb.CaseState.CASE_STATE_IN_REVIEW;
    if (!open) return const SizedBox.shrink();
    final canClaim = !claimLive || mine;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          if (canClaim)
            AppPillButton(
              key: const ValueKey('case-claim'),
              label: mine ? 'Renew claim' : 'Claim',
              variant: AppButtonVariant.outline,
              stretch: true,
              onPressed: busy ? null : cubit.claim,
            ),
          if (mine) ...[
            AppPillButton(
              key: const ValueKey('case-release'),
              label: 'Release',
              variant: AppButtonVariant.outline,
              stretch: true,
              onPressed: busy ? null : cubit.release,
            ),
            AppPillButton(
              key: const ValueKey('case-enforce'),
              label: 'Enforce on account',
              variant: AppButtonVariant.outline,
              stretch: true,
              onPressed: busy
                  ? null
                  : () async {
                      final choice = await showEnforceDialog(context);
                      if (choice == null) return;
                      await cubit.enforce(
                        kind: choice.kind,
                        durationDays: choice.durationDays,
                        ruleCode: choice.ruleCode,
                        note: choice.note,
                      );
                    },
            ),
            AppPillButton(
              key: const ValueKey('case-resolve'),
              label: 'Resolve',
              variant: AppButtonVariant.navy,
              stretch: true,
              onPressed: busy
                  ? null
                  : () async {
                      final choice = await showResolveDialog(
                        context,
                        targetType: c.targetType,
                      );
                      if (choice == null) return;
                      await cubit.resolve(
                        action: choice.action,
                        ruleCode: choice.ruleCode,
                        note: choice.note,
                      );
                    },
            ),
          ],
        ],
      ),
    );
  }
}

class _Evidence extends StatelessWidget {
  const _Evidence({required this.evidence});

  final pb.CaseEvidence evidence;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = evidence;
    return ConsoleSection(
      title: 'Evidence (newest report)',
      children: [
        if (e.messageEncrypted)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: _Banner(
              icon: e.messageVerified
                  ? Icons.verified_outlined
                  : Icons.report_gmailerrorred_outlined,
              text: e.messageVerified
                  ? 'Encrypted message disclosed by the reporter. It matches '
                        "the sender's commitment."
                  : 'Encrypted message disclosed by the reporter. NOT '
                        "verified: it does not match the sender's commitment.",
              warning: !e.messageVerified,
            ),
          ),
        if (e.textExpired)
          Text(
            'The copied message text has expired.',
            style: theme.textTheme.bodyMedium,
          ),
        for (final f in e.fields)
          _EvidenceField(label: f.label, value: f.value),
        for (final (i, m) in e.messageEdits.indexed)
          _EvidenceField(
            label:
                'edit ${i + 1} (${m.verified ? 'verified' : 'NOT verified'})',
            value: m.text,
          ),
        if (e.mediaIds.isNotEmpty)
          Text('${e.mediaIds.length} media item(s): ${e.mediaIds.join(', ')}'),
      ],
    );
  }
}

class _EvidenceField extends StatelessWidget {
  const _EvidenceField({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          SelectableText(value),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.text, this.warning = false});

  final IconData icon;
  final String text;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = warning
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: color),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: AppIconSize.md),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
