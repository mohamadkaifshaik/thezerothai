import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../core/widgets/states/app_state_view.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../../shared/format/scheduled_time.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_loading_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../domain/enforcement_copy.dart';
import 'console_copy.dart';
import 'console_cubits.dart';
import 'console_dialogs.dart';
import 'console_widgets.dart';

/// Pending appeals, oldest first: the decision, the user's words, and
/// Uphold / Overturn. The moderator who issued a decision cannot decide its
/// appeal (the server answers FORBIDDEN, unless they are an admin).
class AppealQueuePane extends StatelessWidget {
  const AppealQueuePane({super.key});

  Future<void> _decide(
    BuildContext context,
    pb.StaffEnforcement appeal,
    pb.AppealDecision decision,
  ) async {
    final cubit = context.read<AppealQueueCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final note = await showAppealDecisionDialog(context, decision: decision);
    if (note == null) return;
    final ok = await cubit.decide(
      appeal.enforcement.enforcementId,
      decision,
      note,
    );
    final error = cubit.state.error;
    messenger.showAppSnack(
      ok
          ? (decision == pb.AppealDecision.APPEAL_DECISION_OVERTURN
                ? 'Decision overturned and lifted'
                : 'Decision upheld')
          : (error == null
                ? "Couldn't decide the appeal."
                : consoleErrorMessage(error)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AppealQueueCubit>();
    return BlocBuilder<AppealQueueCubit, AppealQueueState>(
      builder: (context, s) {
        if (s.loading) return const AppLoadingView(label: 'Loading appeals');
        if (s.error != null && s.items.isEmpty) {
          return AppErrorView(error: s.error!, onRetry: cubit.load);
        }
        if (s.items.isEmpty) {
          return const AppStateView(
            icon: Icons.inbox_outlined,
            title: 'No appeals waiting.',
          );
        }
        return RefreshIndicator(
          onRefresh: cubit.load,
          child: ListView.builder(
            padding: const EdgeInsets.all(AppSpacing.md),
            itemCount: s.items.length + 1,
            itemBuilder: (context, i) {
              if (i == s.items.length) {
                return ConsoleListFooter(
                  hasMore: s.hasMore,
                  loadingMore: s.loadingMore,
                  error: null,
                  onMore: cubit.loadMore,
                );
              }
              final a = s.items[i];
              return _AppealCard(
                key: ValueKey('appeal-${a.enforcement.enforcementId}'),
                appeal: a,
                busy: s.busyId != null,
                onDecide: (d) => _decide(context, a, d),
              );
            },
          ),
        );
      },
    );
  }
}

class _AppealCard extends StatelessWidget {
  const _AppealCard({
    super.key,
    required this.appeal,
    required this.busy,
    required this.onDecide,
  });

  final pb.StaffEnforcement appeal;
  final bool busy;
  final ValueChanged<pb.AppealDecision> onDecide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final e = appeal.enforcement;
    final end = enforcementEnd(e);
    return AppSurface(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(enforcementTitle(e.kind), style: theme.textTheme.titleMedium),
          Text(
            [
              if (e.ruleCode.isNotEmpty) ruleCodeLabel(e.ruleCode),
              if (e.targetType !=
                  pb.ReportTargetType.REPORT_TARGET_TYPE_UNSPECIFIED)
                targetTypeLabel(e.targetType),
              if (end != null) 'until ${formatScheduledTime(end)}',
            ].join(' · '),
            style: muted,
          ),
          SelectableText('Account ${appeal.userId}', style: muted),
          if (appeal.caseId.isNotEmpty)
            SelectableText('Case ${appeal.caseId}', style: muted),
          if (appeal.note.isNotEmpty)
            Text('Note: ${appeal.note}', style: muted),
          const SizedBox(height: AppSpacing.sm),
          Text('Appeal', style: theme.textTheme.labelLarge),
          SelectableText(appeal.appealText),
          if (appeal.hasAppealedAt())
            Text(
              formatScheduledTime(appeal.appealedAt.toDateTime()),
              style: muted,
            ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              AppPillButton(
                key: const ValueKey('appeal-uphold'),
                label: 'Uphold',
                variant: AppButtonVariant.outline,
                stretch: true,
                onPressed: busy
                    ? null
                    : () => onDecide(pb.AppealDecision.APPEAL_DECISION_UPHOLD),
              ),
              AppPillButton(
                key: const ValueKey('appeal-overturn'),
                label: 'Overturn',
                variant: AppButtonVariant.navy,
                stretch: true,
                onPressed: busy
                    ? null
                    : () =>
                          onDecide(pb.AppealDecision.APPEAL_DECISION_OVERTURN),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
