import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../core/widgets/states/app_state_view.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../../shared/format/calendar_day.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_loading_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet_form.dart';
import '../../domain/community_rules.dart';
import '../../domain/enforcement_copy.dart';
import 'console_copy.dart';
import 'console_cubits.dart';
import 'console_widgets.dart';

/// Pending appeals, oldest first: the decision, the person's words, and keep
/// or lift. The moderator who issued a decision cannot decide its appeal (the
/// server answers FORBIDDEN, unless they are an admin).
class AppealQueuePane extends StatelessWidget {
  const AppealQueuePane({super.key});

  Future<void> _decide(
    BuildContext context,
    pb.StaffEnforcement appeal,
    pb.AppealDecision decision,
  ) async {
    final cubit = context.read<AppealQueueCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final lift = decision == pb.AppealDecision.APPEAL_DECISION_OVERTURN;
    final note = await showAppSheet<String>(
      context: context,
      semanticLabel: 'Decide the appeal',
      tabletDialogMaxWidth: AppSize.sheetDialog,
      builder: (_) => _AppealNote(lift: lift),
    );
    if (note == null) return;
    final ok = await cubit.decide(
      appeal.enforcement.enforcementId,
      decision,
      note,
    );
    final error = cubit.state.error;
    messenger.showAppSnack(
      ok
          ? (lift ? 'Decision lifted' : 'Decision kept')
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
            icon: DzIcons.mail,
            title: 'No appeals waiting.',
          );
        }
        return RefreshIndicator(
          onRefresh: cubit.load,
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.md + MediaQuery.paddingOf(context).bottom,
            ),
            itemCount: s.items.length + 1,
            itemBuilder: (context, i) {
              if (i == s.items.length) {
                return ConsoleListFooter(
                  hasMore: s.hasMore,
                  loadingMore: s.loadingMore,
                  // A decision that failed is said when it fails.
                  error: s.hasMore ? s.error : null,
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
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final e = appeal.enforcement;
    final end = enforcementEnd(e);
    return AppSurface(
      margin: const EdgeInsets.only(bottom: AppSpacing.smd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(enforcementTitle(e.kind), style: theme.textTheme.titleSmall),
              Text(
                [
                  if (e.ruleCode.isNotEmpty)
                    'Rule: ${ruleCodeLabel(e.ruleCode)}',
                  if (e.targetType !=
                      pb.ReportTargetType.REPORT_TARGET_TYPE_UNSPECIFIED)
                    targetTypeLabel(e.targetType).toLowerCase(),
                  if (end != null) 'until ${formatDay(end)}',
                ].join(', '),
                style: muted,
              ),
            ],
          ),
          SelectableText(
            '\u201C${appeal.appealText}\u201D',
            style: theme.textTheme.bodyMedium,
          ),
          if (e.message.isNotEmpty)
            Text('They were told: ${e.message}', style: muted),
          if (appeal.note.isNotEmpty)
            Text('Note for moderators: ${appeal.note}', style: muted),
          SelectableText(
            [
              if (appeal.hasAppealedAt())
                'Appealed ${formatDay(appeal.appealedAt.toDateTime())}',
              'Account ${appeal.userId}',
              if (appeal.caseId.isNotEmpty) 'Case ${appeal.caseId}',
            ].join('\n'),
            style: muted,
          ),
          Wrap(
            spacing: 10,
            runSpacing: AppSpacing.sm,
            children: [
              AppPillButton(
                key: const ValueKey('appeal-uphold'),
                label: 'Keep it',
                variant: AppButtonVariant.outline,
                compact: true,
                onPressed: busy
                    ? null
                    : () => onDecide(pb.AppealDecision.APPEAL_DECISION_UPHOLD),
              ),
              AppPillButton(
                key: const ValueKey('appeal-overturn'),
                label: 'Lift it',
                variant: AppButtonVariant.navy,
                compact: true,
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

/// Confirms keeping or lifting a decision, with an optional note for the
/// other moderators.
class _AppealNote extends StatefulWidget {
  const _AppealNote({required this.lift});

  final bool lift;

  @override
  State<_AppealNote> createState() => _AppealNoteState();
}

class _AppealNoteState extends State<_AppealNote> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = kMaxStaffNoteCodePoints - _note.text.trim().runes.length;
    return AppSheetForm(
      title: widget.lift ? 'Lift the decision?' : 'Keep the decision?',
      note: widget.lift
          ? 'What it restricted works again at once.'
          : 'It stays as it is, and it cannot be appealed again.',
      action: AppPillButton(
        key: const ValueKey('appeal-decision-confirm'),
        label: widget.lift ? 'Lift it' : 'Keep it',
        size: AppButtonSize.large,
        onPressed: left < 0
            ? null
            : () => Navigator.of(context).pop(_note.text.trim()),
      ),
      children: [
        AppTextField(
          label: 'Note for moderators',
          helper: 'Never shown to the author',
          controller: _note,
          minLines: 2,
          maxLines: 4,
          limit: left <= 100 ? kMaxStaffNoteCodePoints : null,
          remaining: left,
          onChanged: (_) => setState(() {}),
          gapAbove: AppSpacing.md,
        ),
      ],
    );
  }
}
